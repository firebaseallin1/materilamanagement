const { Transporter } = require('../models/Masters');
const { Transport, Stock, Payment } = require('../models/Transactions');
const { round2, dateRange } = require('./vendorEntryController');

const FIELDS = ['name', 'contactPerson', 'phone', 'address', 'openingBalance', 'isActive'];
const pick = (body) => Object.fromEntries(FIELDS.filter((f) => body[f] !== undefined).map((f) => [f, body[f]]));

const norm = (s) => String(s || '').trim().toLowerCase();
const plate = (s) => String(s || '').replace(/[\s-]/g, '').toUpperCase();
const escape = (s) => String(s).trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
// Same name ignoring case and spaces around it, as typed on older records
const sameName = (name) => ({ $regex: `^\\s*${escape(name)}\\s*$`, $options: 'i' });

// Every trip and transport payment, each assigned to a transporter id.
// Trips saved before the master existed only carry a typed name, so they are
// matched by name. Older transport payments were made per vehicle, so each is
// given to the transporter that ran most of that vehicle's trips.
const loadLedger = async (transporters) => {
  const byName = new Map(transporters.map((t) => [norm(t.name), String(t._id)]));
  const owner = (doc) => (doc.transporter ? String(doc.transporter) : byName.get(norm(doc.transportName)));

  const [deliveries, moves, payments] = await Promise.all([
    Transport.find({}).populate('fromBranch toBranch', 'name').lean(),
    // A stock move is stored as an out and an in record; the out record holds the trip
    Stock.find({ transactionType: 'stock_move', type: 'out', cost: { $gt: 0 } })
      .populate('fromBranch toBranch', 'name').lean(),
    Payment.find({ type: 'paid', category: 'transport' }).lean(),
  ]);

  const trips = [];
  const vehicleCount = new Map(); // plate -> Map(transporter -> trips)
  const addTrip = (doc, vehicle, id) => {
    if (!id) return;
    const p = plate(vehicle);
    if (p) {
      const counts = vehicleCount.get(p) || new Map();
      counts.set(id, (counts.get(id) || 0) + 1);
      vehicleCount.set(p, counts);
    }
    if (!(doc.cost > 0)) return;
    const route = [doc.fromPlace || doc.fromBranch?.name, doc.toPlace || doc.toBranch?.name]
      .filter(Boolean).join(' to ');
    trips.push({
      _id: doc._id,
      transporter: id,
      kind: 'trip',
      date: doc.date,
      refNo: '',
      description: [vehicle, route, doc.remarks].map((s) => String(s || '').trim()).filter(Boolean).join(', '),
      amount: doc.cost,
      debit: doc.cost,
      credit: 0,
      createdAt: doc.createdAt,
    });
  };
  deliveries.forEach((d) => addTrip(d, d.vehicleNo, owner(d)));
  moves.forEach((m) => addTrip(m, m.vehicleName, owner(m)));

  const vehicleOwner = (vehicle) => {
    const counts = vehicleCount.get(plate(vehicle));
    if (!counts) return undefined;
    return [...counts.entries()].sort((a, b) => b[1] - a[1])[0][0];
  };
  const paid = payments
    .map((p) => ({
      _id: p._id,
      transporter: p.transporter ? String(p.transporter) : vehicleOwner(p.vehicleNo),
      kind: 'payment',
      date: p.date,
      refNo: p.referenceNo || '',
      paymentMode: p.paymentMode,
      description: p.description || '',
      amount: p.amount,
      debit: 0,
      credit: p.amount,
      createdAt: p.createdAt,
    }))
    .filter((p) => p.transporter);

  return [...trips, ...paid];
};

const total = (rows) => rows.reduce((s, r) => s + r.debit - r.credit, 0);

const nameTaken = async (name, exceptId) => {
  const query = { name: sameName(name), isActive: true };
  if (exceptId) query._id = { $ne: exceptId };
  return Transporter.exists(query);
};

// Every transporter with its current balance (what we owe; negative = paid in advance)
exports.getAll = async (req, res) => {
  try {
    const query = {};
    if (req.query.isActive !== undefined) query.isActive = req.query.isActive === 'true';
    const all = await Transporter.find({}).sort({ name: 1 }).lean();
    const rows = await loadLedger(all);
    const data = all
      .filter((t) => query.isActive === undefined || t.isActive === query.isActive)
      .map((t) => {
        const own = rows.filter((r) => r.transporter === String(t._id));
        return {
          ...t,
          trips: own.filter((r) => r.kind === 'trip').length,
          balance: round2((t.openingBalance || 0) + total(own)),
        };
      });
    res.json({ success: true, data, total: data.length });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};

exports.getOne = async (req, res) => {
  try {
    const doc = await Transporter.findById(req.params.id);
    if (!doc) return res.status(404).json({ success: false, message: 'Transporter not found' });
    res.json({ success: true, data: doc });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};

exports.create = async (req, res) => {
  try {
    const body = pick(req.body);
    if (body.name && await nameTaken(body.name)) {
      return res.status(409).json({ success: false, message: `${String(body.name).trim()} is already in your transporter list.` });
    }
    const doc = await Transporter.create({ ...body, createdBy: req.user.id });
    res.status(201).json({ success: true, data: doc });
  } catch (err) { res.status(400).json({ success: false, message: err.message }); }
};

exports.update = async (req, res) => {
  try {
    const body = pick(req.body);
    if (body.name && await nameTaken(body.name, req.params.id)) {
      return res.status(409).json({ success: false, message: `${String(body.name).trim()} is already in your transporter list.` });
    }
    const before = await Transporter.findById(req.params.id).lean();
    if (!before) return res.status(404).json({ success: false, message: 'Transporter not found' });
    const doc = await Transporter.findByIdAndUpdate(req.params.id, body, { new: true, runValidators: true });
    if (body.name && doc.name !== before.name) {
      // Trips keep the name for the screens that show it. Older trips matched
      // by the old name are linked now, so the rename doesn't lose them.
      const trips = { $or: [{ transporter: doc._id }, { transporter: null, transportName: sameName(before.name) }] };
      const set = { $set: { transporter: doc._id, transportName: doc.name } };
      await Promise.all([
        Transport.updateMany(trips, set),
        Stock.updateMany({ transactionType: 'stock_move', ...trips }, set),
        Payment.updateMany({ transporter: doc._id }, { $set: { partyName: doc.name } }),
      ]);
    }
    res.json({ success: true, data: doc });
  } catch (err) { res.status(400).json({ success: false, message: err.message }); }
};

// Only an unused transporter is deleted; one with trips or payments can be made inactive
exports.remove = async (req, res) => {
  try {
    const all = await Transporter.find({}).lean();
    const id = String(req.params.id);
    const doc = all.find((t) => String(t._id) === id);
    if (!doc) return res.status(404).json({ success: false, message: 'Transporter not found' });
    const used = (await loadLedger(all)).some((r) => r.transporter === id)
      || await Transport.exists({ transporter: id })
      || await Stock.exists({ transporter: id });
    if (used) {
      return res.status(400).json({ success: false, message: 'This transporter has trips or payments, so it can\'t be deleted. Edit it and set it to Inactive instead.' });
    }
    await Transporter.findByIdAndDelete(id);
    res.json({ success: true, message: 'Deleted' });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};

// Ledger for one transporter: debit = trip charges, credit = what we paid
exports.statement = async (req, res) => {
  try {
    const { from, to } = req.query;
    const all = await Transporter.find({}).lean();
    const transporter = all.find((t) => String(t._id) === String(req.params.id));
    if (!transporter) return res.status(404).json({ success: false, message: 'Transporter not found' });

    const own = (await loadLedger(all)).filter((r) => r.transporter === String(transporter._id));
    const range = dateRange(from, to);
    const inRange = (r) => (!range.$gte || r.date >= range.$gte) && (!range.$lte || r.date <= range.$lte);
    const opening = round2((transporter.openingBalance || 0)
      + (range.$gte ? total(own.filter((r) => r.date < range.$gte)) : 0));

    const day = (r) => new Date(r.date).toISOString().substring(0, 10);
    const rows = own.filter(inRange).sort((a, b) =>
      day(a).localeCompare(day(b)) || a.createdAt - b.createdAt || String(a._id).localeCompare(String(b._id)));
    const totalDebit = round2(Math.max(opening, 0) + rows.reduce((s, r) => s + r.debit, 0));
    const totalCredit = round2(Math.max(-opening, 0) + rows.reduce((s, r) => s + r.credit, 0));
    res.json({
      success: true,
      data: { party: transporter, opening, rows, totalDebit, totalCredit, closing: round2(totalDebit - totalCredit) },
    });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};
