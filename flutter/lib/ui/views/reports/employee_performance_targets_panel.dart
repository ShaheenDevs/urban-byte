import 'package:flutter/material.dart';
import '../../../models/inventory_item.dart';
import '../../../services/report_service.dart';
import '../../../services/staff_service.dart';

class EmployeePerformanceTargetsPanel extends StatefulWidget {
  const EmployeePerformanceTargetsPanel(
      {super.key,
      required this.branches,
      required this.periodMonth,
      this.branchId,
      required this.canManage});
  final List<RestaurantBranch> branches;
  final String periodMonth;
  final String? branchId;
  final bool canManage;
  @override
  State<EmployeePerformanceTargetsPanel> createState() =>
      _EmployeePerformanceTargetsPanelState();
}

class _EmployeePerformanceTargetsPanelState
    extends State<EmployeePerformanceTargetsPanel> {
  final _reports = ReportService();
  final _staffApi = StaffService();
  final _value = TextEditingController();
  List<Map<String, dynamic>> _staff = [], _targets = [];
  String? _branchId, _userId;
  String _type = 'orders';
  bool _loading = true, _saving = false;
  String? _error;

  String get _role => _type == 'kitchen_prep_minutes'
      ? 'kitchen'
      : _type == 'delivery_count'
          ? 'delivery'
          : 'waiter';
  List<Map<String, dynamic>> get _eligible => _staff.where((p) {
        final roles = p['roles'] as List? ?? [];
        final branches = p['branches'] as List? ?? [];
        return p['isActive'] != false &&
            roles.any((r) => r is Map && r['slug'] == _role) &&
            branches.any((b) => b is Map && '${b['id']}' == _branchId);
      }).toList();

  @override
  void initState() {
    super.initState();
    _branchId = widget.branchId ??
        (widget.branches.isNotEmpty ? widget.branches.first.id : null);
    _load();
  }

  @override
  void didUpdateWidget(covariant EmployeePerformanceTargetsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branchId != widget.branchId ||
        oldWidget.periodMonth != widget.periodMonth) {
      _branchId = widget.branchId ??
          (widget.branches.isNotEmpty ? widget.branches.first.id : null);
      _load();
    }
  }

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final targets = await _reports.performanceTargets(
          periodMonth: widget.periodMonth, branchId: _branchId);
      final staff = widget.canManage
          ? await _staffApi.getStaff(active: true)
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _targets = targets;
        _staff = staff;
        if (!_eligible.any((p) => '${p['id']}' == _userId)) {
          _userId = _eligible.isEmpty ? null : '${_eligible.first['id']}';
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    final value = double.tryParse(_value.text.trim());
    if (_branchId == null || _userId == null || value == null || value <= 0) {
      setState(() =>
          _error = 'Select an employee and enter a target greater than zero.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _reports.savePerformanceTarget(
          branchId: _branchId!,
          userId: _userId!,
          periodMonth: widget.periodMonth,
          targetType: _type,
          targetValue: value);
      _value.clear();
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Monthly performance targets • ${widget.periodMonth}',
                style: Theme.of(context).textTheme.titleMedium),
            if (widget.branchId == null)
              DropdownButtonFormField<String>(
                initialValue: _branchId,
                decoration: const InputDecoration(labelText: 'Target branch'),
                items: widget.branches
                    .map((b) =>
                        DropdownMenuItem(value: b.id, child: Text(b.name)))
                    .toList(),
                onChanged: (v) {
                  setState(() {
                    _branchId = v;
                    _userId = null;
                  });
                  _load();
                },
              ),
            if (_loading) const LinearProgressIndicator(),
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (!_loading)
              ..._targets.map((t) {
                final employee = t['employee'] as Map? ?? const {};
                final branch = t['branch'] as Map? ?? const {};
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                      '${employee['name'] ?? 'Employee'} • ${t['targetType']}'),
                  subtitle: Text(
                      '${branch['name'] ?? 'Branch'} • Target: ${t['targetValue']}'),
                );
              }),
            if (widget.canManage && !_loading) ...[
              const Divider(),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Target type'),
                items: const [
                  DropdownMenuItem(
                      value: 'orders', child: Text('Waiter • Orders')),
                  DropdownMenuItem(
                      value: 'sales', child: Text('Waiter • Sales (PKR)')),
                  DropdownMenuItem(
                      value: 'kitchen_prep_minutes',
                      child: Text('Kitchen • Maximum average prep minutes')),
                  DropdownMenuItem(
                      value: 'delivery_count',
                      child: Text('Delivery • Completed deliveries')),
                ],
                onChanged: (v) => setState(() {
                  _type = v ?? 'orders';
                  _userId = null;
                }),
              ),
              DropdownButtonFormField<String>(
                initialValue: _userId,
                decoration: const InputDecoration(labelText: 'Employee'),
                items: _eligible
                    .map((p) => DropdownMenuItem(
                        value: '${p['id']}', child: Text('${p['name']}')))
                    .toList(),
                onChanged: (v) => setState(() => _userId = v),
              ),
              TextField(
                controller: _value,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                    labelText: _type == 'sales'
                        ? 'Target amount (PKR)'
                        : _type == 'kitchen_prep_minutes'
                            ? 'Maximum average preparation minutes'
                            : 'Target count'),
              ),
              Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                      onPressed: _saving || _eligible.isEmpty ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save target'))),
            ],
          ]),
        ),
      );
}
