import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:scanner_champ/services/supabase_service.dart';
import 'package:scanner_champ/services/local_identity_service.dart';
import 'package:scanner_champ/services/openai_service.dart';
import 'package:scanner_champ/services/export_service.dart';
import 'package:scanner_champ/models/inventory_item.dart';
import 'package:scanner_champ/widgets/inventory_card.dart';

enum InventoryLayout {
  cards,
  compact,
  grid,
  grouped,
  table,
}

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final SupabaseService _supabaseService = SupabaseService();
  final LocalIdentityService _identityService = LocalIdentityService();
  final OpenAIService _openAIService = OpenAIService();
  final ExportService _exportService = ExportService();
  final List<InventoryItem> _inventoryItems = [];
  bool _isLoading = true;
  String _filterStatus = 'all';
  String _searchQuery = '';
  StreamSubscription<List<InventoryItem>>? _inventorySubscription;
  StreamSubscription<bool>? _connectionSubscription;
  InventoryLayout _layout = InventoryLayout.cards;
  LocalIdentity? _identity;
  final GlobalKey _exportKey = GlobalKey();
  final GlobalKey _exportFullKey = GlobalKey();
  Timer? _loadingTimer;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _initializeIdentity();
  }

  @override
  void dispose() {
    _inventorySubscription?.cancel();
    _connectionSubscription?.cancel();
    _loadingTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadInventory() async {
    _loadingTimer?.cancel();
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    _startLoadingTimeout();
    try {
      final items = await _supabaseService.getInventoryItems(
        filter: _filterStatus,
      );
      setState(() {
        _inventoryItems.clear();
        _inventoryItems.addAll(items);
        _isLoading = false;
        _loadError = null;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _loadError = 'Failed to load inventory. Check connection.';
      });
      _showErrorDialog('Failed to load inventory: $e');
    }
  }

  Future<void> _initializeIdentity() async {
    await _supabaseService.initialize();
    final identity = await _identityService.loadIdentity();
    if (!mounted) return;
    setState(() {
      _identity = identity;
    });
    _connectionSubscription?.cancel();
    _connectionSubscription = _supabaseService.connectionStream.listen((_) {
      if (!mounted) return;
      if (_isLoading) {
        _loadInventory();
      }
    });
    _subscribeToInventory(identity);
    _loadInventory();
  }

  void _subscribeToInventory(LocalIdentity identity) {
    _inventorySubscription = _supabaseService
        .getInventoryStream(
          isGuest: identity.isGuest,
          organizationId: identity.organizationId,
          departmentId: identity.departmentId,
        )
        .listen(
      (items) {
        if (!mounted) return;
        setState(() {
          _inventoryItems
            ..clear()
            ..addAll(items);
          _isLoading = false;
          _loadError = null;
        });
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _isLoading = false;
          _loadError = 'Realtime update failed. Pull to retry.';
        });
        _showErrorDialog('Realtime update failed: $error');
      },
    );
  }

  void _startLoadingTimeout() {
    _loadingTimer?.cancel();
    _loadingTimer = Timer(const Duration(seconds: 8), () {
      if (!mounted) return;
      if (_isLoading) {
        setState(() {
          _isLoading = false;
          _loadError = 'Inventory load timed out. Tap retry.';
        });
      }
    });
  }

  List<InventoryItem> get _filteredItems {
    var items = _inventoryItems;

    // Apply status filter
    if (_filterStatus != 'all') {
      items = items.where((item) => item.status == _filterStatus).toList();
    }

    // Apply search filter
    if (_searchQuery.isNotEmpty) {
      items = items
          .where(
            (item) =>
                item.productName.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                ) ||
                item.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                (item.description?.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ??
                    false) ||
                (item.category?.toLowerCase().contains(
                      _searchQuery.toLowerCase(),
                    ) ??
                    false),
          )
          .toList();
    }

    return items;
  }

  void _showErrorDialog(String message) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Error'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _refineSearchWithAI() async {
    if (_searchQuery.isEmpty) return;
    try {
      final refined = await _openAIService.refineInventorySearch(
        _searchQuery,
        _inventoryItems.map((item) => item.toMap()).toList(),
      );
      if (refined == null || refined.isEmpty) return;
      if (!mounted) return;
      setState(() {
        _searchQuery = refined;
      });
    } catch (e) {
      _showErrorDialog('AI search failed: $e');
    }
  }

  void _showEditDialog(InventoryItem item) {
    showDialog(
      context: context,
      builder: (context) => InventoryEditDialog(
        item: item,
        onSave: (updatedItem) async {
          try {
            await _supabaseService.updateInventoryItem(
              updatedItem.id,
              updatedItem.toMap(),
            );
            await _loadInventory();
            Navigator.pop(context);
          } catch (e) {
            _showErrorDialog('Failed to update item: $e');
          }
        },
        onAllocated: (updatedItem) async {
          await _loadInventory();
          if (context.mounted) Navigator.pop(context);
        },
        onDelete: () async {
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Delete Item'),
              content: const Text('Are you sure you want to delete this item?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text(
                    'Delete',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
              ],
            ),
          );

          if (confirmed == true) {
            try {
              await _supabaseService.deleteInventoryItem(item.id);
              await _loadInventory();
              if (context.mounted) Navigator.pop(context);
            } catch (e) {
              _showErrorDialog('Failed to delete item: $e');
            }
          }
        },
      ),
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: TextField(
        decoration: InputDecoration(
          hintText: 'Search products, codes, categories...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchQuery.isEmpty
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_openAIService.isInitialized)
                      IconButton(
                        tooltip: 'AI refine search',
                        onPressed: _refineSearchWithAI,
                        icon: const Icon(Icons.auto_awesome),
                      ),
                    IconButton(
                      onPressed: () {
                        setState(() {
                          _searchQuery = '';
                        });
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onChanged: (value) {
          setState(() {
            _searchQuery = value;
          });
        },
      ),
    );
  }

  Widget _buildFilterChips() {
    const filters = [
      {'value': 'all', 'label': 'All'},
      {'value': 'in_stock', 'label': 'In Stock'},
      {'value': 'out_of_stock', 'label': 'Out of Stock'},
      {'value': 'low_stock', 'label': 'Low Stock'},
      {'value': 'discontinued', 'label': 'Discontinued'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: filters.map((filter) {
          final isSelected = _filterStatus == filter['value'];
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: FilterChip(
              label: Text(filter['label']!),
              selected: isSelected,
              onSelected: (selected) {
                setState(() {
                  _filterStatus = filter['value']!;
                });
                _loadInventory();
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildInventoryList() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.cloud_off,
                size: 56,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: _loadInventory,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (_filteredItems.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 64,
              color: Theme.of(context).disabledColor,
            ),
            const SizedBox(height: 16),
            Text(
              _searchQuery.isNotEmpty ? 'No items found' : 'No inventory items',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (_searchQuery.isEmpty) ...[
              const SizedBox(height: 8),
              const Text('Scan some items to get started'),
            ],
          ],
        ),
      );
    }

    switch (_layout) {
      case InventoryLayout.compact:
        return _buildCompactList();
      case InventoryLayout.grid:
        return _buildGridList();
      case InventoryLayout.grouped:
        return _buildGroupedList();
      case InventoryLayout.table:
        return _buildTableList();
      case InventoryLayout.cards:
      default:
        return _buildCardsList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        RepaintBoundary(
          key: _exportKey,
          child: Column(
            children: [
              _buildSummaryPanel(),
              _buildStatusBreakdown(),
              _buildExportRow(),
              _buildSearchBar(),
              _buildFilterChips(),
              _buildLayoutSelector(),
              const SizedBox(height: 16),
              Expanded(child: _buildInventoryList()),
            ],
          ),
        ),
        Offstage(
          offstage: true,
          child: _buildFullExportCanvas(context),
        ),
      ],
    );
  }

  Widget _buildExportRow() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Text(
            'Exports',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const Spacer(),
          FilledButton.tonalIcon(
            onPressed: _copyInventoryText,
            icon: const Icon(Icons.copy),
            label: const Text('Copy'),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            tooltip: 'Export inventory',
            onSelected: _handleExportAction,
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'txt',
                child: Text('Save TXT'),
              ),
              const PopupMenuItem(
                value: 'xml',
                child: Text('Save XML'),
              ),
              const PopupMenuItem(
                value: 'png',
                child: Text('Save PNG'),
              ),
              const PopupMenuItem(
                value: 'png_full',
                child: Text('Save Full PNG'),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceVariant,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(Icons.download, color: scheme.primary),
                  const SizedBox(width: 6),
                  const Text('Export'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleExportAction(String action) async {
    switch (action) {
      case 'txt':
        await _saveTextExport();
        break;
      case 'xml':
        await _saveXmlExport();
        break;
      case 'png':
        await _savePngExport();
        break;
      case 'png_full':
        await _saveFullPngExport();
        break;
      default:
        break;
    }
  }

  String _buildExportHeader() {
    final now = DateFormat('y-MM-dd HH:mm:ss').format(DateTime.now());
    return 'Scanner Champ Inventory Export\nGenerated: $now\nTotal items: ${_inventoryItems.length}\n';
  }

  String _buildTextExport() {
    final buffer = StringBuffer();
    buffer.writeln(_buildExportHeader());
    for (final item in _inventoryItems) {
      buffer.writeln('Name: ${item.productName}');
      buffer.writeln('Code: ${item.code}');
      buffer.writeln('Qty: ${item.quantity}');
      buffer.writeln('Status: ${item.status}');
      if (item.category != null && item.category!.isNotEmpty) {
        buffer.writeln('Category: ${item.category}');
      }
      if (item.location != null && item.location!.isNotEmpty) {
        buffer.writeln('Location: ${item.location}');
      }
      if (item.lastAction != null) {
        buffer.writeln('Last Action: ${item.lastAction}');
      }
      if (item.lastActionAt != null) {
        buffer.writeln(
          'Action Time: ${DateFormat('y-MM-dd HH:mm').format(item.lastActionAt!)}',
        );
      }
      buffer.writeln('---');
    }
    return buffer.toString();
  }

  String _xmlEscape(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  String _buildXmlExport() {
    final now = DateFormat('y-MM-dd HH:mm:ss').format(DateTime.now());
    final buffer = StringBuffer();
    buffer.writeln('<?xml version="1.0" encoding="UTF-8"?>');
    buffer.writeln(
      '<inventory generated_at="${_xmlEscape(now)}" total="${_inventoryItems.length}">',
    );
    for (final item in _inventoryItems) {
      buffer.writeln('  <item id="${_xmlEscape(item.id)}">');
      buffer.writeln('    <name>${_xmlEscape(item.productName)}</name>');
      buffer.writeln('    <code>${_xmlEscape(item.code)}</code>');
      buffer.writeln('    <quantity>${item.quantity}</quantity>');
      buffer.writeln('    <status>${_xmlEscape(item.status)}</status>');
      if (item.category != null) {
        buffer.writeln('    <category>${_xmlEscape(item.category!)}</category>');
      }
      if (item.location != null) {
        buffer.writeln('    <location>${_xmlEscape(item.location!)}</location>');
      }
      if (item.description != null) {
        buffer.writeln(
          '    <description>${_xmlEscape(item.description!)}</description>',
        );
      }
      if (item.lastAction != null) {
        buffer.writeln(
          '    <last_action>${_xmlEscape(item.lastAction!)}</last_action>',
        );
      }
      if (item.lastActionAt != null) {
        buffer.writeln(
          '    <last_action_at>${_xmlEscape(item.lastActionAt!.toIso8601String())}</last_action_at>',
        );
      }
      buffer.writeln('  </item>');
    }
    buffer.writeln('</inventory>');
    return buffer.toString();
  }

  Future<void> _copyInventoryText() async {
    final text = _buildTextExport();
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Inventory copied to clipboard')),
    );
  }

  Future<void> _saveTextExport() async {
    final filename =
        'inventory_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.txt';
    final path = await _exportService.saveText(filename, _buildTextExport());
    _showExportResult(path);
  }

  Future<void> _saveXmlExport() async {
    final filename =
        'inventory_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.xml';
    final path = await _exportService.saveText(filename, _buildXmlExport());
    _showExportResult(path);
  }

  Future<void> _savePngExport() async {
    final boundary = _exportKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) {
      _showErrorDialog('Unable to capture inventory view.');
      return;
    }
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      _showErrorDialog('Unable to export PNG.');
      return;
    }
    final bytes = Uint8List.view(byteData.buffer);
    final filename =
        'inventory_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.png';
    final path = await _exportService.saveBytes(
      filename,
      bytes,
      mimeType: 'image/png',
    );
    _showExportResult(path);
  }

  Future<void> _saveFullPngExport() async {
    final boundary = _exportFullKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (boundary == null) {
      _showErrorDialog('Unable to capture full inventory view.');
      return;
    }
    final image = await boundary.toImage(pixelRatio: 2.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      _showErrorDialog('Unable to export PNG.');
      return;
    }
    final bytes = Uint8List.view(byteData.buffer);
    final filename =
        'inventory_full_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.png';
    final path = await _exportService.saveBytes(
      filename,
      bytes,
      mimeType: 'image/png',
    );
    _showExportResult(path);
  }

  void _showExportResult(String? path) {
    if (!mounted) return;
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Export cancelled')),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Export saved: $path')),
    );
  }

  Widget _buildFullExportCanvas(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateFormat('y-MM-dd HH:mm:ss').format(DateTime.now());
    return OverflowBox(
      alignment: Alignment.topLeft,
      minWidth: 0,
      maxWidth: double.infinity,
      minHeight: 0,
      maxHeight: double.infinity,
      child: Material(
        color: scheme.surface,
        child: RepaintBoundary(
          key: _exportFullKey,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: MediaQuery.of(context).size.width,
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Scanner Champ Inventory',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Generated: $now',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      _buildSummaryChip(
                        'Total',
                        _inventoryItems.length.toString(),
                      ),
                      _buildSummaryChip(
                        'Low',
                        _inventoryItems
                            .where(
                              (item) =>
                                  item.status == 'low_stock' ||
                                  (item.minStockLevel != null &&
                                      item.quantity <= item.minStockLevel!) ||
                                  item.quantity < 2,
                            )
                            .length
                            .toString(),
                      ),
                      _buildSummaryChip(
                        'Out',
                        _inventoryItems
                            .where((item) => item.status == 'out_of_stock')
                            .length
                            .toString(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 8),
                  for (final item in _inventoryItems) _buildExportItemCard(item),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryChip(String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceVariant,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          color: scheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildExportItemCard(InventoryItem item) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceVariant.withOpacity(0.4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.productName,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('Code: ${item.code}'),
              Text('Qty: ${item.quantity}'),
              Text('Status: ${item.status}'),
              if (item.category != null && item.category!.isNotEmpty)
                Text('Category: ${item.category}'),
              if (item.location != null && item.location!.isNotEmpty)
                Text('Location: ${item.location}'),
            ],
          ),
          if (item.description != null && item.description!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(item.description!),
          ],
          if (item.lastActionAt != null) ...[
            const SizedBox(height: 6),
            Text(
              'Last action: ${item.lastAction ?? 'update'} at ${DateFormat('yMMMd HH:mm').format(item.lastActionAt!)}',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLayoutSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SegmentedButton<InventoryLayout>(
        segments: const [
          ButtonSegment(
            value: InventoryLayout.cards,
            icon: Icon(Icons.view_agenda_outlined),
            label: Text('Cards'),
          ),
          ButtonSegment(
            value: InventoryLayout.compact,
            icon: Icon(Icons.view_list_outlined),
            label: Text('Compact'),
          ),
          ButtonSegment(
            value: InventoryLayout.grid,
            icon: Icon(Icons.grid_view_outlined),
            label: Text('Grid'),
          ),
          ButtonSegment(
            value: InventoryLayout.grouped,
            icon: Icon(Icons.category_outlined),
            label: Text('Grouped'),
          ),
          ButtonSegment(
            value: InventoryLayout.table,
            icon: Icon(Icons.table_rows_outlined),
            label: Text('Table'),
          ),
        ],
        selected: {_layout},
        onSelectionChanged: (value) {
          setState(() {
            _layout = value.first;
          });
        },
      ),
    );
  }

  Widget _buildStatusBreakdown() {
    final total = _inventoryItems.length;
    if (total == 0) {
      return const SizedBox.shrink();
    }
    final counts = <String, int>{};
    for (final item in _inventoryItems) {
      counts[item.status] = (counts[item.status] ?? 0) + 1;
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Inventory Status Breakdown',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              ...counts.entries.map((entry) {
                final ratio = entry.value / total;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 90,
                        child: Text(
                          entry.key.replaceAll('_', ' '),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: ratio,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .surfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text('${(ratio * 100).toStringAsFixed(0)}%'),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCardsList() {
    return RefreshIndicator(
      onRefresh: _loadInventory,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredItems.length,
        itemBuilder: (context, index) {
          final item = _filteredItems[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InventoryCard(
              item: item,
              onTap: () => _showEditDialog(item),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCompactList() {
    return RefreshIndicator(
      onRefresh: _loadInventory,
      child: ListView.separated(
        padding: const EdgeInsets.all(8),
        itemCount: _filteredItems.length,
        separatorBuilder: (context, index) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = _filteredItems[index];
          return ListTile(
            title: Text(item.productName),
            subtitle: Text('${item.code} - ${item.quantity} in stock'),
            trailing: _buildStatusChip(item.status),
            onTap: () => _showEditDialog(item),
          );
        },
      ),
    );
  }

  Widget _buildGridList() {
    return RefreshIndicator(
      onRefresh: _loadInventory,
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _filteredItems.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 0.85,
        ),
        itemBuilder: (context, index) {
          final item = _filteredItems[index];
          return InventoryCard(
            item: item,
            onTap: () => _showEditDialog(item),
          );
        },
      ),
    );
  }

  Widget _buildGroupedList() {
    final groups = <String, List<InventoryItem>>{};
    for (final item in _filteredItems) {
      final key = item.category ?? 'Uncategorized';
      groups.putIfAbsent(key, () => []).add(item);
    }

    final entries = groups.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return RefreshIndicator(
      onRefresh: _loadInventory,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final entry = entries[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.key,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...entry.value.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InventoryCard(
                      item: item,
                      onTap: () => _showEditDialog(item),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTableList() {
    return RefreshIndicator(
      onRefresh: _loadInventory,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        scrollDirection: Axis.vertical,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: const [
              DataColumn(label: Text('Name')),
              DataColumn(label: Text('Code')),
              DataColumn(label: Text('Qty')),
              DataColumn(label: Text('Status')),
              DataColumn(label: Text('Category')),
              DataColumn(label: Text('Location')),
            ],
            rows: _filteredItems.map((item) {
              return DataRow(
                cells: [
                  DataCell(Text(item.productName), onTap: () => _showEditDialog(item)),
                  DataCell(Text(item.code), onTap: () => _showEditDialog(item)),
                  DataCell(Text(item.quantity.toString()),
                      onTap: () => _showEditDialog(item)),
                  DataCell(Text(item.status.replaceAll('_', ' ')),
                      onTap: () => _showEditDialog(item)),
                  DataCell(Text(item.category ?? '-'),
                      onTap: () => _showEditDialog(item)),
                  DataCell(Text(item.location ?? '-'),
                      onTap: () => _showEditDialog(item)),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    final scheme = Theme.of(context).colorScheme;
    Color backgroundColor;
    Color textColor;
    String label;

    switch (status) {
      case 'in_stock':
        backgroundColor = Colors.green.shade100;
        textColor = Colors.green.shade800;
        label = 'In Stock';
        break;
      case 'out_of_stock':
        backgroundColor = Colors.red.shade100;
        textColor = Colors.red.shade800;
        label = 'Out';
        break;
      case 'low_stock':
        backgroundColor = Colors.orange.shade100;
        textColor = Colors.orange.shade800;
        label = 'Low';
        break;
      case 'discontinued':
        backgroundColor = Colors.grey.shade300;
        textColor = Colors.grey.shade700;
        label = 'Stopped';
        break;
      case 'pending':
        backgroundColor = Colors.blue.shade100;
        textColor = Colors.blue.shade800;
        label = 'Pending';
        break;
      default:
        backgroundColor = scheme.surfaceVariant;
        textColor = scheme.onSurfaceVariant;
        label = status.replaceAll('_', ' ');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildSummaryPanel() {
    final scheme = Theme.of(context).colorScheme;
    final total = _inventoryItems.length;
    final lowStock = _inventoryItems
        .where(
          (item) =>
              item.status == 'low_stock' ||
              (item.minStockLevel != null &&
                  item.quantity <= item.minStockLevel!) ||
              item.quantity < 2,
        )
        .length;
    final outOfStock =
        _inventoryItems.where((item) => item.status == 'out_of_stock').length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: _buildSummaryStat(
                  label: 'Total',
                  value: total.toString(),
                  color: scheme.primary,
                ),
              ),
              Expanded(
                child: _buildSummaryStat(
                  label: 'Low',
                  value: lowStock.toString(),
                  color: scheme.tertiary,
                ),
              ),
              Expanded(
                child: _buildSummaryStat(
                  label: 'Out',
                  value: outOfStock.toString(),
                  color: scheme.error,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryStat({
    required String label,
    required String value,
    required Color color,
  }) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class InventoryEditDialog extends StatefulWidget {
  final InventoryItem item;
  final Function(InventoryItem) onSave;
  final Function() onDelete;
  final Function(InventoryItem) onAllocated;

  const InventoryEditDialog({
    super.key,
    required this.item,
    required this.onSave,
    required this.onDelete,
    required this.onAllocated,
  });

  @override
  State<InventoryEditDialog> createState() => _InventoryEditDialogState();
}

class _InventoryEditDialogState extends State<InventoryEditDialog> {
  final SupabaseService _supabaseService = SupabaseService();
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  late TextEditingController _quantityController;
  late TextEditingController _locationController;
  late TextEditingController _priceController;
  late TextEditingController _minStockController;
  late TextEditingController _maxStockController;
  late TextEditingController _supplierController;
  late TextEditingController _allocationTypeController;
  late TextEditingController _allocationQtyController;
  late TextEditingController _allocationNotesController;

  late String _selectedStatus;
  late String _selectedCategory;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.item.productName);
    _descriptionController = TextEditingController(
      text: widget.item.description ?? '',
    );
    _quantityController = TextEditingController(
      text: widget.item.quantity.toString(),
    );
    _locationController = TextEditingController(
      text: widget.item.location ?? '',
    );
    _priceController = TextEditingController(
      text: widget.item.price?.toString() ?? '',
    );
    _minStockController = TextEditingController(
      text: widget.item.minStockLevel?.toString() ?? '',
    );
    _maxStockController = TextEditingController(
      text: widget.item.maxStockLevel?.toString() ?? '',
    );
    _supplierController = TextEditingController(
      text: widget.item.supplier ?? '',
    );
    _allocationTypeController = TextEditingController();
    _allocationQtyController = TextEditingController(text: '1');
    _allocationNotesController = TextEditingController();

    _selectedStatus = widget.item.status;
    _selectedCategory = widget.item.category ?? 'Other';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _quantityController.dispose();
    _locationController.dispose();
    _priceController.dispose();
    _minStockController.dispose();
    _maxStockController.dispose();
    _supplierController.dispose();
    _allocationTypeController.dispose();
    _allocationQtyController.dispose();
    _allocationNotesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Edit Inventory Item',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            if (widget.item.lastActionAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'Last action time: ${DateFormat('yMMMd HH:mm').format(widget.item.lastActionAt!)}',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 24),
            _buildFormField(_nameController, 'Product Name', Icons.label),
            const SizedBox(height: 16),
            _buildFormField(
              _descriptionController,
              'Description',
              Icons.description,
              maxLines: 2,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildFormField(
                    _quantityController,
                    'Quantity',
                    Icons.numbers,
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildFormField(
                    _priceController,
                    'Price',
                    Icons.attach_money,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildFormField(_locationController, 'Location', Icons.location_on),
            const SizedBox(height: 16),
            _buildFormField(_supplierController, 'Supplier', Icons.business),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildFormField(
                    _minStockController,
                    'Min Stock',
                    Icons.arrow_downward,
                    keyboardType: TextInputType.number,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildFormField(
                    _maxStockController,
                    'Max Stock',
                    Icons.arrow_upward,
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _buildDropdown(
              'Status',
              _selectedStatus,
              [
                'pending',
                'in_stock',
                'out_of_stock',
                'low_stock',
                'discontinued',
              ],
              (value) {
                setState(() => _selectedStatus = value!);
              },
            ),
            const SizedBox(height: 16),
            _buildDropdown(
              'Category',
              _selectedCategory,
              [
                'Electronics',
                'Clothing',
                'Food',
                'Books',
                'Home & Garden',
                'Health & Beauty',
                'Sports',
                'Toys',
                'Automotive',
                'Office Supplies',
                'Other',
              ],
              (value) {
                setState(() => _selectedCategory = value!);
              },
            ),
            const SizedBox(height: 24),
            const Text(
              'Allocate Items',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildFormField(
                    _allocationTypeController,
                    'Allocation Type',
                    Icons.assignment_ind,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _buildFormField(
                    _allocationQtyController,
                    'Qty',
                    Icons.remove_circle_outline,
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildFormField(
              _allocationNotesController,
              'Notes',
              Icons.note_alt,
              maxLines: 2,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: ElevatedButton.icon(
                onPressed: _allocateItem,
                icon: const Icon(Icons.outbox),
                label: const Text('Allocate'),
              ),
            ),
            const SizedBox(height: 32),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: widget.onDelete,
                  child: const Text(
                    'Delete',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: _saveItem,
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _allocateItem() async {
    final type = _allocationTypeController.text.trim();
    final qty = int.tryParse(_allocationQtyController.text) ?? 0;
    if (type.isEmpty || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter allocation type and quantity')),
      );
      return;
    }

    try {
      final updatedItem = await _supabaseService.allocateInventoryItem(
        code: widget.item.code,
        allocationType: type,
        quantity: qty,
        notes: _allocationNotesController.text.trim().isEmpty
            ? null
            : _allocationNotesController.text.trim(),
      );
      widget.onAllocated(updatedItem);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Allocation failed: $e')),
      );
    }
  }

  Widget _buildFormField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      maxLines: maxLines,
      keyboardType: keyboardType,
    );
  }

  Widget _buildDropdown(
    String label,
    String value,
    List<String> options,
    Function(String?) onChanged,
  ) {
    return DropdownButtonFormField<String>(
      value: value,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
      items: options.map((String option) {
        return DropdownMenuItem<String>(
          value: option,
          child: Text(option.replaceAll('_', ' ').toTitleCase()),
        );
      }).toList(),
      onChanged: onChanged,
    );
  }

  void _saveItem() {
    final updatedItem = widget.item.copyWith(
      productName: _nameController.text,
      description: _descriptionController.text.isEmpty
          ? null
          : _descriptionController.text,
      quantity: int.tryParse(_quantityController.text) ?? widget.item.quantity,
      location: _locationController.text.isEmpty
          ? null
          : _locationController.text,
      status: _selectedStatus,
      category: _selectedCategory,
      price: double.tryParse(_priceController.text),
      minStockLevel: int.tryParse(_minStockController.text),
      maxStockLevel: int.tryParse(_maxStockController.text),
      supplier: _supplierController.text.isEmpty
          ? null
          : _supplierController.text,
      updatedAt: DateTime.now(),
    );

    widget.onSave(updatedItem);
  }
}

extension StringExtension on String {
  String toTitleCase() {
    return split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }
}
