import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:scanner_champ/models/inventory_item.dart';
import 'package:scanner_champ/theme/app_theme.dart';

class InventoryCard extends StatelessWidget {
  final InventoryItem item;
  final VoidCallback onTap;

  const InventoryCard({
    super.key,
    required this.item,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = Theme.of(context).extension<AppThemeExtras>();
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header row with name and status
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.productName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildStatusChip(item.status),
                ],
              ),
              const SizedBox(height: 8),

              // Code and category
              Row(
                children: [
                  _buildInfoChip(
                    'Code: ${item.code}',
                    Icons.qr_code,
                    scheme.primary,
                  ),
                  if (item.category != null) ...[
                    const SizedBox(width: 8),
                    _buildInfoChip(
                      item.category!,
                      Icons.category,
                      scheme.secondary,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Quantity and location
              Row(
                children: [
                  _buildDetailItem(
                    Icons.inventory_2,
                    '${item.quantity} in stock',
                  ),
                  if (item.location != null && item.location!.isNotEmpty) ...[
                    const SizedBox(width: 16),
                    _buildDetailItem(
                      Icons.location_on,
                      item.location!,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 8),

              // Price and supplier
              if (item.price != null || item.supplier != null)
                Row(
                  children: [
                    if (item.price != null)
                      _buildDetailItem(
                        Icons.attach_money,
                        '\$${item.price!.toStringAsFixed(2)}',
                      ),
                    if (item.supplier != null && item.supplier!.isNotEmpty) ...[
                      const SizedBox(width: 16),
                      _buildDetailItem(
                        Icons.business,
                        item.supplier!,
                      ),
                    ],
                  ],
                ),

              // Description (if available)
              if (item.description != null && item.description!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  item.description!,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],

              // Footer with scan time
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Last scan: ${_formatDate(item.lastScannedAt ?? item.scannedAt)}',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                  if (item.updatedAt != null)
                    Text(
                      'Updated: ${_formatDate(item.updatedAt!)}',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              if (item.scanCount > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Scan count: ${item.scanCount}',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ],
              if (item.lastAction != null || item.lastActorName != null) ...[
                const SizedBox(height: 6),
                Text(
                  _buildLastActionLine(item),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                if (item.lastActionAt != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Action time: ${_formatTimestamp(item.lastActionAt!)}',
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
              if (extras != null) ...[
                const SizedBox(height: 12),
                Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: extras.panelGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusChip(String status) {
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
        label = 'Out of Stock';
        break;
      case 'low_stock':
        backgroundColor = Colors.orange.shade100;
        textColor = Colors.orange.shade800;
        label = 'Low Stock';
        break;
      case 'discontinued':
        backgroundColor = Colors.grey.shade300;
        textColor = Colors.grey.shade700;
        label = 'Discontinued';
        break;
      case 'pending':
        backgroundColor = Colors.blue.shade100;
        textColor = Colors.blue.shade800;
        label = 'Pending';
        break;
      default:
        backgroundColor = Colors.grey.shade200;
        textColor = Colors.grey.shade700;
        label = _toTitleCase(status.replaceAll('_', ' '));
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildInfoChip(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailItem(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 16,
          color: Colors.grey[600],
        ),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            color: Colors.grey[700],
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);

    if (difference.inDays > 7) {
      return '${date.day}/${date.month}/${date.year}';
    } else if (difference.inDays > 0) {
      return '${difference.inDays}d ago';
    } else if (difference.inHours > 0) {
      return '${difference.inHours}h ago';
    } else if (difference.inMinutes > 0) {
      return '${difference.inMinutes}m ago';
    } else {
      return 'Just now';
    }
  }

  String _formatTimestamp(DateTime date) {
    return DateFormat('yMMMd HH:mm').format(date);
  }

  String _toTitleCase(String value) {
    return value
        .split(' ')
        .map((word) {
          if (word.isEmpty) return word;
          return word[0].toUpperCase() + word.substring(1).toLowerCase();
        })
        .join(' ');
  }

  String _buildLastActionLine(InventoryItem item) {
    final action = item.lastAction ?? 'update';
    final actor = item.lastActorName ?? 'Unknown';
    final device = item.lastDeviceId;
    final deviceText = device == null || device.isEmpty ? '' : ' • $device';
    return 'Last action: ${_toTitleCase(action.replaceAll('_', ' '))} by $actor$deviceText';
  }
}

// extension StringExtension on String {
  // String toTitleCase() {
    //return split(' ').map((word) {
      // if (word.isEmpty) return word;
      // return word[0].toUpperCase() + word.substring(1).toLowerCase();
    // }).join(' ');
  // }
// }
