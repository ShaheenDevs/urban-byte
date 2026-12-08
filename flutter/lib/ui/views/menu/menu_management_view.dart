import 'package:flutter/material.dart';
import '../../../app/app.locator.dart';
import '../../../services/operations_service.dart';

class MenuManagementView extends StatefulWidget {
  const MenuManagementView({super.key});
  @override
  State<MenuManagementView> createState() => _MenuManagementViewState();
}

class _MenuManagementViewState extends State<MenuManagementView> {
  final _api = locator<OperationsService>();
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _products = [];
  bool _loading = true;
  String? _error;
  String _search = '';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([_api.menuCategories(), _api.menu()]);
      if (!mounted) return;
      setState(() {
        _categories = results[0].where((e) => e['isActive'] != false).toList();
        _products = results[1].where((e) => e['isActive'] != false).toList();
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _message(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _categoryDialog([Map<String, dynamic>? item]) async {
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final description = TextEditingController(text: item?['description']?.toString() ?? '');
    final save = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: Text(item == null ? 'Add category' : 'Edit category'),
      content: SizedBox(width: 420, child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Category name')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'Description')),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
      ],
    ));
    if (save == true) {
      try {
        if (name.text.trim().isEmpty) throw Exception('Enter category name.');
        if (item == null) {
          await _api.createMenuCategory(name: name.text.trim(), description: description.text.trim());
        } else {
          await _api.updateMenuCategory(item['id'].toString(), name: name.text.trim(), description: description.text.trim());
        }
        await _load();
      } catch (e) { _message(e.toString()); }
    }
    name.dispose(); description.dispose();
  }

  Future<void> _productDialog([Map<String, dynamic>? item]) async {
    if (_categories.isEmpty) { _message('Add a category first.'); return; }
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final description = TextEditingController(text: item?['description']?.toString() ?? '');
    final variants = (item?['variants'] as List? ?? []).map((v) => Map<String, dynamic>.from(v as Map)).toList();
    Map<String, dynamic>? defaultVariant;
    for (final v in variants) { if (v['isDefault'] == true) defaultVariant = v; }
    defaultVariant ??= variants.isEmpty ? null : variants.first;
    final price = TextEditingController(text: defaultVariant?['basePrice']?.toString() ?? '');
    String categoryId = item?['category'] is Map ? item!['category']['id'].toString() : _categories.first['id'].toString();
    final save = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, setDialogState) => AlertDialog(
      title: Text(item == null ? 'Add menu item' : 'Edit menu item'),
      content: SizedBox(width: 460, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, autofocus: true, decoration: const InputDecoration(labelText: 'Item name *')),
        DropdownButtonFormField<String>(
          value: categoryId,
          decoration: const InputDecoration(labelText: 'Category'),
          items: _categories.map((c) => DropdownMenuItem(value: c['id'].toString(), child: Text(c['name'].toString()))).toList(),
          onChanged: (v) => setDialogState(() => categoryId = v ?? categoryId),
        ),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'Description')),
        TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Default variant price (PKR)')),
        if (variants.length > 1) const Text('Other existing variants will be kept unchanged.', style: TextStyle(fontSize: 12)),
      ]))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save item')),
      ],
    )));
    if (save == true) {
      final parsedPrice = double.tryParse(price.text.trim());
      try {
        if (name.text.trim().isEmpty || parsedPrice == null || parsedPrice < 0) throw Exception('Enter item name and a valid price.');
        if (item == null) {
          await _api.createMenuProduct(name: name.text.trim(), categoryId: categoryId, description: description.text.trim(), price: parsedPrice);
        } else {
          final updated = variants.map((v) {
            final copy = Map<String, dynamic>.from(v);
            if (defaultVariant != null && v['id'].toString() == defaultVariant!['id'].toString()) copy['basePrice'] = parsedPrice;
            return copy;
          }).toList();
          await _api.updateMenuProduct(id: item['id'].toString(), name: name.text.trim(), categoryId: categoryId, description: description.text.trim(), variants: updated);
        }
        await _load();
      } catch (e) { _message(e.toString()); }
    }
    name.dispose(); description.dispose(); price.dispose();
  }

  Future<bool> _confirm(String title, String message) async => await showDialog<bool>(
    context: context, builder: (ctx) => AlertDialog(
      title: Text(title), content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Archive')),
      ],
    ),
  ) ?? false;

  Future<void> _archiveProduct(Map<String, dynamic> item) async {
    if (!await _confirm('Archive menu item?', item['name'].toString() + ' will be hidden from POS. Order history remains safe.')) return;
    try { await _api.archiveMenuProduct(item['id'].toString()); await _load(); }
    catch (e) { _message(e.toString()); }
  }

  Future<void> _archiveCategory(Map<String, dynamic> item) async {
    if (!await _confirm('Archive category?', 'Move or archive its active products first.')) return;
    try { await _api.archiveMenuCategory(item['id'].toString()); await _load(); }
    catch (e) { _message(e.toString()); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Menu Management'), actions: [
      IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _loading ? null : () => _productDialog(),
      icon: const Icon(Icons.add), label: const Text('Add menu item'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center), const SizedBox(height: 12),
          FilledButton(onPressed: _load, child: const Text('Retry')),
        ]))
      : RefreshIndicator(onRefresh: _load, child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 90), children: [
          Row(children: [
            Expanded(child: Text('Menu items', style: Theme.of(context).textTheme.titleLarge)),
            Text(_products.length.toString() + ' items'),
          ]),
          const SizedBox(height: 10),
          TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search menu items', border: OutlineInputBorder(), isDense: true),
            onChanged: (v) => setState(() => _search = v.trim().toLowerCase())),
          const SizedBox(height: 12),
          if (_products.isEmpty) const Card(child: Padding(padding: EdgeInsets.all(20), child: Text('No menu items yet. Add your first item.'))),
          ..._products.where((p) => p['name'].toString().toLowerCase().contains(_search)).map((p) {
            final category = p['category'] is Map ? p['category']['name'].toString() : 'Uncategorised';
            final vars = (p['variants'] as List? ?? []);
            Map? chosen;
            for (final v in vars) { if ((v as Map)['isDefault'] == true) chosen = v; }
            chosen ??= vars.isEmpty ? null : vars.first as Map;
            final amount = chosen == null ? 'No price' : 'PKR ' + chosen['basePrice'].toString();
            return Card(child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.restaurant_menu)),
              title: Text(p['name'].toString()),
              subtitle: Text(category + ' • ' + amount),
              trailing: PopupMenuButton<String>(
                onSelected: (v) => v == 'edit' ? _productDialog(p) : _archiveProduct(p),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'archive', child: Text('Delete / Archive')),
                ],
              ),
              onTap: () => _productDialog(p),
            ));
          }),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(child: Text('Categories', style: Theme.of(context).textTheme.titleLarge)),
            TextButton.icon(onPressed: () => _categoryDialog(), icon: const Icon(Icons.add), label: const Text('Add category')),
          ]),
          ..._categories.map((c) => Card(child: ListTile(
            leading: const Icon(Icons.category_outlined),
            title: Text(c['name'].toString()),
            subtitle: Text(c['description']?.toString() ?? ''),
            trailing: Wrap(children: [
              IconButton(onPressed: () => _categoryDialog(c), icon: const Icon(Icons.edit_outlined)),
              IconButton(onPressed: () => _archiveCategory(c), icon: const Icon(Icons.delete_outline)),
            ]),
          ))),
        ])),
  );
}
