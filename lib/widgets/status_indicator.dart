import 'package:flutter/material.dart';
import 'package:scanner_champ/services/supabase_service.dart';
import 'package:scanner_champ/services/openai_service.dart';

class StatusIndicator extends StatefulWidget {
  const StatusIndicator({super.key});

  @override
  State<StatusIndicator> createState() => _StatusIndicatorState();
}

class _StatusIndicatorState extends State<StatusIndicator> {
  final SupabaseService _supabaseService = SupabaseService();
  final OpenAIService _openAIService = OpenAIService();

  bool _aiAvailable = true;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    setState(() {
      _aiAvailable = _openAIService.isInitialized;
    });
  }

  Color _getStatusColor(bool isOnline) {
    if (!isOnline) return Colors.red;
    if (!_aiAvailable) return Colors.orange;
    return Colors.green;
  }

  String _getStatusTooltip(bool isOnline) {
    if (!isOnline) return 'Offline - No database connection';
    if (!_aiAvailable) return 'Online - AI services unavailable';
    return 'Online - All systems operational';
  }

  IconData _getStatusIcon(bool isOnline) {
    if (!isOnline) return Icons.cloud_off;
    if (!_aiAvailable) return Icons.psychology_alt;
    return Icons.cloud_done;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StreamBuilder<bool>(
      stream: _supabaseService.connectionStream,
      initialData: _supabaseService.isConnected,
      builder: (context, snapshot) {
        final isOnline = snapshot.data ?? false;
        return Tooltip(
          message: _getStatusTooltip(isOnline),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: scheme.surface.withOpacity(0.8),
              borderRadius: BorderRadius.circular(16),
              border:
                  Border.all(color: _getStatusColor(isOnline).withOpacity(0.4)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _getStatusIcon(isOnline),
                  size: 16,
                  color: _getStatusColor(isOnline),
                ),
                const SizedBox(width: 6),
                Text(
                  isOnline ? 'Online' : 'Offline',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
