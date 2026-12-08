import 'package:flutter/material.dart';
import '../../../services/report_service.dart';
import '../../../services/inventory_service.dart';
import '../../../models/inventory_item.dart';
import 'employee_performance_targets_panel.dart';

class EmployeeProductivityView extends StatefulWidget {
  const EmployeeProductivityView({super.key, this.canManageTargets = false});
  final bool canManageTargets;
  @override
  State<EmployeeProductivityView> createState() =>
      _EmployeeProductivityViewState();
}

class _EmployeeProductivityViewState extends State<EmployeeProductivityView> {
  final _reports = ReportService();
  final _inventory = InventoryService();
  DateTime _from = DateTime.now();
  DateTime _to = DateTime.now();
  String? _branchId;
  List<RestaurantBranch> _branches = [];
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
  String _money(dynamic value) =>
      'PKR ${(double.tryParse(value?.toString() ?? '') ?? 0).toStringAsFixed(2)}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final branches = await _inventory.branches();
      final report = await _reports.employeeProductivity(
        from: _date(_from),
        to: _date(_to),
        branchId: _branchId,
      );
      if (!mounted) return;
      setState(() {
        _branches = branches;
        _data = report;
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _pickDate(bool start) async {
    final selected = await showDatePicker(
      context: context,
      initialDate: start ? _from : _to,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (selected == null) return;
    setState(() {
      if (start) {
        _from = selected;
        if (_to.isBefore(_from)) _to = _from;
      } else {
        _to = selected;
        if (_to.isBefore(_from)) _from = _to;
      }
    });
    _load();
  }

  Widget _sectionTitle(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleLarge),
      );

  Widget _empty(String message) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text(message),
      );

  @override
  Widget build(BuildContext context) {
    final data = _data ?? {};
    final totals = Map<String, dynamic>.from(data['totals'] as Map? ?? {});
    final waiters = data['waiters'] as List? ?? [];
    final kitchen = data['kitchenStaff'] as List? ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Employee Productivity'),
        actions: [
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                DropdownButtonFormField<String?>(
                  initialValue: _branchId,
                  decoration: const InputDecoration(labelText: 'Branch'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('All assigned branches'),
                    ),
                    ..._branches.map((branch) => DropdownMenuItem(
                          value: branch.id,
                          child: Text(branch.name),
                        )),
                  ],
                  onChanged: (value) {
                    setState(() => _branchId = value);
                    _load();
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(true),
                        child: Text('From ${_date(_from)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _pickDate(false),
                        child: Text('To ${_date(_to)}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              FilledButton(
                                onPressed: _load,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(
                          padding: const EdgeInsets.all(12),
                          children: [
                            _sectionTitle('Period summary'),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Wrap(
                                  spacing: 24,
                                  runSpacing: 12,
                                  children: [
                                    _summary('Orders', totals['orders']),
                                    _summary(
                                        'Completed', totals['completedOrders']),
                                    _summary(
                                        'Cancelled', totals['cancelledOrders']),
                                    _summary('Completed sales',
                                        _money(totals['completedSales'])),
                                  ],
                                ),
                              ),
                            ),
                            EmployeePerformanceTargetsPanel(
                              branches: _branches,
                              branchId: _branchId,
                              periodMonth: _date(_from).substring(0, 7),
                              canManage: widget.canManageTargets,
                            ),
                            _sectionTitle('Waiter performance'),
                            if (waiters.isEmpty)
                              _empty(
                                  'No waiter-created orders were found in this period.')
                            else
                              ...waiters.map((item) {
                                final row =
                                    Map<String, dynamic>.from(item as Map);
                                return Card(
                                  child: ListTile(
                                    title: Text(
                                        row['employeeName']?.toString() ??
                                            'Staff'),
                                    subtitle: Text(
                                      'Orders: ${row['orders']} · Completed: ${row['completedOrders']} · Cancelled: ${row['cancelledOrders']} · Open: ${row['openOrders']}\\nSales share: ${row['salesContributionPercent']}%',
                                    ),
                                    trailing: Text(_money(row['sales']),
                                        textAlign: TextAlign.end),
                                  ),
                                );
                              }),
                            _sectionTitle('Kitchen preparation'),
                            if (kitchen.isEmpty)
                              _empty(
                                  'No matched preparing-to-ready records were found. New records will appear as staff use the kitchen workflow.')
                            else
                              ...kitchen.map((item) {
                                final row =
                                    Map<String, dynamic>.from(item as Map);
                                final average = row['averagePrepMinutes'];
                                return Card(
                                  child: ListTile(
                                    title: Text(
                                        row['employeeName']?.toString() ??
                                            'Kitchen staff'),
                                    subtitle: Text(
                                      'Ready tickets: ${row['readyTickets']} · Measured tickets: ${row['measuredTickets']}',
                                    ),
                                    trailing: Text(average == null
                                        ? 'N/A'
                                        : '$average min'),
                                  ),
                                );
                              }),
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(14),
                                child: Text(
                                  'Kitchen delay counts are not shown because no kitchen SLA or promised-ready time is configured. Preparation averages use recorded preparing and ready timestamps only.',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _summary(String label, dynamic value) => SizedBox(
        width: 135,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(value?.toString() ?? '0',
                style: Theme.of(context).textTheme.titleMedium),
          ],
        ),
      );
}
