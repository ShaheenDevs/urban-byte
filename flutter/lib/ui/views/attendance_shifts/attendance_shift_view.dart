import 'package:flutter/material.dart';
import 'package:stacked/stacked.dart';
import '../../../app/app.locator.dart';
import '../../../services/attendance_shift_service.dart';
import '../../../services/inventory_service.dart';
import '../../../services/staff_service.dart';
import 'attendance_shift_viewmodel.dart';

class AttendanceShiftView extends StackedView<AttendanceShiftViewModel> {
  const AttendanceShiftView({super.key});

  @override
  AttendanceShiftViewModel viewModelBuilder(BuildContext context) =>
      AttendanceShiftViewModel(locator<AttendanceShiftService>(),
          locator<InventoryService>(), locator<StaffService>());

  @override
  void onViewModelReady(AttendanceShiftViewModel viewModel) =>
      viewModel.initialise();

  @override
  Widget builder(
      BuildContext context, AttendanceShiftViewModel model, Widget? child) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Attendance & Shifts'),
          actions: [
            IconButton(
                tooltip: 'Add manual attendance',
                onPressed: model.isBusy ||
                        model.branches.isEmpty ||
                        model.staff.isEmpty
                    ? null
                    : () => _addManualAttendance(context, model),
                icon: const Icon(Icons.playlist_add)),
            IconButton(
                tooltip: 'Attendance policy',
                onPressed: model.isBusy || model.branchId == null
                    ? null
                    : () => _editPolicy(context, model),
                icon: const Icon(Icons.tune)),
            IconButton(
                onPressed: model.isBusy ? null : model.reload,
                icon: const Icon(Icons.refresh)),
          ],
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.fingerprint), text: 'My Attendance'),
            Tab(icon: Icon(Icons.fact_check_outlined), text: 'Attendance'),
            Tab(icon: Icon(Icons.calendar_month), text: 'Shifts'),
            Tab(icon: Icon(Icons.event_note), text: 'Leaves'),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: model.isBusy || model.branches.isEmpty
              ? null
              : () => _createShift(context, model),
          icon: const Icon(Icons.add),
          label: const Text('Schedule shift'),
        ),
        body: Column(children: [
          if (model.errorMessage.isNotEmpty)
            Material(
              color: Theme.of(context).colorScheme.errorContainer,
              child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(model.errorMessage)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: DropdownButtonFormField<String?>(
              initialValue: model.branchId,
              decoration: const InputDecoration(
                  labelText: 'Branch filter',
                  border: OutlineInputBorder(),
                  isDense: true),
              items: [
                const DropdownMenuItem<String?>(
                    value: null, child: Text('All assigned branches')),
                ...model.branches.map((branch) => DropdownMenuItem<String?>(
                    value: branch.id, child: Text(branch.name))),
              ],
              onChanged: model.isBusy ? null : model.selectBranch,
            ),
          ),
          Expanded(
            child: model.isBusy && model.branches.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(children: [
                    _myAttendance(context, model),
                    _attendanceHistory(context, model),
                    _shiftList(context, model),
                    _leaveList(context, model),
                  ]),
          ),
        ]),
      ),
    );
  }

  Widget _myAttendance(BuildContext context, AttendanceShiftViewModel model) {
    final current = model.current;
    final branch =
        current?['branch'] is Map ? (current!['branch'] as Map)['name'] : null;
    final checkedIn = current != null;
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(
          child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(checkedIn ? Icons.timer : Icons.timer_off,
                color: checkedIn
                    ? Colors.green
                    : Theme.of(context).colorScheme.secondary),
            const SizedBox(width: 8),
            Text(checkedIn ? 'Currently checked in' : 'Not checked in',
                style: Theme.of(context).textTheme.titleLarge),
          ]),
          const SizedBox(height: 12),
          if (checkedIn) ...[
            Text('Branch: ${branch ?? current['branchId'] ?? '—'}'),
            Text('Check-in: ${current['checkInAt'] ?? '—'}'),
          ] else
            const Text(
                'Select your assigned branch and record your attendance.'),
          const SizedBox(height: 16),
          if (checkedIn)
            FilledButton.icon(
              onPressed: model.isBusy ? null : () => model.checkOut(),
              icon: const Icon(Icons.logout),
              label: const Text('Check out'),
            )
          else
            FilledButton.icon(
              onPressed: model.isBusy || model.branchId == null
                  ? null
                  : () => model.checkIn(model.branchId!),
              icon: const Icon(Icons.login),
              label: const Text('Check in'),
            ),
        ]),
      )),
      const SizedBox(height: 16),
      Text('Attendance tips', style: Theme.of(context).textTheme.titleMedium),
      const ListTile(
          leading: Icon(Icons.info_outline),
          title: Text(
              'You can only check in to a branch assigned to your account.')),
      const ListTile(
          leading: Icon(Icons.lock_outline),
          title:
              Text('Only one open attendance session is allowed at a time.')),
    ]);
  }

  Widget _attendanceHistory(
      BuildContext context, AttendanceShiftViewModel model) {
    return RefreshIndicator(
      onRefresh: model.reload,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        OutlinedButton.icon(
          onPressed: () async {
            final range = await showDateRangePicker(
              context: context,
              firstDate: DateTime(2020),
              lastDate: DateTime.now().add(const Duration(days: 365)),
              initialDateRange: DateTimeRange(start: model.from, end: model.to),
            );
            if (range != null) await model.selectRange(range.start, range.end);
          },
          icon: const Icon(Icons.date_range),
          label: Text('${model.fromDate} – ${model.toDate}'),
        ),
        const SizedBox(height: 8),
        if (model.attendanceRows.isEmpty)
          const ListTile(title: Text('No attendance records in this period.'))
        else
          ...model.attendanceRows.map((row) {
            final staff = row['staff'] is Map
                ? (row['staff'] as Map)['name']
                : 'Employee';
            final branch = row['branch'] is Map
                ? (row['branch'] as Map)['name']
                : 'Branch';
            return Card(
                child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(staff?.toString() ?? 'Employee'),
              subtitle: Text(
                  '${branch ?? 'Branch'} · In: ${row['checkInAt'] ?? '—'}\nOut: ${row['checkOutAt'] ?? 'Still working'}'),
              isThreeLine: true,
            ));
          }),
      ]),
    );
  }

  Widget _shiftList(BuildContext context, AttendanceShiftViewModel model) {
    return RefreshIndicator(
      onRefresh: model.reload,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (model.shifts.isEmpty)
          const ListTile(title: Text('No shifts scheduled in this period.'))
        else
          ...model.shifts.map((shift) {
            final staff = shift['staff'] is Map
                ? (shift['staff'] as Map)['name']
                : 'Employee';
            final branch = shift['branch'] is Map
                ? (shift['branch'] as Map)['name']
                : 'Branch';
            final cancelled = shift['status'] == 'cancelled';
            return Card(
                child: ListTile(
              leading: CircleAvatar(
                  child: Icon(
                      cancelled ? Icons.event_busy : Icons.event_available)),
              title: Text(staff?.toString() ?? 'Employee'),
              subtitle: Text(
                  '${shift['shiftDate']} · ${shift['startTime']} – ${shift['endTime']}\n${branch ?? 'Branch'} · ${shift['status'] ?? 'scheduled'}'),
              isThreeLine: true,
              trailing: cancelled
                  ? null
                  : PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'cancel') {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('Cancel shift?'),
                              content: const Text(
                                  'This will mark the scheduled shift as cancelled.'),
                              actions: [
                                TextButton(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext, false),
                                    child: const Text('Keep')),
                                FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(dialogContext, true),
                                    child: const Text('Cancel shift')),
                              ],
                            ),
                          );
                          if (confirm == true) {
                            await model.cancelShift('${shift['id']}');
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                            value: 'cancel', child: Text('Cancel shift'))
                      ],
                    ),
            ));
          }),
      ]),
    );
  }

  Widget _leaveList(BuildContext context, AttendanceShiftViewModel model) {
    final rows = model.leaveRows.isNotEmpty ? model.leaveRows : model.myLeaves;
    return RefreshIndicator(
        onRefresh: model.reload,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            Expanded(
                child: Text('Leave requests',
                    style: Theme.of(context).textTheme.titleMedium)),
            FilledButton.icon(
                onPressed: model.isBusy || model.branches.isEmpty
                    ? null
                    : () => _requestLeave(context, model),
                icon: const Icon(Icons.add),
                label: const Text('Request leave'))
          ]),
          const SizedBox(height: 8),
          if (rows.isEmpty)
            const ListTile(title: Text('No leave requests found.')),
          ...rows.map((leave) {
            final employee = leave['employee'] is Map
                ? (leave['employee'] as Map)['name']
                : 'Employee';
            final pending = leave['status'] == 'pending';
            return Card(
                child: ListTile(
                    title: Text(employee?.toString() ?? 'Employee'),
                    subtitle: Text(
                        '${leave['startDate']} – ${leave['endDate']} · ${leave['leaveType']} leave\n${leave['reason']}\nStatus: ${leave['status']}'),
                    isThreeLine: true,
                    trailing: pending && model.leaveRows.isNotEmpty
                        ? Wrap(children: [
                            IconButton(
                                tooltip: 'Approve',
                                onPressed: model.isBusy
                                    ? null
                                    : () => model.reviewLeave(
                                        '${leave['id']}', 'approve'),
                                icon: const Icon(Icons.check_circle_outline)),
                            IconButton(
                                tooltip: 'Reject',
                                onPressed: model.isBusy
                                    ? null
                                    : () => model.reviewLeave(
                                        '${leave['id']}', 'reject'),
                                icon: const Icon(Icons.cancel_outlined)),
                          ])
                        : Chip(
                            label: Text('${leave['status'] ?? 'pending'}'
                                .toUpperCase()))));
          }),
          if (model.policy != null)
            ListTile(
                leading: const Icon(Icons.rule),
                title: const Text('Current attendance policy'),
                subtitle: Text(
                    'Grace: ${model.policy!['lateGraceMinutes']} min · Late deduction: PKR ${model.policy!['lateDeductionPerMinute']}/min · Absence deduction: ${model.policy!['deductAbsence'] == true ? 'On' : 'Off'}')),
        ]));
  }

  Future<void> _editPolicy(
      BuildContext context, AttendanceShiftViewModel model) async {
    final current = model.policy ?? {};
    final grace = TextEditingController(
        text: (current['lateGraceMinutes'] ?? 10).toString());
    final rate = TextEditingController(
        text: (current['lateDeductionPerMinute'] ?? 0).toString());
    bool deductAbsence = current['deductAbsence'] != false;
    final saved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
            builder: (context, setState) => AlertDialog(
                  title: const Text('Branch attendance policy'),
                  content: SizedBox(
                      width: 400,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        TextField(
                            controller: grace,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Late grace minutes (0–240)')),
                        TextField(
                            controller: rate,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: const InputDecoration(
                                labelText: 'Deduction per late minute (PKR)')),
                        SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Deduct scheduled absences'),
                            value: deductAbsence,
                            onChanged: (v) =>
                                setState(() => deductAbsence = v)),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('Save policy'))
                  ],
                )));
    if (saved == true && model.branchId != null) {
      await model.savePolicy(
          selectedBranch: model.branchId!,
          graceMinutes: int.tryParse(grace.text) ?? 10,
          deductionPerMinute: double.tryParse(rate.text) ?? 0,
          deductAbsence: deductAbsence);
      await model.reload();
    }
    grace.dispose();
    rate.dispose();
  }

  Future<void> _requestLeave(
      BuildContext context, AttendanceShiftViewModel model) async {
    final reason = TextEditingController();
    DateTime start = DateTime.now(), end = DateTime.now();
    String? branchId = model.branchId ??
        (model.branches.length == 1 ? model.branches.first.id : null);
    String leaveType = 'paid';
    final form = GlobalKey<FormState>();
    String dateText(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final submit = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
            builder: (context, setState) => AlertDialog(
                  title: const Text('Request employee leave'),
                  content: SizedBox(
                      width: 420,
                      child: SingleChildScrollView(
                          child: Form(
                              key: form,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    DropdownButtonFormField<String>(
                                        initialValue: branchId,
                                        decoration: const InputDecoration(
                                            labelText: 'Branch'),
                                        items: model.branches
                                            .map((b) => DropdownMenuItem(
                                                value: b.id,
                                                child: Text(b.name)))
                                            .toList(),
                                        onChanged: (v) =>
                                            setState(() => branchId = v),
                                        validator: (v) =>
                                            v == null ? 'Select branch' : null),
                                    ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: const Text('Start date'),
                                        subtitle: Text(dateText(start)),
                                        onTap: () async {
                                          final d = await showDatePicker(
                                              context: context,
                                              firstDate: DateTime.now()
                                                  .subtract(
                                                      const Duration(days: 30)),
                                              lastDate: DateTime.now().add(
                                                  const Duration(days: 365)),
                                              initialDate: start);
                                          if (d != null) {
                                            setState(() {
                                              start = d;
                                              if (end.isBefore(start)) {
                                                end = start;
                                              }
                                            });
                                          }
                                        }),
                                    ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        title: const Text('End date'),
                                        subtitle: Text(dateText(end)),
                                        onTap: () async {
                                          final d = await showDatePicker(
                                              context: context,
                                              firstDate: start,
                                              lastDate: DateTime.now().add(
                                                  const Duration(days: 365)),
                                              initialDate: end.isBefore(start)
                                                  ? start
                                                  : end);
                                          if (d != null) {
                                            setState(() => end = d);
                                          }
                                        }),
                                    DropdownButtonFormField<String>(
                                        initialValue: leaveType,
                                        decoration: const InputDecoration(
                                            labelText: 'Leave type'),
                                        items: const [
                                          DropdownMenuItem(
                                              value: 'paid',
                                              child: Text('Paid leave')),
                                          DropdownMenuItem(
                                              value: 'unpaid',
                                              child: Text('Unpaid leave'))
                                        ],
                                        onChanged: (v) => setState(
                                            () => leaveType = v ?? 'paid')),
                                    TextFormField(
                                        controller: reason,
                                        maxLength: 500,
                                        decoration: const InputDecoration(
                                            labelText: 'Reason'),
                                        validator: (v) =>
                                            v == null || v.trim().isEmpty
                                                ? 'Enter reason'
                                                : null),
                                  ])))),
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
                        child: const Text('Submit request'))
                  ],
                )));
    if (submit == true && branchId != null) {
      await model.submitLeave(
          selectedBranch: branchId!,
          startDate: dateText(start),
          endDate: dateText(end),
          leaveType: leaveType,
          reason: reason.text.trim());
    }
    reason.dispose();
  }

  Future<void> _addManualAttendance(
      BuildContext context, AttendanceShiftViewModel model) async {
    final formKey = GlobalKey<FormState>();
    final note = TextEditingController();
    DateTime date = DateTime.now();
    TimeOfDay start = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay end = const TimeOfDay(hour: 17, minute: 0);
    String? branchId = model.branchId ??
        (model.branches.length == 1 ? model.branches.first.id : null);
    String? employeeId;
    bool includeCheckout = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Add manual attendance'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  DropdownButtonFormField<String>(
                    initialValue: branchId,
                    decoration: const InputDecoration(labelText: 'Branch'),
                    items: model.branches
                        .map((b) =>
                            DropdownMenuItem(value: b.id, child: Text(b.name)))
                        .toList(),
                    onChanged: (value) => setState(() {
                      branchId = value;
                      employeeId = null;
                    }),
                    validator: (value) =>
                        value == null ? 'Select a branch' : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: employeeId,
                    decoration: const InputDecoration(labelText: 'Employee'),
                    items: model.staff
                        .where((s) => (s['branches'] as List? ?? const []).any(
                            (b) => (b as Map)['id'].toString() == branchId))
                        .map((s) => DropdownMenuItem(
                            value: s['id'].toString(),
                            child: Text(s['name']?.toString() ?? 'Employee')))
                        .toList(),
                    onChanged: (value) => setState(() => employeeId = value),
                    validator: (value) => value == null
                        ? 'Select an employee assigned to this branch'
                        : null,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Attendance date'),
                    subtitle: Text(
                        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'),
                    trailing: const Icon(Icons.calendar_today),
                    onTap: () async {
                      final picked = await showDatePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(const Duration(days: 1)),
                          initialDate: date);
                      if (picked != null) setState(() => date = picked);
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Check-in time'),
                    subtitle: Text(start.format(context)),
                    trailing: const Icon(Icons.schedule),
                    onTap: () async {
                      final picked = await showTimePicker(
                          context: context, initialTime: start);
                      if (picked != null) setState(() => start = picked);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Add check-out time'),
                    value: includeCheckout,
                    onChanged: (value) =>
                        setState(() => includeCheckout = value),
                  ),
                  if (includeCheckout)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Check-out time'),
                      subtitle: Text(end.format(context)),
                      trailing: const Icon(Icons.schedule),
                      onTap: () async {
                        final picked = await showTimePicker(
                            context: context, initialTime: end);
                        if (picked != null) setState(() => end = picked);
                      },
                    ),
                  TextFormField(
                      controller: note,
                      maxLength: 250,
                      decoration:
                          const InputDecoration(labelText: 'Reason / note')),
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
                  if (formKey.currentState?.validate() != true) return;
                  if (includeCheckout &&
                      (end.hour * 60 + end.minute) <=
                          (start.hour * 60 + start.minute)) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content:
                            Text('Check-out must be later than check-in.')));
                    return;
                  }
                  Navigator.pop(dialogContext, true);
                },
                child: const Text('Save attendance')),
          ],
        ),
      ),
    );
    if (confirmed == true && branchId != null && employeeId != null) {
      final checkIn =
          DateTime(date.year, date.month, date.day, start.hour, start.minute);
      final checkOut = includeCheckout
          ? DateTime(date.year, date.month, date.day, end.hour, end.minute)
          : null;
      await model.createManualAttendance(
          selectedBranch: branchId!,
          employeeId: employeeId!,
          checkInAt: checkIn,
          checkOutAt: checkOut,
          note: note.text);
    }
    note.dispose();
  }

  Future<void> _createShift(
      BuildContext context, AttendanceShiftViewModel model) async {
    final formKey = GlobalKey<FormState>();
    final notes = TextEditingController();
    DateTime date = DateTime.now();
    TimeOfDay start = const TimeOfDay(hour: 9, minute: 0);
    TimeOfDay end = const TimeOfDay(hour: 17, minute: 0);
    String? employeeId;
    String? branchId = model.branchId ??
        (model.branches.length == 1 ? model.branches.first.id : null);
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
          builder: (context, setState) => AlertDialog(
                title: const Text('Schedule employee shift'),
                content: SizedBox(
                  width: 440,
                  child: SingleChildScrollView(
                      child: Form(
                    key: formKey,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      DropdownButtonFormField<String>(
                        initialValue: branchId,
                        decoration: const InputDecoration(labelText: 'Branch'),
                        items: model.branches
                            .map((b) => DropdownMenuItem(
                                value: b.id, child: Text(b.name)))
                            .toList(),
                        onChanged: (value) => setState(() => branchId = value),
                        validator: (value) =>
                            value == null ? 'Select a branch' : null,
                      ),
                      DropdownButtonFormField<String>(
                        initialValue: employeeId,
                        decoration:
                            const InputDecoration(labelText: 'Employee'),
                        items: model.staff
                            .map((s) => DropdownMenuItem(
                                value: '${s['id']}',
                                child:
                                    Text(s['name']?.toString() ?? 'Employee')))
                            .toList(),
                        onChanged: (value) =>
                            setState(() => employeeId = value),
                        validator: (value) =>
                            value == null ? 'Select an employee' : null,
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Shift date'),
                        subtitle: Text(
                            '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'),
                        trailing: const Icon(Icons.calendar_today),
                        onTap: () async {
                          final picked = await showDatePicker(
                              context: context,
                              firstDate: DateTime.now(),
                              lastDate:
                                  DateTime.now().add(const Duration(days: 365)),
                              initialDate: date);
                          if (picked != null) setState(() => date = picked);
                        },
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Start time'),
                        subtitle: Text(start.format(context)),
                        trailing: const Icon(Icons.schedule),
                        onTap: () async {
                          final picked = await showTimePicker(
                              context: context, initialTime: start);
                          if (picked != null) setState(() => start = picked);
                        },
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('End time'),
                        subtitle: Text(end.format(context)),
                        trailing: const Icon(Icons.schedule),
                        onTap: () async {
                          final picked = await showTimePicker(
                              context: context, initialTime: end);
                          if (picked != null) setState(() => end = picked);
                        },
                      ),
                      TextFormField(
                          controller: notes,
                          decoration: const InputDecoration(
                              labelText: 'Notes (optional)')),
                    ]),
                  )),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext, false),
                      child: const Text('Close')),
                  FilledButton(
                      onPressed: () {
                        if (formKey.currentState?.validate() == true) {
                          Navigator.pop(dialogContext, true);
                        }
                      },
                      child: const Text('Schedule')),
                ],
              )),
    );
    if (created == true && branchId != null && employeeId != null) {
      String timeText(TimeOfDay t) =>
          '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      await model.createShift(
        employeeId: employeeId!,
        selectedBranch: branchId!,
        date: date,
        startTime: timeText(start),
        endTime: timeText(end),
        notes: notes.text,
      );
    }
    notes.dispose();
  }
}
