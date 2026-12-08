import 'package:flutter/material.dart';
import '../../../app/app.locator.dart';
import '../../../services/attendance_shift_service.dart';
import '../../../services/inventory_service.dart';

class EmployeeAttendanceAnalyticsView extends StatefulWidget {
  const EmployeeAttendanceAnalyticsView({super.key});
  @override
  State<EmployeeAttendanceAnalyticsView> createState() =>
      _EmployeeAttendanceAnalyticsViewState();
}

class _EmployeeAttendanceAnalyticsViewState
    extends State<EmployeeAttendanceAnalyticsView> {
  final _attendance = locator<AttendanceShiftService>();
  final _inventory = locator<InventoryService>();
  List<dynamic> _branches = [];
  String? _branchId;
  late int _year;
  late int _month;
  Map<String, dynamic> _report = {};
  List<Map<String, dynamic>> _overtimeRequests = [];
  bool _loading = true;
  bool _reviewBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _year = now.year;
    _month = now.month;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_branches.isEmpty) {
        _branches = await _inventory.branches();
        if (_branches.length == 1) _branchId = _branches.first.id.toString();
      }
      final results = await Future.wait([
        _attendance.attendanceAnalytics(
            year: _year, month: _month, branchId: _branchId),
        _attendance.overtimeRequests(
            branchId: _branchId, periodMonth: _monthKey, status: 'pending'),
      ]);
      _report = results[0] as Map<String, dynamic>;
      _overtimeRequests = results[1] as List<Map<String, dynamic>>;
    } catch (error) {
      _error = error.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  String get _monthKey =>
      _year.toString().padLeft(4, '0') +
      '-' +
      _month.toString().padLeft(2, '0');

  Future<void> _reviewOvertime(
      Map<String, dynamic> row, String decision) async {
    if (_reviewBusy) return;
    setState(() => _reviewBusy = true);
    try {
      await _attendance.decideOvertime(row['id'].toString(), decision);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(decision == 'approve'
                ? 'Overtime approved.'
                : 'Overtime rejected.')));
        await _load();
      }
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _reviewBusy = false);
    }
  }

  String _number(dynamic value, {int decimals = 0}) {
    final parsed = value is num ? value : num.tryParse(value?.toString() ?? '');
    return (parsed ?? 0).toStringAsFixed(decimals);
  }

  @override
  Widget build(BuildContext context) {
    final totals = Map<String, dynamic>.from(_report['totals'] as Map? ?? {});
    final rows = (_report['employees'] as List? ?? [])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    return Scaffold(
      appBar:
          AppBar(title: const Text('Employee Attendance Analytics'), actions: [
        IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String?>(
                    value: _branchId,
                    decoration: const InputDecoration(
                        labelText: 'Branch',
                        border: OutlineInputBorder(),
                        isDense: true),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('All assigned branches')),
                      ..._branches.map((branch) => DropdownMenuItem<String?>(
                          value: branch.id.toString(),
                          child: Text(branch.name.toString()))),
                    ],
                    onChanged: _loading
                        ? null
                        : (value) {
                            setState(() => _branchId = value);
                            _load();
                          },
                  )),
              SizedBox(
                  width: 145,
                  child: DropdownButtonFormField<int>(
                    value: _month,
                    decoration: const InputDecoration(
                        labelText: 'Month',
                        border: OutlineInputBorder(),
                        isDense: true),
                    items: List.generate(
                        12,
                        (i) => DropdownMenuItem(
                            value: i + 1, child: Text(_monthName(i + 1)))),
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _month = value);
                              _load();
                            }
                          },
                  )),
              SizedBox(
                  width: 115,
                  child: DropdownButtonFormField<int>(
                    value: _year,
                    decoration: const InputDecoration(
                        labelText: 'Year',
                        border: OutlineInputBorder(),
                        isDense: true),
                    items: List.generate(6, (i) {
                      final year = DateTime.now().year - i;
                      return DropdownMenuItem(
                          value: year, child: Text(year.toString()));
                    }),
                    onChanged: _loading
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _year = value);
                              _load();
                            }
                          },
                  )),
            ]),
        const SizedBox(height: 16),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Card(
              child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(_error!),
                  trailing: IconButton(
                      onPressed: _load, icon: const Icon(Icons.refresh)))),
        ],
        if (!_loading && _error == null) ...[
          Text(_monthName(_month) + ' ' + _year.toString(),
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            _Metric(
                label: 'Attendance',
                value:
                    _number(totals['attendancePercentage'], decimals: 1) + '%'),
            _Metric(
                label: 'Scheduled days',
                value: _number(totals['scheduledDays'])),
            _Metric(
                label: 'Present days', value: _number(totals['presentDays'])),
            _Metric(label: 'Absent days', value: _number(totals['absentDays'])),
            _Metric(
                label: 'Paid leave', value: _number(totals['paidLeaveDays'])),
            _Metric(
                label: 'Unpaid leave',
                value: _number(totals['unpaidLeaveDays'])),
            _Metric(
                label: 'Late arrivals', value: _number(totals['lateArrivals'])),
            _Metric(
                label: 'Late minutes', value: _number(totals['lateMinutes'])),
            _Metric(
                label: 'Worked hours',
                value: _number(totals['workedHours'], decimals: 2)),
            _Metric(
                label: 'Actual overtime hours',
                value: _number(totals['overtimeHours'], decimals: 2)),
          ]),
          const SizedBox(height: 20),
          Text('Employee-wise performance',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            const Card(
                child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                        'No scheduled shifts or attendance records found for this period.')))
          else
            Card(
                child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Employee')),
                        DataColumn(label: Text('Branch')),
                        DataColumn(label: Text('Attendance')),
                        DataColumn(label: Text('Scheduled')),
                        DataColumn(label: Text('Present')),
                        DataColumn(label: Text('Absent')),
                        DataColumn(label: Text('Paid leave')),
                        DataColumn(label: Text('Unpaid leave')),
                        DataColumn(label: Text('Late count')),
                        DataColumn(label: Text('Late min')),
                        DataColumn(label: Text('Hours')),
                        DataColumn(label: Text('OT hours')),
                      ],
                      rows: rows
                          .map((row) => DataRow(cells: [
                                DataCell(SizedBox(
                                    width: 150,
                                    child: Text(
                                        row['employeeName']?.toString() ??
                                            '—'))),
                                DataCell(
                                    Text(row['branchName']?.toString() ?? '—')),
                                DataCell(Text(_number(
                                        row['attendancePercentage'],
                                        decimals: 1) +
                                    '%')),
                                DataCell(Text(_number(row['scheduledDays']))),
                                DataCell(Text(_number(row['presentDays']))),
                                DataCell(Text(_number(row['absentDays']))),
                                DataCell(Text(_number(row['paidLeaveDays']))),
                                DataCell(Text(_number(row['unpaidLeaveDays']))),
                                DataCell(Text(_number(row['lateArrivals']))),
                                DataCell(Text(_number(row['lateMinutes']))),
                                DataCell(Text(
                                    _number(row['workedHours'], decimals: 2))),
                                DataCell(Text(_number(row['overtimeHours'],
                                    decimals: 2))),
                              ]))
                          .toList(),
                    ))),
          const Divider(height: 32),
          Row(children: [
            Expanded(
                child: Text(
                    'Pending overtime approvals (${_overtimeRequests.length})',
                    style: Theme.of(context).textTheme.titleMedium)),
            IconButton(
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh)),
          ]),
          if (_overtimeRequests.isEmpty)
            const Text('No pending overtime requests for this month.')
          else
            ..._overtimeRequests.map((row) {
              final employee = row['employee'] as Map? ?? {};
              final branch = row['branch'] as Map? ?? {};
              final minutes =
                  int.tryParse(row['overtimeMinutes']?.toString() ?? '') ?? 0;
              final worked =
                  int.tryParse(row['workedMinutes']?.toString() ?? '') ?? 0;
              return Card(
                  child: ListTile(
                title: Text(employee['name']?.toString() ?? 'Employee'),
                subtitle: Text(
                    '${branch['name'] ?? 'Branch'} • ${row['workDate']}\nWorked: ${(worked / 60).toStringAsFixed(2)} hours • Overtime: ${(minutes / 60).toStringAsFixed(2)} hours'),
                isThreeLine: true,
                trailing: Wrap(children: [
                  IconButton(
                      tooltip: 'Approve',
                      onPressed: _reviewBusy
                          ? null
                          : () => _reviewOvertime(row, 'approve'),
                      icon: const Icon(Icons.check_circle_outline,
                          color: Colors.green)),
                  IconButton(
                      tooltip: 'Reject',
                      onPressed: _reviewBusy
                          ? null
                          : () => _reviewOvertime(row, 'reject'),
                      icon:
                          const Icon(Icons.cancel_outlined, color: Colors.red)),
                ]),
              ));
            }),
          const SizedBox(height: 8),
          Text(
              'Attendance % = (present days + approved paid leave) ÷ scheduled days. Actual overtime is the daily total above 8 hours across completed records; only approved overtime is paid.',
              style: Theme.of(context).textTheme.bodySmall),
          Text('Timezone: Pakistan (UTC+05:00).',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ]),
    );
  }

  String _monthName(int month) => const [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December'
      ][month - 1];
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => SizedBox(
      width: 155,
      child: Card(
          child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ]),
      )));
}
