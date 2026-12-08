import 'package:flutter/material.dart';
import '../../../app/app.locator.dart';
import '../../../models/inventory_item.dart';
import '../../../services/inventory_service.dart';
import '../../../services/staff_service.dart';
import '../../../services/payroll_service.dart';

class PayrollView extends StatefulWidget {
  const PayrollView({super.key});
  @override
  State<PayrollView> createState() => _PayrollViewState();
}

class _PayrollViewState extends State<PayrollView> {
  final _payroll = locator<PayrollService>();
  final _staff = locator<StaffService>();
  final _inventory = locator<InventoryService>();
  List<RestaurantBranch> _branches = [];
  List<Map<String, dynamic>> _employees = [];
  List<Map<String, dynamic>> _salaries = [];
  List<Map<String, dynamic>> _records = [];
  List<Map<String, dynamic>> _advances = [];
  String? _branchId;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String get _monthKey =>
      '${_month.year}-${_month.month.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      _branches = await _inventory.branches();
      _employees = await _staff.getStaff(active: true);
      if (_branchId == null && _branches.length == 1) {
        _branchId = _branches.first.id;
      }
      if (_branchId == null) {
        _salaries = [];
        _records = [];
        _advances = [];
      } else {
        final result = await Future.wait([
          _payroll.salaries(branchId: _branchId),
          _payroll.records(branchId: _branchId, month: _monthKey),
          _payroll.advances(branchId: _branchId),
        ]);
        _salaries = result[0];
        _records = result[1];
        _advances = result[2];
      }
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _message(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Widget _moneyField(TextEditingController controller, String label,
      {bool required = false}) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      validator: (value) {
        final number = double.tryParse(value ?? '');
        if (number == null || number < 0 || (required && number == 0)) {
          return 'Enter a valid amount';
        }
        return null;
      },
    );
  }

  Future<void> _generate() => _runBusy(() async {
        if (_branchId == null) return;
        final result =
            await _payroll.generate(branchId: _branchId!, month: _monthKey);
        if (!mounted) return;
        _message('Generated ${result['generatedCount'] ?? 0} payroll records.');
        await _load();
      });

  Future<void> _salaryDialog() async {
    if (_branchId == null || _employees.isEmpty) {
      _message('Select a branch and ensure active employees exist.');
      return;
    }
    String? employeeId;
    String salaryType = 'monthly';
    final base = TextEditingController();
    final allowance = TextEditingController(text: '0');
    final overtime = TextEditingController(text: '0');
    final effective = TextEditingController(
        text: DateTime.now().toIso8601String().substring(0, 10));
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Set employee salary'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    initialValue: employeeId,
                    decoration: const InputDecoration(labelText: 'Employee'),
                    items: _employees
                        .map((e) => DropdownMenuItem(
                              value: e['id'].toString(),
                              child: Text(e['name']?.toString() ?? 'Employee'),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => employeeId = v),
                    validator: (v) => v == null ? 'Select employee' : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: salaryType,
                    decoration: const InputDecoration(labelText: 'Salary type'),
                    items: const [
                      DropdownMenuItem(
                          value: 'monthly', child: Text('Monthly')),
                      DropdownMenuItem(value: 'daily', child: Text('Daily')),
                      DropdownMenuItem(value: 'hourly', child: Text('Hourly')),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => salaryType = v ?? 'monthly'),
                  ),
                  _moneyField(base, 'Base salary (PKR)', required: true),
                  _moneyField(allowance, 'Monthly allowances (PKR)'),
                  _moneyField(overtime, 'Overtime rate per hour (PKR)'),
                  TextFormField(
                    controller: effective,
                    decoration: const InputDecoration(
                        labelText: 'Effective from (YYYY-MM-DD)'),
                    validator: (v) =>
                        v == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)
                            ? 'Enter YYYY-MM-DD'
                            : null,
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (form.currentState?.validate() == true) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && employeeId != null) {
      await _runBusy(() async {
        await _payroll.saveSalary(
          employeeId: employeeId!,
          salaryType: salaryType,
          baseSalary: double.parse(base.text),
          allowances: double.parse(allowance.text),
          overtimeRate: double.parse(overtime.text),
          effectiveFrom: effective.text,
        );
        await _load();
      });
    }
    base.dispose();
    allowance.dispose();
    overtime.dispose();
    effective.dispose();
  }

  Future<void> _createAdvanceDialog() async {
    if (_branchId == null || _employees.isEmpty) {
      _message('Select a branch and ensure active employees exist.');
      return;
    }
    String? employeeId;
    final amount = TextEditingController();
    final instalment = TextEditingController();
    final purpose = TextEditingController();
    final startMonth = TextEditingController(text: _monthKey);
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('New employee advance'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    initialValue: employeeId,
                    decoration: const InputDecoration(labelText: 'Employee'),
                    items: _employees
                        .map((e) => DropdownMenuItem(
                              value: e['id'].toString(),
                              child: Text(e['name']?.toString() ?? 'Employee'),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => employeeId = v),
                    validator: (v) => v == null ? 'Select employee' : null,
                  ),
                  _moneyField(amount, 'Advance amount (PKR)', required: true),
                  _moneyField(instalment, 'Monthly instalment (PKR)',
                      required: true),
                  TextFormField(
                    controller: purpose,
                    decoration: const InputDecoration(labelText: 'Purpose'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Enter purpose' : null,
                  ),
                  TextFormField(
                    controller: startMonth,
                    decoration: const InputDecoration(
                        labelText: 'First deduction month (YYYY-MM)'),
                    validator: (v) => v == null ||
                            !RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(v)
                        ? 'Enter YYYY-MM'
                        : null,
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (form.currentState?.validate() != true) return;
                final total = double.tryParse(amount.text) ?? 0;
                final monthly = double.tryParse(instalment.text) ?? 0;
                if (total <= 0 || monthly <= 0 || monthly > total) return;
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && employeeId != null) {
      await _runBusy(() async {
        await _payroll.createAdvance(
          employeeId: employeeId!,
          branchId: _branchId!,
          amount: double.parse(amount.text),
          monthlyDeduction: double.parse(instalment.text),
          purpose: purpose.text.trim(),
          startMonth: startMonth.text,
        );
        _message('Advance request submitted for approval.');
        await _load();
      });
    }
    amount.dispose();
    instalment.dispose();
    purpose.dispose();
    startMonth.dispose();
  }

  Future<void> _decideAdvance(Map<String, dynamic> row, String decision) =>
      _runBusy(() async {
        await _payroll.decideAdvance(row['id'].toString(), decision);
        _message('Advance request ${decision}d.');
        await _load();
      });

  Future<void> _adjustDraft(Map<String, dynamic> row) async {
    final deductions =
        TextEditingController(text: (row['deductions'] ?? 0).toString());
    final advance =
        TextEditingController(text: (row['advanceDeduction'] ?? 0).toString());
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Adjust payroll'),
        content: SizedBox(
          width: 400,
          child: Form(
            key: form,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _moneyField(deductions, 'Other deductions (PKR)'),
              _moneyField(advance, 'Advance deduction (PKR)'),
              TextFormField(
                  controller: reason,
                  decoration:
                      const InputDecoration(labelText: 'Reason (optional)')),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (form.currentState?.validate() == true) {
                Navigator.pop(dialogContext, true);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) {
      await _runBusy(() async {
        await _payroll.adjustDraft(
          row['id'].toString(),
          deductions: double.parse(deductions.text),
          advanceDeduction: double.parse(advance.text),
          reason: reason.text,
        );
        await _load();
      });
    }
    deductions.dispose();
    advance.dispose();
    reason.dispose();
  }

  Future<String?> _paymentMethodDialog() async {
    String method = 'cash';
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record salary payment'),
          content: DropdownButtonFormField<String>(
            initialValue: method,
            items: const [
              DropdownMenuItem(value: 'cash', child: Text('Cash')),
              DropdownMenuItem(
                  value: 'bank_transfer', child: Text('Bank transfer')),
              DropdownMenuItem(value: 'easypaisa', child: Text('Easypaisa')),
              DropdownMenuItem(value: 'jazzcash', child: Text('JazzCash')),
            ],
            onChanged: (v) => setDialogState(() => method = v ?? 'cash'),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(dialogContext, method),
                child: const Text('Confirm')),
          ],
        ),
      ),
    );
  }

  Future<void> _review(Map<String, dynamic> row, String action) async {
    if (action == 'pay') {
      final method = await _paymentMethodDialog();
      if (method == null) return;
      await _runBusy(() async {
        await _payroll.markPaid(row['id'].toString(), method, '');
        await _load();
      });
    } else {
      await _runBusy(() async {
        await _payroll.approve(row['id'].toString());
        await _load();
      });
    }
  }

  double _sumAmount(String field) => _records.fold<double>(0,
      (sum, row) => sum + (double.tryParse(row[field]?.toString() ?? '') ?? 0));

  @override
  Widget build(BuildContext context) {
    final grossCost = _sumAmount('baseAmount') +
        _sumAmount('allowanceAmount') +
        _sumAmount('overtimeAmount');
    final netCost = _sumAmount('netAmount');
    final overtimeCost = _sumAmount('overtimeAmount');
    final deductionTotal =
        _sumAmount('deductions') + _sumAmount('advanceDeduction');
    return Scaffold(
      appBar: AppBar(
        title: const Text('Employee Payroll'),
        actions: [
          IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh))
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: _branchId,
                      decoration: const InputDecoration(labelText: 'Branch'),
                      items: _branches
                          .map((b) => DropdownMenuItem(
                              value: b.id, child: Text(b.name)))
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => _branchId = v);
                              _load();
                            },
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      Expanded(
                          child: Text('Payroll period: $_monthKey',
                              style: Theme.of(context).textTheme.titleMedium)),
                      IconButton(
                        tooltip: 'Previous month',
                        onPressed: () {
                          setState(() =>
                              _month = DateTime(_month.year, _month.month - 1));
                          _load();
                        },
                        icon: const Icon(Icons.chevron_left),
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        onPressed: () {
                          setState(() =>
                              _month = DateTime(_month.year, _month.month + 1));
                          _load();
                        },
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ]),
                    Wrap(spacing: 8, children: [
                      OutlinedButton.icon(
                        onPressed:
                            _busy || _branchId == null ? null : _salaryDialog,
                        icon: const Icon(Icons.payments_outlined),
                        label: const Text('Set salary'),
                      ),
                      FilledButton.icon(
                        onPressed:
                            _busy || _branchId == null ? null : _generate,
                        icon: const Icon(Icons.calculate_outlined),
                        label: const Text('Generate payroll'),
                      ),
                    ]),
                    const SizedBox(height: 18),
                    Card(
                        child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Payroll cost overview • $_monthKey',
                                style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 10),
                            Wrap(spacing: 12, runSpacing: 12, children: [
                              _PayrollCostMetric(
                                  label: 'Gross payroll',
                                  value: 'PKR ${grossCost.toStringAsFixed(2)}'),
                              _PayrollCostMetric(
                                  label: 'Overtime cost',
                                  value:
                                      'PKR ${overtimeCost.toStringAsFixed(2)}'),
                              _PayrollCostMetric(
                                  label: 'Deductions',
                                  value:
                                      'PKR ${deductionTotal.toStringAsFixed(2)}'),
                              _PayrollCostMetric(
                                  label: 'Net payroll',
                                  value: 'PKR ${netCost.toStringAsFixed(2)}'),
                              _PayrollCostMetric(
                                  label: 'Employees',
                                  value: _records.length.toString()),
                            ]),
                            const SizedBox(height: 6),
                            Text(
                                'Totals are calculated from the selected branch and month. Overtime is included only after manager approval.',
                                style: Theme.of(context).textTheme.bodySmall),
                          ]),
                    )),
                    const SizedBox(height: 18),
                    Text('Salary settings (${_salaries.length})',
                        style: Theme.of(context).textTheme.titleMedium),
                    ..._salaries.map((salary) {
                      final employee = salary['employee'] as Map? ?? {};
                      return ListTile(
                        leading: const CircleAvatar(
                            child: Icon(Icons.person_outline)),
                        title: Text(employee['name']?.toString() ?? 'Employee'),
                        subtitle: Text(
                            '${salary['salaryType']} • Base PKR ${salary['baseSalary']} • Allowances PKR ${salary['monthlyAllowances']}'),
                      );
                    }),
                    const Divider(height: 28),
                    Row(children: [
                      Expanded(
                          child: Text('Employee advances (${_advances.length})',
                              style: Theme.of(context).textTheme.titleMedium)),
                      OutlinedButton.icon(
                        onPressed: _busy || _branchId == null
                            ? null
                            : _createAdvanceDialog,
                        icon: const Icon(Icons.add),
                        label: const Text('New advance'),
                      ),
                    ]),
                    if (_advances.isEmpty)
                      const Text('No advances for this branch.'),
                    ..._advances.map((advance) {
                      final employee = advance['employee'] as Map? ?? {};
                      final status = advance['status']?.toString() ?? 'pending';
                      return Card(
                        child: ListTile(
                          title:
                              Text(employee['name']?.toString() ?? 'Employee'),
                          subtitle: Text(
                              'Amount PKR ${advance['amount']} • Balance PKR ${advance['balance']} • Monthly PKR ${advance['monthlyDeduction']}\n${advance['purpose']} • Starts ${advance['startMonth']} ${advance['purpose']} • Starts ${advance['startMonth']}'),
                          isThreeLine: true,
                          trailing: status == 'pending'
                              ? Wrap(children: [
                                  IconButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _decideAdvance(
                                              advance, 'approve'),
                                      icon: const Icon(
                                          Icons.check_circle_outline)),
                                  IconButton(
                                      onPressed: _busy
                                          ? null
                                          : () =>
                                              _decideAdvance(advance, 'reject'),
                                      icon: const Icon(Icons.cancel_outlined)),
                                ])
                              : Chip(label: Text(status.toUpperCase())),
                        ),
                      );
                    }),
                    const Divider(height: 28),
                    Text('Monthly payroll (${_records.length})',
                        style: Theme.of(context).textTheme.titleMedium),
                    if (_records.isEmpty)
                      const Text('No payroll records for this period.'),
                    ..._records.map((row) {
                      final employee = row['employee'] as Map? ?? {};
                      final status = row['status']?.toString() ?? 'draft';
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Expanded(
                                      child: Text(
                                          employee['name']?.toString() ??
                                              'Employee',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium)),
                                  Chip(label: Text(status.toUpperCase())),
                                ]),
                                Text(
                                    'Present: ${row['presentDays']} • Scheduled: ${row['scheduledDays']} • Absent: ${row['absentDays']}'),
                                Text(
                                    'Paid leave: ${row['paidLeaveDays']} • Unpaid leave: ${row['unpaidLeaveDays']} • Late: ${row['lateMinutes']} min'),
                                Text(
                                    'Hours: ${row['workedHours']} • OT: ${row['overtimeHours']}'),
                                Text(
                                    'Base: PKR ${row['baseAmount']} • Allowances: PKR ${row['allowanceAmount']} • OT: PKR ${row['overtimeAmount']}'),
                                Text(
                                    'Deductions: PKR ${row['deductions']} • Advance: PKR ${row['advanceDeduction']}'),
                                Text('Net salary: PKR ${row['netAmount']}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                if (!_busy && status == 'draft')
                                  Wrap(alignment: WrapAlignment.end, children: [
                                    TextButton.icon(
                                        onPressed: () => _adjustDraft(row),
                                        icon: const Icon(Icons.tune),
                                        label: const Text('Adjust')),
                                    FilledButton.tonalIcon(
                                        onPressed: () =>
                                            _review(row, 'approve'),
                                        icon:
                                            const Icon(Icons.verified_outlined),
                                        label: const Text('Approve')),
                                  ]),
                                if (!_busy && status == 'approved')
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: FilledButton.icon(
                                        onPressed: () => _review(row, 'pay'),
                                        icon: const Icon(Icons.payments),
                                        label: const Text('Record payment')),
                                  ),
                                if (status == 'paid')
                                  Text(
                                      'Paid via ${row['paymentMethod'] ?? ''} • ${row['paidAt'] ?? ''}'),
                              ]),
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}

class _PayrollCostMetric extends StatelessWidget {
  const _PayrollCostMetric({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => SizedBox(
        width: 180,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: Theme.of(context).textTheme.titleMedium),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ]),
      );
}
