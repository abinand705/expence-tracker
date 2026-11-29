import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/file_export_service.dart';
import '../services/firestore_service.dart';

class BackupRestoreSheet extends StatefulWidget {
  final String userId;
  final FirestoreService firestoreService;
  final VoidCallback? onDataRestored;

  const BackupRestoreSheet({
    super.key,
    required this.userId,
    required this.firestoreService,
    this.onDataRestored,
  });

  static Future<void> show(
    BuildContext context, {
    required String userId,
    required FirestoreService firestoreService,
    VoidCallback? onDataRestored,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BackupRestoreSheet(
        userId: userId,
        firestoreService: firestoreService,
        onDataRestored: onDataRestored,
      ),
    );
  }

  @override
  State<BackupRestoreSheet> createState() => _BackupRestoreSheetState();
}

class _BackupRestoreSheetState extends State<BackupRestoreSheet> {
  bool _isBackingUp = false;
  bool _isRestoring = false;

  Future<void> _handleBackup() async {
    setState(() => _isBackingUp = true);

    try {
      final transactions =
          await widget.firestoreService.getTransactions(widget.userId);
      final budgets = await widget.firestoreService.getBudgets(widget.userId);
      final categories =
          await widget.firestoreService.getCategories(widget.userId);

      final dateStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
      final backupData = {
        'appName': 'MoneyTrack',
        'version': 1,
        'backupDate': dateStr,
        'userId': widget.userId,
        'transactions':
            transactions.map((t) => t.toMap(userId: widget.userId)).toList(),
        'budgets': budgets.map((b) => b.toMap()).toList(),
        'categories': categories.map((c) => c.toMap()).toList(),
      };

      const encoder = JsonEncoder.withIndent('  ');
      final jsonString = encoder.convert(backupData);

      final fileDateSlug =
          DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'moneytrack_backup_$fileDateSlug.json';

      final res = await FileExportService.saveOrDownloadFile(
        fileName: fileName,
        content: jsonString,
        mimeType: 'application/json',
      );

      if (!mounted) return;

      if (res.success) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Backup saved: ${transactions.length} transactions, ${budgets.length} budgets, ${categories.length} categories.',
            ),
            backgroundColor: const Color(0xFF16A34A),
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message ?? 'Backup failed to save.'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Backup error: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBackingUp = false);
      }
    }
  }

  Future<void> _handleRestore() async {
    setState(() => _isRestoring = true);

    try {
      final jsonMap = await FileExportService.pickJsonFile();
      if (!mounted || jsonMap == null) {
        setState(() => _isRestoring = false);
        return;
      }

      // Check contents
      final rawData = (jsonMap['data'] is Map<String, dynamic>)
          ? jsonMap['data'] as Map<String, dynamic>
          : jsonMap;

      final rawTx = rawData['transactions'] as List? ?? [];
      final rawBudgets = rawData['budgets'] as List? ?? [];
      final rawCategories = rawData['categories'] as List? ?? [];

      if (rawTx.isEmpty && rawBudgets.isEmpty && rawCategories.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selected JSON backup does not contain any valid data to restore.'),
            backgroundColor: Color(0xFFDC2626),
          ),
        );
        setState(() => _isRestoring = false);
        return;
      }

      // Show Confirmation Dialog
      final shouldProceed = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) {
          final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          return AlertDialog(
            backgroundColor: Theme.of(dialogCtx).cardColor,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                const Icon(Icons.settings_backup_restore_rounded, color: Color(0xFF16A34A)),
                const SizedBox(width: 10),
                Text(
                  'Restore Backup?',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Found the following items in the backup file:',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                  ),
                ),
                const SizedBox(height: 12),
                _buildRestoreStatRow('Transactions', rawTx.length, isDark),
                _buildRestoreStatRow('Budgets', rawBudgets.length, isDark),
                _buildRestoreStatRow('Categories', rawCategories.length, isDark),
                const SizedBox(height: 14),
                Text(
                  'This will import and update all data in your account. Do you want to proceed?',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dialogCtx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Restore Now', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      );

      if (shouldProceed != true) {
        setState(() => _isRestoring = false);
        return;
      }

      // Perform the restore
      final result = await widget.firestoreService.restoreBackupData(
        userId: widget.userId,
        backupData: jsonMap,
      );

      widget.onDataRestored?.call();

      if (!mounted) return;
      Navigator.pop(context);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restore complete! Restored ${result['transactions']} transactions, ${result['budgets']} budgets, and ${result['categories']} categories.',
          ),
          backgroundColor: const Color(0xFF16A34A),
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to restore backup: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isRestoring = false);
      }
    }
  }

  static Widget _buildRestoreStatRow(String label, int count, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            '• $label',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : const Color(0xFF1E293B),
            ),
          ),
          Text(
            count.toString(),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF16A34A),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtitleColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final sectionBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle bar
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (isDark ? const Color(0xFF34D399) : const Color(0xFF0A3026))
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.backup_outlined,
                        color: isDark ? const Color(0xFF34D399) : const Color(0xFF0A3026),
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Backup & Restore',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Text(
                          'Manage your personal finance data',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(Icons.close, color: subtitleColor),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Option 1: Backup Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: sectionBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.cloud_download_outlined,
                          color: Color(0xFF0284C7),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Backup',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Download a JSON file containing all transaction details, custom budgets, and categories (income & expense).',
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: (_isBackingUp || _isRestoring) ? null : _handleBackup,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    icon: _isBackingUp
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.file_download_rounded, size: 18),
                    label: Text(
                      _isBackingUp ? 'Creating Backup...' : 'Download Backup (JSON)',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Option 2: Restore Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: sectionBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.settings_backup_restore_rounded,
                          color: Color(0xFF16A34A),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Restore',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Choose a MoneyTrack JSON file to restore all your transactions, custom budgets, and categories into your account.',
                              style: TextStyle(
                                fontSize: 12,
                                color: subtitleColor,
                                height: 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton.icon(
                    onPressed: (_isBackingUp || _isRestoring) ? null : _handleRestore,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    icon: _isRestoring
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.file_upload_rounded, size: 18),
                    label: Text(
                      _isRestoring ? 'Reading Backup...' : 'Choose File to Restore',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
