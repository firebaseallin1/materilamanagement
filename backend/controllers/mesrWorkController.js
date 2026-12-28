const { MesrWork, Measurement } = require('../models/Transactions');
const { Employee } = require('../models/Masters');
const { dateRange } = require('./vendorEntryController');

const fail = (status, message) => Object.assign(new Error(message), { status });
const sendError = (res, err) => res.status(err.status || 400).json({ success: false, message: err.message });
const round2 = (n) => Math.round((n + Number.EPSILON) * 100) / 100;

const populate = (q) => q
  .populate('rows.measurement', 'dcNo villaNo floor site branch date')
  .populate('rows.employees.employee', 'name empCode hourRate')
  .populate('createdBy', 'name');

// Checks every row and returns the rows to save
const cleanRows = async (body) => {
  const date = new Date(body.date);
  if (!body.date || Number.isNaN(date.getTime())) throw fail(400, 'Choose a date.');
  const rows = Array.isArray(body.rows) ? body.rows : [];
  if (!rows.length) throw fail(400, 'Add at least one row.');

  const dcIds = [...new Set(rows.map((r) => String(r.measurement || '')))];
  const empIds = [...new Set(rows.flatMap((r) => (r.employees || []).map((e) => String(e.employee || ''))))];
  const [dcs, emps] = await Promise.all([
    Measurement.find({ _id: { $in: dcIds.filter(Boolean) } }, 'dcNo rows.measurementTypeName').lean(),
    Employee.find({ _id: { $in: empIds.filter(Boolean) } }, 'hourRate').lean(),
  ]);
  const dcById = new Map(dcs.map((d) => [String(d._id), d]));
  const empRate = new Map(emps.map((e) => [String(e._id), Number(e.hourRate) || 0]));

  return rows.map((r, i) => {
    const n = i + 1;
    const dc = dcById.get(String(r.measurement || ''));
    if (!dc) throw fail(400, `Row ${n}: choose a DC.`);
    // Compared without regard to spacing or capitals; the DC's own spelling is saved
    const key = (s) => String(s || '').replace(/\s+/g, ' ').trim().toLowerCase();
    const types = new Map();
    for (const x of dc.rows || []) {
      const t = String(x.measurementTypeName || '').replace(/\s+/g, ' ').trim();
      if (t && !types.has(key(t))) types.set(key(t), t);
    }
    let type = String(r.measurementType || '').replace(/\s+/g, ' ').trim();
    if (types.size) {
      if (!types.has(key(type))) {
        throw fail(400, `Row ${n}: DC ${dc.dcNo} has no type "${type || 'blank'}". Its types are ${[...types.values()].join(', ')}.`);
      }
      type = types.get(key(type));
    }
    const seen = new Set();
    const employees = (r.employees || []).map((e) => {
      const id = String(e.employee || '');
      if (!empRate.has(id)) throw fail(400, `Row ${n}: an employee was not found.`);
      if (seen.has(id)) throw fail(400, `Row ${n}: an employee is listed twice.`);
      seen.add(id);
      const hours = round2(Number(e.hours));
      if (!(hours > 0)) throw fail(400, `Row ${n}: enter hours above 0 for every employee.`);
      // A blank rate takes the employee's hour rate
      const given = e.rate === undefined || e.rate === null || e.rate === '' ? empRate.get(id) : Number(e.rate);
      const rate = round2(given);
      if (!(rate >= 0)) throw fail(400, `Row ${n}: enter a rate of 0 or more for every employee.`);
      return { employee: id, hours, rate };
    });
    if (!employees.length) throw fail(400, `Row ${n}: choose at least one employee.`);
    return { measurement: dc._id, measurementType: type, employees };
  });
};

exports.getAll = async (req, res) => {
  try {
    const { from, to, measurement, employee } = req.query;
    const query = {};
    if (from || to) query.date = dateRange(from, to);
    if (measurement) query['rows.measurement'] = String(measurement);
    if (employee) query['rows.employees.employee'] = String(employee);
    const data = await populate(MesrWork.find(query)).sort({ date: -1, createdAt: -1 }).lean();
    res.json({ success: true, data, total: data.length });
  } catch (err) { sendError(res, Object.assign(err, { status: err.status || 500 })); }
};

exports.create = async (req, res) => {
  try {
    const rows = await cleanRows(req.body);
    const doc = await MesrWork.create({
      date: req.body.date, rows, note: req.body.note || '', createdBy: req.user.id,
    });
    res.status(201).json({ success: true, data: await populate(MesrWork.findById(doc._id)).lean() });
  } catch (err) { sendError(res, err); }
};

exports.update = async (req, res) => {
  try {
    const rows = await cleanRows(req.body);
    const doc = await MesrWork.findByIdAndUpdate(req.params.id,
      { date: req.body.date, rows, note: req.body.note || '' }, { new: true, runValidators: true });
    if (!doc) throw fail(404, 'Entry not found');
    res.json({ success: true, data: await populate(MesrWork.findById(doc._id)).lean() });
  } catch (err) { sendError(res, err); }
};

exports.remove = async (req, res) => {
  try {
    const doc = await MesrWork.findByIdAndDelete(req.params.id);
    if (!doc) throw fail(404, 'Entry not found');
    res.json({ success: true, message: 'Deleted' });
  } catch (err) { sendError(res, err); }
};
