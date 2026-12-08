import 'package:flutter/material.dart';
import '../../../app/app.locator.dart';
import '../../../services/attendance_shift_service.dart';
import '../../../services/payroll_service.dart';

class EmployeeSelfServiceView extends StatefulWidget {
  const EmployeeSelfServiceView({super.key});
  @override
  State<EmployeeSelfServiceView> createState() =>
      _EmployeeSelfServiceViewState();
}

class _EmployeeSelfServiceViewState extends State<EmployeeSelfServiceView> {
  final AttendanceShiftService _attendance = locator<AttendanceShiftService>();
  final PayrollService _payroll = locator<PayrollService>();
  bool _loading = true, _busy = false;
  String? _error, _branchId;
  Map<String, dynamic>? _current;
  Map<String, dynamic> _shiftData = {}, _payrollData = {};
  List<Map<String, dynamic>> _leaves = [], _attendanceHistory = [];

  List<Map<String, dynamic>> get _branches =>
      (_shiftData['branches'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<Map<String, dynamic>> get _shifts =>
      (_shiftData['shifts'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<Map<String, dynamic>> get _records =>
      (_payrollData['records'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<Map<String, dynamic>> get _advances =>
      (_payrollData['advances'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
  List<Map<String, dynamic>> get _repayments =>
      (_payrollData['repayments'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _date(DateTime d) =>
      d.year.toString().padLeft(4, '0') +
      '-' +
      d.month.toString().padLeft(2, '0') +
      '-' +
      d.day.toString().padLeft(2, '0');

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final values = await Future.wait([
        _attendance.currentAttendance(),
        _attendance.myShifts(),
        _attendance.myLeaveRequests(),
        _payroll.myPayroll(),
        _attendance.myAttendanceHistory(),
      ]);
      if (!mounted) return;
      _current = values[0] as Map<String, dynamic>?;
      _shiftData = Map<String, dynamic>.from(values[1] as Map);
      _leaves = values[2] as List<Map<String, dynamic>>;
      _payrollData = Map<String, dynamic>.from(values[3] as Map);
      _attendanceHistory = values[4] as List<Map<String, dynamic>>;
      final activeBranch = (_current?['branch'] as Map?)?['id']?.toString();
      _branchId ??= activeBranch ??
          (_branches.isNotEmpty ? _branches.first['id']?.toString() : null);
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) _message(e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String value) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(value)));

  double get _completedHours => _attendanceHistory.fold<double>(0, (sum, row) {
        final start = DateTime.tryParse(row['checkInAt']?.toString() ?? '');
        final end = DateTime.tryParse(row['checkOutAt']?.toString() ?? '');
        if (start == null || end == null || end.isBefore(start)) return sum;
        return sum + end.difference(start).inMinutes / 60;
      });

  String _duration(Map row) {
    final start = DateTime.tryParse(row['checkInAt']?.toString() ?? '');
    final end = DateTime.tryParse(row['checkOutAt']?.toString() ?? '');
    if (start == null) return 'Time unavailable';
    if (end == null) return 'Still checked in';
    final minutes = end.difference(start).inMinutes;
    if (minutes < 0) return 'Invalid time range';
    return '${minutes ~/ 60}h ${minutes % 60}m';
  }

  String _time(dynamic value) {
    final parsed = DateTime.tryParse(value?.toString() ?? '');
    if (parsed == null) return '--';
    return TimeOfDay.fromDateTime(parsed.toLocal()).format(context);
  }

  Future<void> _checkIn() async {
    if (_branchId == null) {
      _message('No active branch assignment found. Contact your manager.');
      return;
    }
    await _run(() async {
      await _attendance.checkIn(branchId: _branchId!);
      _message('Attendance check-in recorded.');
    });
  }

  Future<void> _checkOut() => _run(() async {
        await _attendance.checkOut();
        _message('Attendance check-out recorded.');
      });

  Future<void> _requestLeave() async {
    if (_branches.isEmpty) {
      _message('No assigned branch found. Contact your manager.');
      return;
    }
    String branch = _branchId ?? _branches.first['id'].toString();
    String type = 'paid';
    DateTime start = DateTime.now(), end = DateTime.now();
    final reason = TextEditingController();
    final form = GlobalKey<FormState>();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Request leave'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: form,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    value: branch,
                    decoration: const InputDecoration(labelText: 'Branch'),
                    items: _branches
                        .map((b) => DropdownMenuItem(
                            value: b['id'].toString(),
                            child: Text(b['name']?.toString() ?? 'Branch')))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setDialogState(() => branch = v);
                    },
                  ),
                  DropdownButtonFormField<String>(
                    value: type,
                    decoration: const InputDecoration(labelText: 'Leave type'),
                    items: const [
                      DropdownMenuItem(
                          value: 'paid', child: Text('Paid leave')),
                      DropdownMenuItem(
                          value: 'unpaid', child: Text('Unpaid leave'))
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => type = v);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Start date'),
                    subtitle: Text(_date(start)),
                    trailing: IconButton(
                        icon: const Icon(Icons.calendar_today),
                        onPressed: () async {
                          final picked = await showDatePicker(
                              context: context,
                              initialDate: start,
                              firstDate: DateTime.now()
                                  .subtract(const Duration(days: 1)),
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 365)));
                          if (picked != null)
                            setDialogState(() {
                              start = picked;
                              if (end.isBefore(start)) end = start;
                            });
                        }),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('End date'),
                    subtitle: Text(_date(end)),
                    trailing: IconButton(
                        icon: const Icon(Icons.calendar_today),
                        onPressed: () async {
                          final picked = await showDatePicker(
                              context: context,
                              initialDate: end.isBefore(start) ? start : end,
                              firstDate: start,
                              lastDate: DateTime.now()
                                  .add(const Duration(days: 365)));
                          if (picked != null)
                            setDialogState(() => end = picked);
                        }),
                  ),
                  TextFormField(
                      controller: reason,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Reason'),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Enter a reason'
                          : null),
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
                  if (form.currentState?.validate() == true)
                    Navigator.pop(dialogContext, true);
                },
                child: const Text('Submit request')),
          ],
        ),
      ),
    );
    if (submitted == true) {
      await _run(() async {
        await _attendance.requestLeave(
            branchId: branch,
            startDate: _date(start),
            endDate: _date(end),
            leaveType: type,
            reason: reason.text);
        _message('Leave request submitted for manager approval.');
      });
    }
    reason.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final salary = _payrollData['salary'] as Map? ?? {};
    return Scaffold(
      appBar: AppBar(title: const Text('My Employee Portal'), actions: [
        IconButton(
            onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(
                            onPressed: _load, child: const Text('Retry'))
                      ])))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Attendance',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge),
                                    const SizedBox(height: 8),
                                    if (_current != null) ...[
                                      const Chip(
                                          avatar: Icon(Icons.timer),
                                          label: Text('Currently checked in')),
                                      Text('Since ' +
                                          (_current!['checkInAt']?.toString() ??
                                              '')),
                                      Text('Branch: ' +
                                          (((_current!['branch']
                                                      as Map?)?['name'])
                                                  ?.toString() ??
                                              '')),
                                    ] else ...[
                                      const Text(
                                          'You are currently checked out.'),
                                      if (_branches.isNotEmpty)
                                        DropdownButtonFormField<String>(
                                          value: _branchId,
                                          decoration: const InputDecoration(
                                              labelText: 'Check-in branch'),
                                          items: _branches
                                              .map((b) => DropdownMenuItem(
                                                  value: b['id'].toString(),
                                                  child: Text(
                                                      b['name']?.toString() ??
                                                          'Branch')))
                                              .toList(),
                                          onChanged: _busy
                                              ? null
                                              : (v) =>
                                                  setState(() => _branchId = v),
                                        ),
                                    ],
                                    const SizedBox(height: 12),
                                    SizedBox(
                                        width: double.infinity,
                                        child: FilledButton.icon(
                                          onPressed: _busy
                                              ? null
                                              : (_current == null
                                                  ? _checkIn
                                                  : _checkOut),
                                          icon: Icon(_current == null
                                              ? Icons.login
                                              : Icons.logout),
                                          label: Text(_current == null
                                              ? 'Check in'
                                              : 'Check out'),
                                        )),
                                  ]))),
                      const SizedBox(height: 12),
                      Text('Attendance history (last 30 days)',
                          style: Theme.of(context).textTheme.titleLarge),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  const Icon(Icons.schedule_outlined),
                                  const SizedBox(width: 8),
                                  Text(
                                      'Completed hours: ${_completedHours.toStringAsFixed(1)}'),
                                  const Spacer(),
                                  Text('Records: ${_attendanceHistory.length}'),
                                ]),
                                const Divider(),
                                if (_attendanceHistory.isEmpty)
                                  const Text(
                                      'No attendance records found for this period.')
                                else
                                  ..._attendanceHistory.map((record) {
                                    final branch =
                                        record['branch'] as Map? ?? {};
                                    final checkedOut =
                                        record['checkOutAt'] != null;
                                    return ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      leading: Icon(checkedOut
                                          ? Icons.check_circle_outline
                                          : Icons.timelapse),
                                      title: Text(record['checkInAt']
                                              ?.toString()
                                              .substring(0, 10) ??
                                          'Attendance'),
                                      subtitle: Text(
                                        '${branch['name'] ?? 'Branch'} • In ${_time(record['checkInAt'])} • Out ${_time(record['checkOutAt'])}',
                                      ),
                                      trailing: Text(_duration(record)),
                                      isThreeLine: true,
                                    );
                                  }),
                              ]),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('My shifts (next 60 days)',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (_shifts.isEmpty)
                        const Text('No upcoming shifts found.'),
                      ..._shifts.map((s) {
                        final b = s['branch'] as Map? ?? {};
                        return Card(
                            child: ListTile(
                                leading:
                                    const Icon(Icons.event_available_outlined),
                                title: Text(s['shiftDate'].toString() +
                                    ' • ' +
                                    s['startTime'].toString() +
                                    ' - ' +
                                    s['endTime'].toString()),
                                subtitle: Text((b['name'] ?? 'Branch')
                                        .toString() +
                                    ' • ' +
                                    (s['status'] ?? 'scheduled').toString())));
                      }),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                            child: Text('My leave requests',
                                style: Theme.of(context).textTheme.titleLarge)),
                        OutlinedButton.icon(
                            onPressed: _busy ? null : _requestLeave,
                            icon: const Icon(Icons.add),
                            label: const Text('Request leave')),
                      ]),
                      if (_leaves.isEmpty) const Text('No leave requests yet.'),
                      ..._leaves.map((l) => Card(
                          child: ListTile(
                              leading: const Icon(Icons.beach_access_outlined),
                              title: Text(l['startDate'].toString() +
                                  ' to ' +
                                  l['endDate'].toString() +
                                  ' • ' +
                                  l['leaveType'].toString()),
                              subtitle: Text((l['reason'] ?? '').toString() +
                                  ' • ' +
                                  (l['status'] ?? 'pending').toString()),
                              isThreeLine: true))),
                      Text('My salary',
                          style: Theme.of(context).textTheme.titleLarge),
                      Card(
                          child: ListTile(
                              leading: const Icon(
                                  Icons.account_balance_wallet_outlined),
                              title: Text(salary.isEmpty
                                  ? 'Salary not configured'
                                  : (salary['salaryType'].toString() +
                                      ' salary')),
                              subtitle: Text(salary.isEmpty
                                  ? 'Contact your manager for salary settings.'
                                  : 'Base PKR ' +
                                      salary['baseSalary'].toString() +
                                      ' • Allowances PKR ' +
                                      salary['monthlyAllowances'].toString()))),
                      Text('My payslips',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (_records.isEmpty)
                        const Text('No payroll records available yet.'),
                      ..._records.map((r) => Card(
                          child: ListTile(
                              leading: const Icon(Icons.receipt_long_outlined),
                              title: Text(r['periodMonth'].toString() +
                                  ' • PKR ' +
                                  r['netAmount'].toString()),
                              subtitle: Text('Status: ' +
                                  r['status'].toString() +
                                  ' • Present ' +
                                  r['presentDays'].toString() +
                                  ' • Absent ' +
                                  r['absentDays'].toString()),
                              isThreeLine: true))),
                      Text('My salary advances',
                          style: Theme.of(context).textTheme.titleLarge),
                      if (_advances.isEmpty)
                        const Text('No salary advances recorded.'),
                      ..._advances.map((a) {
                        final b = a['branch'] as Map? ?? {};
                        return Card(
                            child: ListTile(
                                leading: const Icon(Icons.savings_outlined),
                                title: Text('PKR ' +
                                    a['amount'].toString() +
                                    ' • Balance PKR ' +
                                    a['balance'].toString()),
                                subtitle: Text((a['purpose'] ?? '').toString() +
                                    ' • ' +
                                    (b['name'] ?? 'Branch').toString() +
                                    ' • ' +
                                    a['status'].toString()),
                                isThreeLine: true));
                      }),
                      if (_repayments.isNotEmpty) ...[
                        Text('Advance repayment history',
                            style: Theme.of(context).textTheme.titleLarge),
                        ..._repayments.map((r) => ListTile(
                            leading: const Icon(Icons.history),
                            title: Text('PKR ' + r['amount'].toString()),
                            subtitle: Text('Advance: ' +
                                (((r['advance'] as Map?)?['purpose']) ?? '')
                                    .toString() +
                                ' • Payroll #' +
                                r['payrollRecordId'].toString()))),
                      ],
                    ],
                  ),
                ),
    );
  }
}
