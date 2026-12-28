const mongoose = require('mongoose');

// Material Stock
const stockSchema = new mongoose.Schema({
  material:        { type: mongoose.Schema.Types.ObjectId, ref: 'Material', required: true },
  branch:          { type: mongoose.Schema.Types.ObjectId, ref: 'Branch',   required: true },
  type:            { type: String, enum: ['in', 'out'], required: true },
  quantity:        { type: Number, required: true, min: 0 },
  date:            { type: Date, required: true, default: Date.now },
  remarks:         { type: String },
  // 'store' = initial stock addition, 'stock_move' = inter-branch transfer
  transactionType: { type: String, enum: ['store', 'stock_move'], default: 'store' },
  // For stock_move: source and destination branches
  fromBranch:      { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  toBranch:        { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  // Links the two ledger records created by one stock_move event
  transferRef:     { type: String, index: true },
  // Transport details (for stock_move)
  transporter:     { type: mongoose.Schema.Types.ObjectId, ref: 'Transporter' },
  transportName:   { type: String },
  driverName:      { type: String },
  vehicleName:     { type: String },
  distance:        { type: Number },
  cost:            { type: Number },
  createdBy:       { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// Measurement row (diary right-page entry)
const measurementRowSchema = new mongoose.Schema({
  lFt:    { type: Number, default: 0 },
  lIn:    { type: Number, default: 0 },
  dFt:    { type: Number, default: 0 },
  dIn:    { type: Number, default: 0 },
  l:      { type: Number, default: 0 },
  d:      { type: Number, default: 0 },
  nos:    { type: Number, default: 1 },
  total:  { type: Number, default: 0 },
  beamNo:              { type: String, default: '' },
  type:                { type: String, enum: ['inside', 'open'], default: 'inside' },
  room:                { type: String, default: '' },
  measurementTypeId:   { type: mongoose.Schema.Types.ObjectId, ref: 'MeasurementType' },
  measurementTypeName: { type: String, default: '' },
}, { _id: false });

// Measurement (diary-format: header + rows)
const measurementSchema = new mongoose.Schema({
  dcNo:        { type: String, unique: true, sparse: true },
  branch:      { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  location:    { type: String, default: '' },
  site:        { type: String, default: '' },
  floor:       { type: String, default: '' },
  villaNo:     { type: String, default: '' },
  remark:      { type: String, default: '' },
  date:        { type: Date, required: true, default: Date.now },
  rows:        { type: [measurementRowSchema], default: [] },
  amount:      { type: Number, default: 0 },   // rate per unit
  totalAmount: { type: Number, default: 0 },   // net qty × rate
  isPaid:      { type: Boolean, default: false },
  paymentId:   { type: mongoose.Schema.Types.ObjectId, ref: 'Payment' },
  createdBy:   { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// Attendance
const attendanceSchema = new mongoose.Schema({
  branch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch', required: true },
  employee: { type: mongoose.Schema.Types.ObjectId, ref: 'Employee', required: true },
  date: { type: Date, required: true },
  isPresent: { type: Boolean, default: false },
  otEnabled: { type: Boolean, default: false },
  otHours: { type: Number, default: 0 },
  hourRate: { type: Number, default: 0 },
  remarks: { type: String },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// Transport
const transportSchema = new mongoose.Schema({
  transporter: { type: mongoose.Schema.Types.ObjectId, ref: 'Transporter', index: true },
  transportName: { type: String },
  vehicleNo: { type: String, required: true },
  driverName: { type: String, required: true },
  // Trips run for others too, so the route is typed; older trips link branches
  fromPlace: { type: String, trim: true, default: '' },
  toPlace: { type: String, trim: true, default: '' },
  fromBranch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  toBranch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  material: { type: mongoose.Schema.Types.ObjectId, ref: 'Material' },
  quantity: { type: Number },
  date: { type: Date, required: true, default: Date.now },
  distance: { type: Number },
  cost: { type: Number },
  remarks: { type: String },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// Expense
const expenseSchema = new mongoose.Schema({
  branch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch', required: true },
  category: { type: String, required: true },
  amount: { type: Number, required: true, min: 0 },
  date: { type: Date, required: true, default: Date.now },
  description: { type: String },
  paidBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
  receipt: { type: String },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
  // Payment tracking — set when paid via payment screen
  isPaid: { type: Boolean, default: false },
  paymentId: { type: mongoose.Schema.Types.ObjectId, ref: 'Payment' },
}, { timestamps: true });

// Payment
const paymentSchema = new mongoose.Schema({
  branch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  partyName: { type: String, required: true },
  amount: { type: Number, required: true, min: 0 },
  paymentMode: { type: String, enum: ['cash', 'cheque', 'online', 'upi'], required: true },
  date: { type: Date, required: true, default: Date.now },
  referenceNo: { type: String },
  description: { type: String },
  type: { type: String, enum: ['received', 'paid'], required: true },
  category: { type: String, enum: ['labor', 'transport', 'expense', 'measurement', 'regular', 'user', 'vendor', 'other'], default: 'other' },
  // User credit payment linkage (category 'user')
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
  totalDue: { type: Number },
  // Vendor payment linkage (category 'vendor')
  vendor: { type: mongoose.Schema.Types.ObjectId, ref: 'Vendor', index: true },
  // Employee salary/advance payment linkage
  employee: { type: mongoose.Schema.Types.ObjectId, ref: 'Employee' },
  advanceAdjustment: { type: Number, default: 0 },
  // Combined labour payment: who was paid and each one's share
  employees: [{
    _id: false,
    employee: { type: mongoose.Schema.Types.ObjectId, ref: 'Employee' },
    earnings: { type: Number, default: 0 },
    amount: { type: Number, default: 0 },
  }],
  // Labor / Transport payment period details
  periodFrom: { type: Date },
  periodTo: { type: Date },
  earnings: { type: Number, default: 0 },
  presentDays: { type: Number, default: 0 },
  previousOutstanding: { type: Number, default: 0 },
  thisWeekOutstanding: { type: Number, default: 0 },
  // Transport-specific
  vehicleNo: { type: String },
  transporter: { type: mongoose.Schema.Types.ObjectId, ref: 'Transporter', index: true },
  // Expense payment linkage
  expenseIds: [{ type: mongoose.Schema.Types.ObjectId, ref: 'Expense' }],
  // Measurement payment linkage
  measurementIds: [{ type: mongoose.Schema.Types.ObjectId, ref: 'Measurement' }],
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// User Expense — expense paid by a login user from their own pocket (owed back to the user)
const userExpenseSchema = new mongoose.Schema({
  user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
  branch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  category: { type: String, required: true },
  amount: { type: Number, required: true, min: 0 },
  date: { type: Date, required: true, default: Date.now },
  paymentMode: { type: String, enum: ['cash', 'cheque', 'online', 'upi'], default: 'cash' },
  description: { type: String },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// Advance
const advanceSchema = new mongoose.Schema({
  employee: { type: mongoose.Schema.Types.ObjectId, ref: 'Employee', required: true },
  // Not entered on the Advance screen — copied from the employee for branch-wise reports
  branch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  // given = advance paid to the employee, returned = employee paid it back
  type: { type: String, enum: ['given', 'returned'], default: 'given' },
  amount: { type: Number, required: true, min: 0 },
  date: { type: Date, required: true, default: Date.now },
  remarks: { type: String },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });

// Vendor bills and adjustments. Payments to vendors are Payment records
// (category 'vendor') so they also count in the payment and profit reports.
const vendorEntrySchema = new mongoose.Schema({
  vendor: { type: mongoose.Schema.Types.ObjectId, ref: 'Vendor', required: true },
  branch: { type: mongoose.Schema.Types.ObjectId, ref: 'Branch' },
  // adjust_add raises what we owe, adjust_less lowers it (returns, discounts)
  kind: { type: String, enum: ['purchase', 'adjust_add', 'adjust_less'], required: true },
  refNo: { type: String, trim: true, default: '' },
  amount: { type: Number, required: true, min: 0.01 },
  date: { type: Date, required: true, default: Date.now },
  description: { type: String, trim: true, default: '' },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });
vendorEntrySchema.index({ vendor: 1, date: 1 });


// Mesur VS Emp: which employees worked how many hours on each DC's
// measurement type. One entry holds rows for any number of DCs.
const mesrWorkRowSchema = new mongoose.Schema({
  measurement: { type: mongoose.Schema.Types.ObjectId, ref: 'Measurement', required: true },
  measurementType: { type: String, trim: true, default: '' },
  employees: [{
    _id: false,
    employee: { type: mongoose.Schema.Types.ObjectId, ref: 'Employee', required: true },
    hours: { type: Number, required: true, min: 0.01 },
    // Rupees per hour when saved; filled from the employee's hour rate
    rate: { type: Number, min: 0, default: 0 },
  }],
}, { _id: false });
const mesrWorkSchema = new mongoose.Schema({
  date: { type: Date, required: true, default: Date.now },
  rows: { type: [mesrWorkRowSchema], default: [] },
  note: { type: String, trim: true, default: '' },
  createdBy: { type: mongoose.Schema.Types.ObjectId, ref: 'User' },
}, { timestamps: true });
mesrWorkSchema.index({ date: -1 });
mesrWorkSchema.index({ 'rows.measurement': 1 });

module.exports = {
  VendorEntry: mongoose.model('VendorEntry', vendorEntrySchema),
  MesrWork: mongoose.model('MesrWork', mesrWorkSchema),
  Stock: mongoose.model('Stock', stockSchema),
  Measurement: mongoose.model('Measurement', measurementSchema),
  Attendance: mongoose.model('Attendance', attendanceSchema),
  Transport: mongoose.model('Transport', transportSchema),
  Expense: mongoose.model('Expense', expenseSchema),
  Payment: mongoose.model('Payment', paymentSchema),
  Advance: mongoose.model('Advance', advanceSchema),
  UserExpense: mongoose.model('UserExpense', userExpenseSchema),
};
