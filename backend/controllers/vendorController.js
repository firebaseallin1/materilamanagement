const mongoose = require('mongoose');
const { Vendor } = require('../models/Masters');
const { VendorEntry, Payment } = require('../models/Transactions');
const { round2, dateRange, findRows } = require('./vendorEntryController');

const FIELDS = ['name', 'contactPerson', 'phone', 'email', 'gstNo', 'address', 'openingBalance', 'isActive'];
const pick = (body) => Object.fromEntries(FIELDS.filter((f) => body[f] !== undefined).map((f) => [f, body[f]]));

// Net effect of all entries per vendor: bills and additions raise it, payments
// and deductions lower it. Returns a Map of vendor id -> amount.
const movements = async (match = {}) => {
  const [entries, payments] = await Promise.all([
    VendorEntry.aggregate([
      { $match: match },
      { $group: { _id: '$vendor', total: { $sum: { $cond: [{ $eq: ['$kind', 'adjust_less'] }, { $multiply: ['$amount', -1] }, '$amount'] } } } },
    ]),
    Payment.aggregate([
      { $match: { ...match, category: 'vendor', vendor: match.vendor || { $ne: null } } },
      { $group: { _id: '$vendor', total: { $sum: '$amount' } } },
    ]),
  ]);
  const map = new Map();
  entries.forEach((r) => map.set(String(r._id), r.total));
  payments.forEach((r) => map.set(String(r._id), (map.get(String(r._id)) || 0) - r.total));
  return map;
};

const nameTaken = async (name, exceptId) => {
  const escaped = String(name).trim().replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const query = { name: { $regex: `^${escaped}$`, $options: 'i' }, isActive: true };
  if (exceptId) query._id = { $ne: exceptId };
  return Vendor.exists(query);
};

// Every vendor with its current balance (what we owe; negative = paid in advance)
exports.getAll = async (req, res) => {
  try {
    const query = {};
    if (req.query.isActive !== undefined) query.isActive = req.query.isActive === 'true';
    const [vendors, moved] = await Promise.all([Vendor.find(query).sort({ name: 1 }).lean(), movements()]);
    const data = vendors.map((v) => ({
      ...v,
      balance: round2((v.openingBalance || 0) + (moved.get(String(v._id)) || 0)),
    }));
    res.json({ success: true, data, total: data.length });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};

exports.getOne = async (req, res) => {
  try {
    const doc = await Vendor.findById(req.params.id);
    if (!doc) return res.status(404).json({ success: false, message: 'Vendor not found' });
    res.json({ success: true, data: doc });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};

exports.create = async (req, res) => {
  try {
    const body = pick(req.body);
    if (body.name && await nameTaken(body.name)) {
      return res.status(409).json({ success: false, message: `${String(body.name).trim()} is already in your vendor list.` });
    }
    const doc = await Vendor.create({ ...body, createdBy: req.user.id });
    res.status(201).json({ success: true, data: doc });
  } catch (err) { res.status(400).json({ success: false, message: err.message }); }
};

exports.update = async (req, res) => {
  try {
    const body = pick(req.body);
    if (body.name && await nameTaken(body.name, req.params.id)) {
      return res.status(409).json({ success: false, message: `${String(body.name).trim()} is already in your vendor list.` });
    }
    const doc = await Vendor.findByIdAndUpdate(req.params.id, body, { new: true, runValidators: true });
    if (!doc) return res.status(404).json({ success: false, message: 'Vendor not found' });
    // Payments keep the party's name for the payment reports
    if (body.name) await Payment.updateMany({ vendor: doc._id }, { $set: { partyName: doc.name } });
    res.json({ success: true, data: doc });
  } catch (err) { res.status(400).json({ success: false, message: err.message }); }
};

// Only an unused vendor is deleted; one with history can be made inactive instead
exports.remove = async (req, res) => {
  try {
    const vendor = req.params.id;
    const used = await VendorEntry.exists({ vendor }) || await Payment.exists({ vendor });
    if (used) {
      return res.status(400).json({ success: false, message: 'This vendor has entries, so it can\'t be deleted. Edit it and set it to Inactive instead.' });
    }
    const doc = await Vendor.findByIdAndDelete(vendor);
    if (!doc) return res.status(404).json({ success: false, message: 'Vendor not found' });
    res.json({ success: true, message: 'Deleted' });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};

// Ledger for one vendor, laid out like the statement the vendor sends:
// debit = billed to us, credit = paid by us.
exports.statement = async (req, res) => {
  try {
    const { from, to } = req.query;
    const vendor = await Vendor.findById(req.params.id).lean();
    if (!vendor) return res.status(404).json({ success: false, message: 'Vendor not found' });

    let opening = vendor.openingBalance || 0;
    if (from) {
      const before = await movements({
        vendor: new mongoose.Types.ObjectId(vendor._id),
        date: { $lt: dateRange(from).$gte },
      });
      opening += before.get(String(vendor._id)) || 0;
    }
    opening = round2(opening);

    const rows = await findRows({ vendor: vendor._id, from, to });
    rows.reverse(); // oldest first
    const totalDebit = round2(Math.max(opening, 0) + rows.reduce((s, r) => s + r.debit, 0));
    const totalCredit = round2(Math.max(-opening, 0) + rows.reduce((s, r) => s + r.credit, 0));
    res.json({
      success: true,
      data: { vendor, opening, rows, totalDebit, totalCredit, closing: round2(totalDebit - totalCredit) },
    });
  } catch (err) { res.status(500).json({ success: false, message: err.message }); }
};
