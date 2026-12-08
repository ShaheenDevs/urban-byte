// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import '../../../app/app.locator.dart';
import '../../../services/operations_service.dart';
import '../../../services/payment_service.dart';
import '../../../services/printing_service.dart';

class DashboardOrdersView extends StatefulWidget {
  const DashboardOrdersView({
    super.key,
    required this.title,
    this.statusGroup,
    this.paymentStatusGroup,
    this.paymentStatus,
    this.initialStartDate,
    this.initialEndDate,
    this.initialStartTime,
    this.initialEndTime,
  });
  final String title;
  final String? statusGroup;
  final String? paymentStatusGroup;
  final String? paymentStatus;
  final String? initialStartDate;
  final String? initialEndDate;
  final String? initialStartTime;
  final String? initialEndTime;

  @override
  State<DashboardOrdersView> createState() => _DashboardOrdersViewState();
}

class _DashboardOrdersViewState extends State<DashboardOrdersView> {
  final _api = locator<OperationsService>();
  final _payments = PaymentService();
  List<Map<String, dynamic>> _orders = [];
  bool _loading = true;
  String? _error;
  String _period = 'Today';
  String _status = 'all';
  String _payment = 'all';
  bool _allDates = false;
  String? _startTime;
  String? _endTime;
  late DateTime _start;
  late DateTime _end;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _start = DateTime.tryParse(widget.initialStartDate ?? '') ??
        DateTime(now.year, now.month, now.day);
    _end = DateTime.tryParse(widget.initialEndDate ?? '') ??
        DateTime(now.year, now.month, now.day);
    _startTime = widget.initialStartTime;
    _endTime = widget.initialEndTime;
    if (_startTime != null) _period = 'Custom';
    _allDates = widget.statusGroup == 'open';
    _load();
  }

  String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _setPeriod(String value) async {
    final now = DateTime.now();
    DateTime start;
    DateTime end = DateTime(now.year, now.month, now.day);
    switch (value) {
      case 'Today':
        start = end;
        break;
      case 'Week':
        start = end.subtract(Duration(days: end.weekday - 1));
        break;
      case 'Month':
        start = DateTime(end.year, end.month, 1);
        break;
      case 'Year':
        start = DateTime(end.year, 1, 1);
        break;
      case 'Custom':
        final range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2020),
          lastDate: DateTime(now.year + 2),
          initialDateRange: DateTimeRange(start: _start, end: _end),
        );
        if (range == null) return;
        final startTime = await showTimePicker(
            context: context, initialTime: const TimeOfDay(hour: 0, minute: 0));
        if (startTime == null) return;
        final endTime = await showTimePicker(
            context: context,
            initialTime: const TimeOfDay(hour: 23, minute: 59));
        if (endTime == null) return;
        _startTime =
            '${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}';
        _endTime =
            '${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}';
        start = range.start;
        end = range.end;
        break;
      default:
        start = end;
    }
    if (value != 'Custom') {
      _startTime = null;
      _endTime = null;
    }
    setState(() {
      _period = value;
      _start = start;
      _end = end;
      _allDates = false;
    });
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _orders = await _api.orders(
        statusGroup: widget.statusGroup ??
            (_status == 'open' || _status == 'completed' ? _status : null),
        paymentStatusGroup: widget.paymentStatusGroup ??
            (_payment == 'pending' ? 'pending' : null),
        paymentStatus:
            widget.paymentStatus ?? (_payment == 'paid' ? 'paid' : null),
        startDate: _allDates ? null : _date(_start),
        endDate: _allDates ? null : _date(_end),
        startTime: _allDates ? null : _startTime,
        endTime: _allDates ? null : _endTime,
      );
    } catch (e) {
      _error = e.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  double _paidAmount(Map<String, dynamic> order) {
    final payments = order['payments'] as List? ?? [];
    return payments
        .where((payment) => payment['status'] == 'verified')
        .fold<double>(
          0,
          (sum, payment) =>
              sum + (double.tryParse('${payment['amount'] ?? 0}') ?? 0),
        );
  }

  String _itemsSummary(Map<String, dynamic> order) {
    final items = order['items'] as List? ?? [];
    return items
        .map((item) => '${item['quantity']} × ${item['productName']}')
        .join(', ');
  }

  String _money(dynamic value) {
    final amount = double.tryParse('${value ?? 0}') ?? 0;
    return 'PKR ${amount.toStringAsFixed(2)}';
  }

  Future<void> _showOrderDetails(Map<String, dynamic> order) async {
    final items = (order['items'] as List? ?? [])
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final payments = (order['payments'] as List? ?? [])
        .map((payment) => Map<String, dynamic>.from(payment as Map))
        .toList();
    final orderId = order['id']?.toString() ?? '';
    final total = double.tryParse('${order['grandTotal'] ?? 0}') ?? 0;
    final paid = _paidAmount(order);
    final due = (total - paid).clamp(0, total).toDouble();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Order ${order['orderNumber'] ?? orderId}'),
        content: SizedBox(
          width: 620,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(spacing: 8, runSpacing: 8, children: [
                  Chip(label: Text('${order['orderType'] ?? 'Order'}')),
                  Chip(label: Text('${order['status'] ?? 'Unknown'}')),
                  Chip(label: Text('${order['paymentStatus'] ?? 'Unpaid'}')),
                ]),
                const Divider(),
                Text('Customer', style: Theme.of(context).textTheme.titleSmall),
                Text('Name: ${order['customerName'] ?? '-'}'),
                Text('Phone: ${order['customerPhone'] ?? '-'}'),
                Text('Table: ${order['tableLabel'] ?? '-'}'),
                if ((order['deliveryAddress'] ?? '').toString().isNotEmpty)
                  Text('Delivery: ${order['deliveryAddress']}'),
                const SizedBox(height: 12),
                Text('Items', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                ...items.map((item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                  '${item['quantity'] ?? 0} × ${item['productName'] ?? 'Item'}'
                                  '${(item['variantName'] ?? '').toString().isEmpty ? '' : ' • ${item['variantName']}'}'),
                            ),
                            const SizedBox(width: 12),
                            Text(_money(item['lineTotal'] ?? item['total'])),
                          ]),
                    )),
                const Divider(),
                _detailAmountRow('Subtotal', order['subtotal']),
                _detailAmountRow('Discount', order['discountAmount']),
                _detailAmountRow('Tax', order['taxAmount']),
                _detailAmountRow(
                    'Service charge', order['serviceChargeAmount']),
                _detailAmountRow('Delivery charges', order['deliveryCharge']),
                const Divider(),
                _detailAmountRow('Grand total', order['grandTotal'],
                    strong: true),
                _detailAmountRow('Verified paid', _paidAmount(order)),
                _detailAmountRow(
                  'Remaining due',
                  ((double.tryParse('${order['grandTotal'] ?? 0}') ?? 0) -
                          _paidAmount(order))
                      .clamp(0,
                          double.tryParse('${order['grandTotal'] ?? 0}') ?? 0),
                  strong: true,
                ),
                if (payments.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Payment history',
                      style: Theme.of(context).textTheme.titleSmall),
                  ...payments.map((payment) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                            '${payment['method'] ?? 'Payment'} • ${_money(payment['amount'])}'),
                        subtitle: Text([
                          payment['status'] ?? 'unknown',
                          if ((payment['reference'] ?? '')
                              .toString()
                              .isNotEmpty)
                            'Ref: ${payment['reference']}',
                        ].join(' • ')),
                        trailing: const Icon(Icons.payments_outlined, size: 18),
                      )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (due > 0.009)
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(dialogContext);
                _recordPayment(order);
              },
              icon: const Icon(Icons.add_card_outlined),
              label: const Text('Record payment'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: orderId.isEmpty
                ? null
                : () async {
                    try {
                      await PrintingService().enqueueReceipt(orderId);
                      if (!dialogContext.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content:
                                Text('Receipt added to the printer queue.')),
                      );
                    } catch (e) {
                      if (!dialogContext.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Could not queue receipt: $e')),
                      );
                    }
                  },
            icon: const Icon(Icons.print_outlined),
            label: const Text('Print receipt'),
          ),
        ],
      ),
    );
  }

  Future<void> _recordPayment(Map<String, dynamic> order) async {
    final orderId = order['id']?.toString();
    if (orderId == null || orderId.isEmpty) return;
    final total = double.tryParse('${order['grandTotal'] ?? 0}') ?? 0;
    final due = (total - _paidAmount(order)).clamp(0, total).toDouble();
    if (due <= 0) {
      _message('This order is already fully paid.');
      return;
    }
    final amount = TextEditingController(text: due.toStringAsFixed(2));
    final reference = TextEditingController();
    var method = 'cash';
    var saving = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Receive payment · ${order['orderNumber'] ?? orderId}'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Remaining due: ${_money(due)}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                TextField(
                  controller: amount,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration:
                      const InputDecoration(labelText: 'Amount received (PKR)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration:
                      const InputDecoration(labelText: 'Payment method'),
                  items: const [
                    DropdownMenuItem(value: 'cash', child: Text('Cash')),
                    DropdownMenuItem(
                        value: 'easypaisa', child: Text('Easypaisa')),
                    DropdownMenuItem(
                        value: 'jazzcash', child: Text('JazzCash')),
                    DropdownMenuItem(value: 'card', child: Text('Card')),
                    DropdownMenuItem(
                        value: 'bank_transfer', child: Text('Bank transfer')),
                  ],
                  onChanged: saving
                      ? null
                      : (value) =>
                          setDialogState(() => method = value ?? 'cash'),
                ),
                if (method != 'cash')
                  TextField(
                    controller: reference,
                    decoration: const InputDecoration(
                      labelText: 'Transaction reference (optional)',
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      final received = double.tryParse(amount.text.trim());
                      if (received == null || received <= 0 || received > due) {
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          const SnackBar(
                              content: Text(
                                  'Enter an amount greater than zero and no more than the remaining due.')),
                        );
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final payment = await _payments.record(
                          orderId: orderId,
                          amount: received,
                          method: method,
                          reference: reference.text,
                          markReceived: true,
                        );
                        final verified = payment['status'] == 'verified';
                        if (dialogContext.mounted) Navigator.pop(dialogContext);
                        if (!mounted) return;
                        await _load();
                        if (mounted) {
                          _message(verified
                              ? 'Payment received and verified.'
                              : 'Payment recorded as pending verification.');
                        }
                      } catch (error) {
                        if (dialogContext.mounted) {
                          setDialogState(() => saving = false);
                          ScaffoldMessenger.of(dialogContext).showSnackBar(
                            SnackBar(content: Text(error.toString())),
                          );
                        }
                      }
                    },
              icon: const Icon(Icons.check),
              label:
                  saving ? const Text('Saving...') : const Text('Save payment'),
            ),
          ],
        ),
      ),
    );
    amount.dispose();
    reference.dispose();
  }

  void _message(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _detailAmountRow(String label, dynamic value, {bool strong = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: strong
                      ? const TextStyle(fontWeight: FontWeight.bold)
                      : null)),
          Text(_money(value),
              style:
                  strong ? const TextStyle(fontWeight: FontWeight.bold) : null),
        ]),
      );

  Widget _mobileOrderList() => ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _orders.length,
        itemBuilder: (context, index) {
          final order = _orders[index];
          final total = double.tryParse('${order['grandTotal'] ?? 0}') ?? 0;
          final paid = _paidAmount(order);
          final due = (total - paid).clamp(0, total).toDouble();
          return Card(
            child: ListTile(
              title: Text(
                '${order['orderNumber'] ?? 'Order'} • PKR ${total.toStringAsFixed(2)}',
              ),
              subtitle: Text(
                '${order['orderType']} • ${order['status']} • ${order['paymentStatus']}\n'
                'Paid: PKR ${paid.toStringAsFixed(2)} • Due: PKR ${due.toStringAsFixed(2)}\n'
                '${_itemsSummary(order)}',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.receipt_long_outlined),
              onTap: () => _showOrderDetails(order),
            ),
          );
        },
      );

  Widget _desktopOrderTable() => Scrollbar(
        thumbVisibility: true,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              columnSpacing: 28,
              headingRowHeight: 52,
              dataRowMinHeight: 60,
              dataRowMaxHeight: 88,
              columns: const [
                DataColumn(label: Text('Order')),
                DataColumn(label: Text('Type')),
                DataColumn(label: Text('Status')),
                DataColumn(label: Text('Payment')),
                DataColumn(label: Text('Total'), numeric: true),
                DataColumn(label: Text('Paid'), numeric: true),
                DataColumn(label: Text('Due'), numeric: true),
                DataColumn(label: Text('Items')),
              ],
              rows: _orders.map((order) {
                final total =
                    double.tryParse('${order['grandTotal'] ?? 0}') ?? 0;
                final paid = _paidAmount(order);
                final due = (total - paid).clamp(0, total).toDouble();
                return DataRow(
                    onSelectChanged: (_) => _showOrderDetails(order),
                    cells: [
                      DataCell(Text('${order['orderNumber'] ?? 'Order'}')),
                      DataCell(Text('${order['orderType'] ?? '-'}')),
                      DataCell(Text('${order['status'] ?? '-'}')),
                      DataCell(Text('${order['paymentStatus'] ?? '-'}')),
                      DataCell(Text('PKR ${total.toStringAsFixed(2)}')),
                      DataCell(Text('PKR ${paid.toStringAsFixed(2)}')),
                      DataCell(Text('PKR ${due.toStringAsFixed(2)}')),
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 280),
                          child: Text(
                            _itemsSummary(order),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ]);
              }).toList(),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title), actions: [
          IconButton(
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.refresh)),
        ]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final item in ['Today', 'Week', 'Month', 'Year', 'Custom'])
                ChoiceChip(
                    label: Text(item),
                    selected: _period == item,
                    onSelected: (_) => _setPeriod(item)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(children: [
              Expanded(
                  child: Text(_allDates
                      ? 'All dates'
                      : '${_date(_start)}  →  ${_date(_end)}${_startTime != null ? ' • $_startTime–$_endTime' : ''}')),
              if (widget.statusGroup == null)
                DropdownButton<String>(
                  value: _status,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All orders')),
                    DropdownMenuItem(value: 'open', child: Text('Open')),
                    DropdownMenuItem(
                        value: 'completed', child: Text('Completed')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _status = v);
                    _load();
                  },
                ),
              if (widget.paymentStatusGroup == null &&
                  widget.paymentStatus == null)
                DropdownButton<String>(
                  value: _payment,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All payments')),
                    DropdownMenuItem(value: 'pending', child: Text('Pending')),
                    DropdownMenuItem(value: 'paid', child: Text('Paid')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _payment = v);
                    _load();
                  },
                ),
            ]),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    : _orders.isEmpty
                        ? const Center(
                            child: Text('No orders found for this date range.'),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final desktop = constraints.maxWidth >= 900;
                              return RefreshIndicator(
                                onRefresh: _load,
                                child: desktop
                                    ? _desktopOrderTable()
                                    : _mobileOrderList(),
                              );
                            },
                          ),
          ),
        ]),
      );
}
