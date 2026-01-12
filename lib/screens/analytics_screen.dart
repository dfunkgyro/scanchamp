import 'package:flutter/material.dart';
import 'package:scanner_champ/services/supabase_service.dart';
import 'package:scanner_champ/models/inventory_item.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final SupabaseService _supabaseService = SupabaseService();
  List<InventoryItem> _inventoryItems = [];
  bool _isLoading = true;
  Map<String, dynamic> _analyticsData = {};

  @override
  void initState() {
    super.initState();
    _loadAnalytics();
  }

  Future<void> _loadAnalytics() async {
    try {
      final items = await _supabaseService.getInventoryItems();
      final analytics = await _supabaseService.getAnalytics();

      setState(() {
        _inventoryItems = items;
        _analyticsData = analytics;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Map<String, int> _getStatusCounts() {
    final counts = <String, int>{};
    for (final item in _inventoryItems) {
      counts[item.status] = (counts[item.status] ?? 0) + 1;
    }
    return counts;
  }

  Map<String, int> _getCategoryCounts() {
    final counts = <String, int>{};
    for (final item in _inventoryItems) {
      if (item.category != null) {
        counts[item.category!] = (counts[item.category!] ?? 0) + 1;
      }
    }
    return counts;
  }

  List<InventoryItem> _getLowStockItems() {
    return _inventoryItems.where((item) {
      return item.status == 'low_stock' ||
          (item.minStockLevel != null && item.quantity <= item.minStockLevel!) ||
          item.quantity < 2;
    }).toList();
  }

  List<InventoryItem> _getOutOfStockItems() {
    return _inventoryItems
        .where((item) => item.status == 'out_of_stock')
        .toList();
  }

  Widget _buildStatCard(
      String title, String value, IconData icon, Color color) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, size: 32, color: color),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              title,
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChart() {
    final statusCounts = _getStatusCounts();
    final total = _inventoryItems.length;

    if (total == 0) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: Text('No data available')),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Inventory Status',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            ...statusCounts.entries.map((entry) {
              final percentage = (entry.value / total * 100).toStringAsFixed(1);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(_getStatusLabel(entry.key)),
                    ),
                    Expanded(
                      flex: 5,
                      child: LinearProgressIndicator(
                        value: entry.value / total,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .surfaceVariant,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          _getStatusColor(entry.key),
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        '$percentage%',
                        textAlign: TextAlign.right,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }

  Widget _buildAlertSection(
      String title, List<InventoryItem> items, Color color) {
    if (items.isEmpty) {
      return const SizedBox();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning, color: color),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...items
                .take(5)
                .map((item) => ListTile(
                      leading: const Icon(Icons.inventory_2, size: 20),
                      title: Text(item.productName),
                      subtitle: Text('Stock: ${item.quantity}'),
                      trailing: Text(item.code),
                    ))
                .toList(),
                    if (items.length > 5)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '+ ${items.length - 5} more items',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'in_stock':
        return Colors.green;
      case 'out_of_stock':
        return Colors.red;
      case 'low_stock':
        return Colors.orange;
      case 'discontinued':
        return Colors.grey;
      case 'pending':
        return Colors.blue;
      default:
        return Colors.blueGrey;
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'in_stock':
        return 'In Stock';
      case 'out_of_stock':
        return 'Out of Stock';
      case 'low_stock':
        return 'Low Stock';
      case 'discontinued':
        return 'Discontinued';
      case 'pending':
        return 'Pending';
      default:
        return status.replaceAll('_', ' ').toTitleCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final totalItems = _inventoryItems.length;
    final lowStockItems = _getLowStockItems();
    final outOfStockItems = _getOutOfStockItems();

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadAnalytics,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_graph,
                      color: Theme.of(context).colorScheme.primary,
                      size: 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Inventory pulse and risk signals, refreshed in real-time.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Statistics Row
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.2,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              children: [
                _buildStatCard(
                  'Total Items',
                  totalItems.toString(),
                  Icons.inventory_2,
                  Colors.blue,
                ),
                _buildStatCard(
                  'In Stock',
                  _getStatusCounts()['in_stock']?.toString() ?? '0',
                  Icons.check_circle,
                  Colors.green,
                ),
                _buildStatCard(
                  'Low Stock',
                  lowStockItems.length.toString(),
                  Icons.warning,
                  Colors.orange,
                ),
                _buildStatCard(
                  'Out of Stock',
                  outOfStockItems.length.toString(),
                  Icons.error,
                  Colors.red,
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Status Chart
            _buildStatusChart(),
            const SizedBox(height: 16),

            // Alerts
            _buildAlertSection('Low Stock Alert', lowStockItems, Colors.orange),
            const SizedBox(height: 16),

            _buildAlertSection(
                'Out of Stock Alert', outOfStockItems, Colors.red),
          ],
        ),
      ),
    );
  }
}

extension StringExtension on String {
  String toTitleCase() {
    return split(' ').map((word) {
      if (word.isEmpty) return word;
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');
  }
}
