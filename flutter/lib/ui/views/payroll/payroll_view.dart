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
  List<Map<String, dynamic>> _employees = [], _salaries = [], _records = [], _advances = [];
  String? _branchId;
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _loading = true, _busy = false;
  String? _error;
  String get _monthKey => '${_month.year}-${_month.month.toString().padLeft(2, '0')}';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      _branches = await _inventory.branches();
      _employees = await _staff.getStaff(active: true);
      if (_branchId == null && _branches.length == 1) _branchId = _branches.first.id;
      if (_branchId != null) {
        final result = await Future.wait([
          _payroll.salaries(branchId: _branchId),
          _payroll.records(branchId: _branchId, month: _monthKey),
          _payroll.advances(branchId: _branchId),
        ]);
        _salaries = result[0]; _records = result[1]; _advances = result[2];
      } else { _salaries = []; _records = []; _advances = []; }
    } catch (e) { _error = e.toString(); }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _generate() async {
    if (_branchId == null) return;
    setState(() => _busy = true);
    try {
      final result = await _payroll.generate(branchId: _branchId!, month: _monthKey);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Generated ${result['generatedCount'] ?? 0} payroll records.')));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _salaryDialog() async {
    final active = _employees.where((e) => (e['branches'] as List? ?? const []).any((b) => (b as Map)['id'].toString() == _branchId)).toList();
    if (active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No active employees are assigned to this branch.')));
      return;
    }
    String? employeeId;
    String salaryType = 'monthly';
    final base = TextEditingController(), allowances = TextEditingController(text: '0'), overtime = TextEditingController(text: '0');
    final effective = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Employee salary settings'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: employeeId, decoration: const InputDecoration(labelText: 'Employee'),
            items: active.map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text(e['name']?.toString() ?? 'Employee'))).toList(),
            onChanged: (v) => setDialogState(() => employeeId = v),
            validator: (v) => v == null ? 'Select employee' : null,
          ),
          DropdownButtonFormField<String>(
            value: salaryType, decoration: const InputDecoration(labelText: 'Salary type'),
            items: const [DropdownMenuItem(value: 'monthly', child: Text('Monthly')), DropdownMenuItem(value: 'daily', child: Text('Daily')), DropdownMenuItem(value: 'hourly', child: Text('Hourly'))],
            onChanged: (v) => setDialogState(() => salaryType = v ?? 'monthly'),
          ),
          _moneyField(base, 'Base salary (PKR)', required: true),
          _moneyField(allowances, 'Monthly allowances (PKR)'),
          _moneyField(overtime, 'Overtime rate per hour (PKR)'),
          TextFormField(controller: effective, decoration: const InputDecoration(labelText: 'Effective from (YYYY-MM-DD)'), validator: (v) => v == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v) ? 'Enter YYYY-MM-DD' : null),
        ])))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () { if (form.currentState?.validate() == true) Navigator.pop(dialogContext, true); }, child: const Text('Save salary')),
        ],
      )));
    if (saved == true && employeeId != null) {
      try {
        await _payroll.saveSalary(employeeId: employeeId!, salaryType: salaryType, baseSalary: double.parse(base.text),
          allowances: double.tryParse(allowances.text) ?? 0, overtimeRate: double.tryParse(overtime.text) ?? 0, effectiveFrom: effective.text);
        await _load();
      } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    }
    base.dispose(); allowances.dispose(); overtime.dispose(); effective.dispose();
  }

  Widget _moneyField(TextEditingController controller, String label, {bool required = false}) =>
    TextFormField(controller: controller, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: label), validator: (v) {
      final amount = double.tryParse(v ?? '');
      if (required && (amount == null || amount <= 0)) return 'Enter a valid amount';
      if (!required && (amount == null || amount < 0)) return 'Enter a valid amount';
      return null;
    });

  Future<void> _createAdvanceDialog() async {
    if (_branchId == null) return;
    final active = _employees.where((e) => (e['branches'] as List? ?? const []).any((b) => (b as Map)['id'].toString() == _branchId)).toList();
    if (active.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No active employees are assigned to this branch.')));
      return;
    }
    String? employeeId;
    final amount = TextEditingController();
    final instalment = TextEditingController();
    final purpose = TextEditingController();
    final startMonth = TextEditingController(text: _monthKey);
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Employee salary advance'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
          DropdownButtonFormField<String>(
            value: employeeId, decoration: const InputDecoration(labelText: 'Employee'),
            items: active.map((e) => DropdownMenuItem(value: e['id'].toString(), child: Text(e['name']?.toString() ?? 'Employee'))).toList(),
            onChanged: (v) => setDialogState(() => employeeId = v),
            validator: (v) => v == null ? 'Select employee' : null,
          ),
          _moneyField(amount, 'Advance amount (PKR)', required: true),
          _moneyField(instalment, 'Monthly instalment (PKR)', required: true),
          TextFormField(controller: purpose, maxLength: 250, decoration: const InputDecoration(labelText: 'Purpose'), validator: (v) => v == null || v.trim().isEmpty ? 'Enter purpose' : null),
          TextFormField(controller: startMonth, decoration: const InputDecoration(labelText: 'First deduction month (YYYY-MM)'), validator: (v) => v == null || !RegExp(r'^\d{4}-(0[1-9]|1[0-2])
    final deductions = TextEditingController(text: (row['deductions'] ?? 0).toString());
    final advance = TextEditingController(text: (row['advanceDeduction'] ?? 0).toString());
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Adjust employee salary'),
      content: SizedBox(width: 400, child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _moneyField(deductions, 'Other deductions (PKR)'),
        _moneyField(advance, 'Advance deduction (PKR)'),
        TextFormField(controller: reason, maxLength: 250, decoration: const InputDecoration(labelText: 'Reason (optional)')),
        const SizedBox(height: 8),
        const Text('Total deductions cannot exceed this employee’s gross salary.'),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (form.currentState?.validate() == true) Navigator.pop(dialogContext, true); }, child: const Text('Save adjustment')),
      ],
    ));
    if (saved == true) {
      try {
        await _payroll.adjustDraft(row['id'].toString(),
          deductions: double.parse(deductions.text),
          advanceDeduction: double.parse(advance.text),
          reason: reason.text);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Employee payroll adjustment saved.')));
        await _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
    deductions.dispose(); advance.dispose(); reason.dispose();
  }

  Future<void> _review(Map<String, dynamic> row, String action) async {
    setState(() => _busy = true);
    try {
      if (action == 'approve') { await _payroll.approve(row['id'].toString()); }
      else {
        final method = await _paymentMethodDialog();
        if (method == null) return;
        await _payroll.markPaid(row['id'].toString(), method, '');
      }
      await _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<String?> _paymentMethodDialog() async {
    String method = 'cash';
    return showDialog<String>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Record salary payment'),
        content: DropdownButtonFormField<String>(
          value: method, decoration: const InputDecoration(labelText: 'Payment method'),
          items: const [DropdownMenuItem(value: 'cash', child: Text('Cash')), DropdownMenuItem(value: 'bank_transfer', child: Text('Bank transfer')), DropdownMenuItem(value: 'easypaisa', child: Text('Easypaisa')), DropdownMenuItem(value: 'jazzcash', child: Text('JazzCash'))],
          onChanged: (v) => setDialogState(() => method = v ?? 'cash'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, method), child: const Text('Confirm paid')),
        ],
      )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Employee Payroll'), actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))]),
    body: _loading ? const Center(child: CircularProgressIndicator()) : _error != null ? Center(child: Text(_error!)) :
      ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(
          value: _branchId, decoration: const InputDecoration(labelText: 'Branch'),
          items: _branches.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
          onChanged: _busy ? null : (v) { setState(() => _branchId = v); _load(); },
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Payroll period: $_monthKey', style: Theme.of(context).textTheme.titleMedium)),
          IconButton(tooltip: 'Previous month', onPressed: () { setState(() => _month = DateTime(_month.year, _month.month - 1)); _load(); }, icon: const Icon(Icons.chevron_left)),
          IconButton(tooltip: 'Next month', onPressed: () { setState(() => _month = DateTime(_month.year, _month.month + 1)); _load(); }, icon: const Icon(Icons.chevron_right)),
        ]),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: _busy || _branchId == null ? null : _salaryDialog, icon: const Icon(Icons.payments_outlined), label: const Text('Set employee salary')),
          FilledButton.icon(onPressed: _busy || _branchId == null ? null : _generate, icon: const Icon(Icons.calculate_outlined), label: const Text('Generate payroll')),
        ]),
        const SizedBox(height: 18),
        Text('Salary settings (${_salaries.length})', style: Theme.of(context).textTheme.titleMedium),
        ..._salaries.map((salary) {
          final employee = salary['employee'] as Map? ?? {};
          return ListTile(leading: const CircleAvatar(child: Icon(Icons.person_outline)), title: Text(employee['name']?.toString() ?? 'Employee'),
            subtitle: Text('${salary['salaryType']} • Base PKR ${salary['baseSalary']} • Allowances PKR ${salary['monthlyAllowances']}'));
        }),
        const Divider(height: 28),
        Row(children: [
          Expanded(child: Text('Employee advances (\${_advances.length})', style: Theme.of(context).textTheme.titleMedium)),
          OutlinedButton.icon(onPressed: _busy || _branchId == null ? null : _createAdvanceDialog, icon: const Icon(Icons.add), label: const Text('New advance')),
        ]),
        if (_advances.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('No employee advances recorded for this branch.')),
        ..._advances.map((advance) {
          final employee = advance['employee'] as Map? ?? {};
          final status = advance['status']?.toString() ?? 'pending';
          return Card(child: ListTile(
            title: Text(employee['name']?.toString() ?? 'Employee'),
            subtitle: Text('Amount PKR \${advance['amount']} • Balance PKR \${advance['balance']} • Monthly PKR \${advance['monthlyDeduction']}\n\${advance['purpose']} • Starts \${advance['startMonth']}'),
            isThreeLine: true,
            trailing: status == 'pending' && !_busy ? Wrap(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: 'Approve advance', onPressed: () => _decideAdvance(advance, 'approve'), icon: const Icon(Icons.check_circle_outline)),
              IconButton(tooltip: 'Reject advance', onPressed: () => _decideAdvance(advance, 'reject'), icon: const Icon(Icons.cancel_outlined)),
            ]) : Chip(label: Text(status.toUpperCase())),
          ));
        }),
        const Divider(height: 28),
        Text('Monthly payroll (\${_records.length})', style: Theme.of(context).textTheme.titleMedium),
        if (_records.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('No payroll records for this period. Set salaries and generate payroll.')),
        ..._records.map((row) {
          final employee = row['employee'] as Map? ?? {};
          final status = row['status']?.toString() ?? 'draft';
          return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(employee['name']?.toString() ?? 'Employee', style: Theme.of(context).textTheme.titleMedium)), Chip(label: Text(status.toUpperCase()))]),
            Text('Present days: ${row['presentDays']} • Hours: ${row['workedHours']} • OT: ${row['overtimeHours']}'),
            Text('Base: PKR ${row['baseAmount']} • Allowances: ${row['allowanceAmount']} • Overtime: ${row['overtimeAmount']}'),
            Text('Deductions: PKR ${row['deductions']} • Advance: ${row['advanceDeduction']}'),
            Text('Net salary: PKR ${row['netAmount']}', style: Theme.of(context).textTheme.titleMedium),
            if (!_busy && status == 'draft') Wrap(alignment: WrapAlignment.end, spacing: 8, children: [TextButton.icon(onPressed: () => _adjustDraft(row), icon: const Icon(Icons.tune), label: const Text('Adjust')), FilledButton.tonalIcon(onPressed: () => _review(row, 'approve'), icon: const Icon(Icons.verified_outlined), label: const Text('Approve'))]),
            if (!_busy && status == 'approved') Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => _review(row, 'pay'), icon: const Icon(Icons.payments), label: const Text('Record payment'))),
            if (status == 'paid') Text('Paid via ${row['paymentMethod'] ?? ''} • ${row['paidAt'] ?? ''}'),
          ])));
        }),
      ]),
  );
}
).hasMatch(v) ? 'Use YYYY-MM' : null),
        ])))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (form.currentState?.validate() == true) {
              final a = double.tryParse(amount.text) ?? 0;
              final i = double.tryParse(instalment.text) ?? 0;
              if (a <= 0 || i <= 0 || i > a) return;
              Navigator.pop(dialogContext, true);
            }
          }, child: const Text('Submit request')),
        ],
      )));
    if (saved == true && employeeId != null) {
      try {
        await _payroll.createAdvance(employeeId: employeeId!, branchId: _branchId!,
          amount: double.parse(amount.text), monthlyDeduction: double.parse(instalment.text),
          purpose: purpose.text, startMonth: startMonth.text);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Advance request created and awaiting approval.')));
        await _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
    amount.dispose(); instalment.dispose(); purpose.dispose(); startMonth.dispose();
  }

  Future<void> _decideAdvance(Map<String, dynamic> row, String decision) async {
    setState(() => _busy = true);
    try {
      await _payroll.decideAdvance(row['id'].toString(), decision);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Advance \${decision}d successfully.')));
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _adjustDraft(Map<String, dynamic> row) async {
    final deductions = TextEditingController(text: (row['deductions'] ?? 0).toString());
    final advance = TextEditingController(text: (row['advanceDeduction'] ?? 0).toString());
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final saved = await showDialog<bool>(context: context, builder: (dialogContext) => AlertDialog(
      title: const Text('Adjust employee salary'),
      content: SizedBox(width: 400, child: Form(key: form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _moneyField(deductions, 'Other deductions (PKR)'),
        _moneyField(advance, 'Advance deduction (PKR)'),
        TextFormField(controller: reason, maxLength: 250, decoration: const InputDecoration(labelText: 'Reason (optional)')),
        const SizedBox(height: 8),
        const Text('Total deductions cannot exceed this employee’s gross salary.'),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () { if (form.currentState?.validate() == true) Navigator.pop(dialogContext, true); }, child: const Text('Save adjustment')),
      ],
    ));
    if (saved == true) {
      try {
        await _payroll.adjustDraft(row['id'].toString(),
          deductions: double.parse(deductions.text),
          advanceDeduction: double.parse(advance.text),
          reason: reason.text);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Employee payroll adjustment saved.')));
        await _load();
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
    deductions.dispose(); advance.dispose(); reason.dispose();
  }

  Future<void> _review(Map<String, dynamic> row, String action) async {
    setState(() => _busy = true);
    try {
      if (action == 'approve') { await _payroll.approve(row['id'].toString()); }
      else {
        final method = await _paymentMethodDialog();
        if (method == null) return;
        await _payroll.markPaid(row['id'].toString(), method, '');
      }
      await _load();
    } catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()))); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<String?> _paymentMethodDialog() async {
    String method = 'cash';
    return showDialog<String>(context: context, builder: (dialogContext) =>
      StatefulBuilder(builder: (context, setDialogState) => AlertDialog(
        title: const Text('Record salary payment'),
        content: DropdownButtonFormField<String>(
          value: method, decoration: const InputDecoration(labelText: 'Payment method'),
          items: const [DropdownMenuItem(value: 'cash', child: Text('Cash')), DropdownMenuItem(value: 'bank_transfer', child: Text('Bank transfer')), DropdownMenuItem(value: 'easypaisa', child: Text('Easypaisa')), DropdownMenuItem(value: 'jazzcash', child: Text('JazzCash'))],
          onChanged: (v) => setDialogState(() => method = v ?? 'cash'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, method), child: const Text('Confirm paid')),
        ],
      )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Employee Payroll'), actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))]),
    body: _loading ? const Center(child: CircularProgressIndicator()) : _error != null ? Center(child: Text(_error!)) :
      ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(
          value: _branchId, decoration: const InputDecoration(labelText: 'Branch'),
          items: _branches.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
          onChanged: _busy ? null : (v) { setState(() => _branchId = v); _load(); },
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: Text('Payroll period: $_monthKey', style: Theme.of(context).textTheme.titleMedium)),
          IconButton(tooltip: 'Previous month', onPressed: () { setState(() => _month = DateTime(_month.year, _month.month - 1)); _load(); }, icon: const Icon(Icons.chevron_left)),
          IconButton(tooltip: 'Next month', onPressed: () { setState(() => _month = DateTime(_month.year, _month.month + 1)); _load(); }, icon: const Icon(Icons.chevron_right)),
        ]),
        Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: _busy || _branchId == null ? null : _salaryDialog, icon: const Icon(Icons.payments_outlined), label: const Text('Set employee salary')),
          FilledButton.icon(onPressed: _busy || _branchId == null ? null : _generate, icon: const Icon(Icons.calculate_outlined), label: const Text('Generate payroll')),
        ]),
        const SizedBox(height: 18),
        Text('Salary settings (${_salaries.length})', style: Theme.of(context).textTheme.titleMedium),
        ..._salaries.map((salary) {
          final employee = salary['employee'] as Map? ?? {};
          return ListTile(leading: const CircleAvatar(child: Icon(Icons.person_outline)), title: Text(employee['name']?.toString() ?? 'Employee'),
            subtitle: Text('${salary['salaryType']} • Base PKR ${salary['baseSalary']} • Allowances PKR ${salary['monthlyAllowances']}'));
        }),
        const Divider(height: 28),
        Text('Monthly payroll (${_records.length})', style: Theme.of(context).textTheme.titleMedium),
        if (_records.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('No payroll records for this period. Set salaries and generate payroll.')),
        ..._records.map((row) {
          final employee = row['employee'] as Map? ?? {};
          final status = row['status']?.toString() ?? 'draft';
          return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text(employee['name']?.toString() ?? 'Employee', style: Theme.of(context).textTheme.titleMedium)), Chip(label: Text(status.toUpperCase()))]),
            Text('Present days: ${row['presentDays']} • Hours: ${row['workedHours']} • OT: ${row['overtimeHours']}'),
            Text('Base: PKR ${row['baseAmount']} • Allowances: ${row['allowanceAmount']} • Overtime: ${row['overtimeAmount']}'),
            Text('Deductions: PKR ${row['deductions']} • Advance: ${row['advanceDeduction']}'),
            Text('Net salary: PKR ${row['netAmount']}', style: Theme.of(context).textTheme.titleMedium),
            if (!_busy && status == 'draft') Wrap(alignment: WrapAlignment.end, spacing: 8, children: [TextButton.icon(onPressed: () => _adjustDraft(row), icon: const Icon(Icons.tune), label: const Text('Adjust')), FilledButton.tonalIcon(onPressed: () => _review(row, 'approve'), icon: const Icon(Icons.verified_outlined), label: const Text('Approve'))]),
            if (!_busy && status == 'approved') Align(alignment: Alignment.centerRight, child: FilledButton.icon(onPressed: () => _review(row, 'pay'), icon: const Icon(Icons.payments), label: const Text('Record payment'))),
            if (status == 'paid') Text('Paid via ${row['paymentMethod'] ?? ''} • ${row['paidAt'] ?? ''}'),
          ])));
        }),
      ]),
  );
}
