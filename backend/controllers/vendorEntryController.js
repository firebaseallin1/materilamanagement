const { Vendor } = require('../models/Masters');
const { VendorEntry, Payment } = require('../models/Transactions');

const round2 = (n) => Math.round((n + Number.EPSILON) * 100) / 100;

const dateRange = (from, to) => {
  const q = {};
  if (from) q.$gte = new Date(String(from).substring(0, 10) + 'T00:00:00.000Z');
  if (to)   q.$lte = new Date(String(to).substring(0, 10) + 'T23:59:59.999Z');
  return q;
};

// Bills, adjustments and payments share one shape for the app
const toRow = (doc) => {
  const isPayment = doc.kind === undefined;
  const lowers = isPayment || doc.kind === 'adjust_less';
  return {
    _id: doc._id,
    kind: isPayment ? 'payment' : doc.kind,
    vendor: doc.vendor,
    branch: doc.branch,
    date: doc.date,
    refNo: (isPayment ? doc.referenceNo : doc.refNo) || '',
    paymentMode: doc.paymentMode,
    description: doc.description || '',
    amount: doc.amount,
    debit: lowers ? 0 : doc.amount,
    credit: lowers ? doc.amount : 0,
    createdAt: doc.createdAt,
  };
};

// Newest first
const findRows = async ({ vendor, from, to }) => {
  const query = {};
  if (vendor) query.vendor = String(vendor);
  if (from || to) query.date = dateRange(from, to);
  const load = (q) => q.populate('vendor', 'name').populate('branch', 'name').lean();
  const [entries, payments] = await Promise.all([
    load(VendorEntry.find(query)),
    load(Payment.find({ vendor: { $ne: null }, ...query, category: 'vendor' })),
  ]);
  // Compare by calendar day, then by when it was entered
  const day = (r) => r.date.toISOString().substring(0, 10);
  return [...entries, ...payments].map(toRow).sort((a, b) =>
    day(b).localeCompare(day(a)) || b.createdAt - a.createdAt || String(b._id).localeCompare(String(a._id)));
};

const fail = (status, message) => Object.assign(new Error(message), { status });
const sendError = (res, err) => res.status(err.status || 400).json({ success: false, message: err.message });

// Checks shared by create and update. Returns the vendor.
const validate = async (body, kind, exceptId) => {
  const vendor = body.vendor && await Vendor.findById(body.vendor);
  if (!vendor) throw fail(400, 'Choose a vendor.');
  if (!(Number(body.amount) > 0)) throw fail(400, 'Enter an amount above 0.');
  const date = new Date(body.date);
  if (!body.date || Number.isNaN(date.getTime())) throw fail(400, 'Choose a date.');

  // The same bill entered twice would double what we owe. Vendors restart bill
  // numbers each financial year (April to March), so only that year is checked.
  const refNo = String(body.refNo || '').trim();
  if (kind === 'purchase' && refNo) {
    const startYear = date.getUTCMonth() >= 3 ? date.getUTCFullYear() : date.getUTCFullYear() - 1;
    const query = {
      vendor: vendor._id, kind, refNo,
      date: { $gte: new Date(Date.UTC(startYear, 3, 1)), $lt: new Date(Date.UTC(startYear + 1, 3, 1)) },
    };
    if (exceptId) query._id = { $ne: exceptId };
    if (await VendorEntry.exists(query)) {
      throw fail(409, `Bill ${refNo} from ${vendor.name} is already entered for this financial year.`);
    }
  }
  return vendor;
};

const entryFields = (b) => ({
  vendor: b.vendor, branch: b.branch || null, refNo: b.refNo || '',
  amount: round2(Number(b.amount)), date: b.date, description: b.description || '',
});
const paymentFields = (b, vendor) => ({
  vendor: vendor._id, partyName: vendor.name, branch: b.branch || null,
  referenceNo: b.refNo || '', paymentMode: b.paymentMode,
  amount: round2(Number(b.amount)), date: b.date, description: b.description || '',
});

exports.getAll = async (req, res) => {
  try {
    const { vendor, from, to } = req.query;
    const data = await findRows({ vendor, from, to });
    res.json({ success: true, data, total: data.length });
  } catch (err) { sendError(res, Object.assign(err, { status: err.status || 500 })); }
};

exports.create = async (req, res) => {
  try {
    const { kind } = req.body;
    const vendor = await validate(req.body, kind);
    const doc = kind === 'payment'
      ? await Payment.create({ ...paymentFields(req.body, vendor), type: 'paid', category: 'vendor', createdBy: req.user.id })
      : await VendorEntry.create({ ...entryFields(req.body), kind, createdBy: req.user.id });
    res.status(201).json({ success: true, data: toRow(doc.toObject()) });
  } catch (err) { sendError(res, err); }
};

// The kind of an entry is fixed once saved
exports.update = async (req, res) => {
  try {
    const { id } = req.params;
    const options = { new: true, runValidators: true };
    const entry = await VendorEntry.findById(id);
    if (entry) {
      await validate(req.body, entry.kind, id);
      const doc = await VendorEntry.findByIdAndUpdate(id, entryFields(req.body), options);
      return res.json({ success: true, data: toRow(doc.toObject()) });
    }
    if (!await Payment.exists({ _id: id, category: 'vendor' })) throw fail(404, 'Entry not found');
    const vendor = await validate(req.body, 'payment', id);
    const doc = await Payment.findByIdAndUpdate(id, paymentFields(req.body, vendor), options);
    res.json({ success: true, data: toRow(doc.toObject()) });
  } catch (err) { sendError(res, err); }
};

exports.remove = async (req, res) => {
  try {
    const { id } = req.params;
    const doc = await VendorEntry.findByIdAndDelete(id)
      || await Payment.findOneAndDelete({ _id: id, category: 'vendor' });
    if (!doc) throw fail(404, 'Entry not found');
    res.json({ success: true, message: 'Deleted' });
  } catch (err) { sendError(res, err); }
};

Object.assign(exports, { round2, dateRange, findRows });
