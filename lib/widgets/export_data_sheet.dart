import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/transaction_item.dart';
import '../services/file_export_service.dart';
import '../services/firestore_service.dart';

enum ExportTimePeriod {
  allTime('All Time'),
  thisMonth('This Month'),
  lastMonth('Last Month'),
  last30Days('Last 30 Days'),
  last90Days('Last 90 Days'),
  thisYear('This Year'),
  custom('Custom Range');

  final String label;
  const ExportTimePeriod(this.label);
}

class ExportDataSheet extends StatefulWidget {
  final String userId;
  final FirestoreService firestoreService;

  const ExportDataSheet({
    super.key,
    required this.userId,
    required this.firestoreService,
  });

  static Future<void> show(
    BuildContext context, {
    required String userId,
    required FirestoreService firestoreService,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ExportDataSheet(
        userId: userId,
        firestoreService: firestoreService,
      ),
    );
  }

  @override
  State<ExportDataSheet> createState() => _ExportDataSheetState();
}

class _ExportDataSheetState extends State<ExportDataSheet> {
  ExportTimePeriod _selectedPeriod = ExportTimePeriod.thisMonth;
  DateTimeRange? _customRange;
  List<TransactionItem> _allTransactions = [];
  bool _isLoading = true;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    try {
      final list = await widget.firestoreService.getTransactions(widget.userId);
      if (mounted) {
        setState(() {
          _allTransactions = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  List<TransactionItem> _getFilteredTransactions() {
    final now = DateTime.now();

    switch (_selectedPeriod) {
      case ExportTimePeriod.allTime:
        return _allTransactions;

      case ExportTimePeriod.thisMonth:
        final start = DateTime(now.year, now.month, 1);
        final end = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999);
        return _allTransactions
            .where((t) => t.date.isAfter(start.subtract(const Duration(milliseconds: 1))) &&
                          t.date.isBefore(end.add(const Duration(milliseconds: 1))))
            .toList();

      case ExportTimePeriod.lastMonth:
        final start = DateTime(now.year, now.month - 1, 1);
        final end = DateTime(now.year, now.month, 0, 23, 59, 59, 999);
        return _allTransactions
            .where((t) => t.date.isAfter(start.subtract(const Duration(milliseconds: 1))) &&
                          t.date.isBefore(end.add(const Duration(milliseconds: 1))))
            .toList();

      case ExportTimePeriod.last30Days:
        final start = now.subtract(const Duration(days: 30));
        return _allTransactions
            .where((t) => t.date.isAfter(start) && t.date.isBefore(now.add(const Duration(days: 1))))
            .toList();

      case ExportTimePeriod.last90Days:
        final start = now.subtract(const Duration(days: 90));
        return _allTransactions
            .where((t) => t.date.isAfter(start) && t.date.isBefore(now.add(const Duration(days: 1))))
            .toList();

      case ExportTimePeriod.thisYear:
        final start = DateTime(now.year, 1, 1);
        final end = DateTime(now.year, 12, 31, 23, 59, 59, 999);
        return _allTransactions
            .where((t) => t.date.isAfter(start.subtract(const Duration(milliseconds: 1))) &&
                          t.date.isBefore(end.add(const Duration(milliseconds: 1))))
            .toList();

      case ExportTimePeriod.custom:
        if (_customRange == null) return _allTransactions;
        final start = DateTime(
          _customRange!.start.year,
          _customRange!.start.month,
          _customRange!.start.day,
        );
        final end = DateTime(
          _customRange!.end.year,
          _customRange!.end.month,
          _customRange!.end.day,
          23, 59, 59, 999,
        );
        return _allTransactions
            .where((t) => t.date.isAfter(start.subtract(const Duration(milliseconds: 1))) &&
                          t.date.isBefore(end.add(const Duration(milliseconds: 1))))
            .toList();
    }
  }

  String _getDateRangeSummary() {
    final now = DateTime.now();
    final fmt = DateFormat('MMM d, yyyy');

    switch (_selectedPeriod) {
      case ExportTimePeriod.allTime:
        return 'All available transactions';
      case ExportTimePeriod.thisMonth:
        final start = DateTime(now.year, now.month, 1);
        final end = DateTime(now.year, now.month + 1, 0);
        return '${fmt.format(start)} - ${fmt.format(end)}';
      case ExportTimePeriod.lastMonth:
        final start = DateTime(now.year, now.month - 1, 1);
        final end = DateTime(now.year, now.month, 0);
        return '${fmt.format(start)} - ${fmt.format(end)}';
      case ExportTimePeriod.last30Days:
        final start = now.subtract(const Duration(days: 30));
        return '${fmt.format(start)} - ${fmt.format(now)}';
      case ExportTimePeriod.last90Days:
        final start = now.subtract(const Duration(days: 90));
        return '${fmt.format(start)} - ${fmt.format(now)}';
      case ExportTimePeriod.thisYear:
        return 'Jan 1, ${now.year} - Dec 31, ${now.year}';
      case ExportTimePeriod.custom:
        if (_customRange != null) {
          return '${fmt.format(_customRange!.start)} - ${fmt.format(_customRange!.end)}';
        }
        return 'Tap to select start and end dates';
    }
  }

  String _escapeCsv(String val) {
    if (val.contains(',') || val.contains('"') || val.contains('\n') || val.contains('\r')) {
      return '"${val.replaceAll('"', '""')}"';
    }
    return val;
  }

  Future<void> _exportCsv() async {
    final filtered = _getFilteredTransactions();
    if (filtered.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No transactions found for the selected time duration.'),
          backgroundColor: Color(0xFFDC2626),
        ),
      );
      return;
    }

    setState(() => _isExporting = true);

    try {
      final buffer = StringBuffer();
      // RFC-4180 CSV Header
      buffer.writeln('Transaction ID,Date,Time,Type,Category,Amount,Note');

      for (final tx in filtered) {
        final dateStr = DateFormat('yyyy-MM-dd').format(tx.date);
        final timeStr = DateFormat('HH:mm:ss').format(tx.date);
        final typeStr = tx.type.name.toUpperCase();
        final catStr = tx.type == TransactionType.transfer ? 'Transfer' : tx.category;
        final amountStr = tx.integerAmount.toString();
        final noteStr = _escapeCsv(tx.note);

        buffer.writeln('${tx.id},$dateStr,$timeStr,$typeStr,${_escapeCsv(catStr)},$amountStr,$noteStr');
      }

      final dateSlug = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'moneytrack_transactions_${_selectedPeriod.name}_$dateSlug.csv';

      final res = await FileExportService.saveOrDownloadFile(
        fileName: fileName,
        content: buffer.toString(),
        mimeType: 'text/csv',
      );

      if (!mounted) return;
      Navigator.pop(context);

      if (res.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Exported ${filtered.length} transactions as CSV (${res.message ?? fileName})',
            ),
            backgroundColor: const Color(0xFF16A34A),
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.message ?? 'Failed to export CSV.'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error exporting CSV: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: _customRange ??
          DateTimeRange(
            start: DateTime(now.year, now.month, 1),
            end: now,
          ),
      builder: (ctx, child) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return Theme(
          data: isDark
              ? ThemeData.dark().copyWith(
                  colorScheme: const ColorScheme.dark(
                    primary: Color(0xFF34D399),
                    onPrimary: Color(0xFF0A3026),
                    surface: Color(0xFF1E293B),
                  ),
                )
              : ThemeData.light().copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: Color(0xFF0A3026),
                    onPrimary: Colors.white,
                    surface: Colors.white,
                  ),
                ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _customRange = picked;
        _selectedPeriod = ExportTimePeriod.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtitleColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accentColor = isDark ? const Color(0xFF34D399) : const Color(0xFF0A3026);
    final chipBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

    final filtered = _getFilteredTransactions();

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

            // Header Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.file_download_outlined,
                        color: accentColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Export Data',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Text(
                          'Select transaction time duration',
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

            // Time Period Grid/Wrap
            Text(
              'Time Duration',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: subtitleColor,
                letterSpacing: 0.2,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: ExportTimePeriod.values.map((period) {
                final isSelected = _selectedPeriod == period;
                return ChoiceChip(
                  label: Text(period.label),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (selected) {
                      if (period == ExportTimePeriod.custom) {
                        _pickCustomRange();
                      } else {
                        setState(() => _selectedPeriod = period);
                      }
                    }
                  },
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected
                        ? (isDark ? const Color(0xFF0A3026) : Colors.white)
                        : textColor,
                  ),
                  selectedColor: accentColor,
                  backgroundColor: chipBg,
                  side: BorderSide(
                    color: isSelected ? accentColor : borderColor,
                    width: 1,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Summary Info Card
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.date_range_rounded,
                    size: 20,
                    color: accentColor,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _getDateRangeSummary(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isLoading
                              ? 'Loading transactions...'
                              : '${filtered.length} transactions match this period',
                          style: TextStyle(
                            fontSize: 12,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_selectedPeriod == ExportTimePeriod.custom)
                    TextButton(
                      onPressed: _pickCustomRange,
                      child: const Text('Change', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Download CSV Action Button
            ElevatedButton.icon(
              onPressed: (_isExporting || _isLoading) ? null : _exportCsv,
              style: ElevatedButton.styleFrom(
                backgroundColor: accentColor,
                foregroundColor: isDark ? const Color(0xFF0A3026) : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
              icon: _isExporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.download_rounded, size: 20),
              label: Text(
                _isExporting
                    ? 'Exporting CSV...'
                    : 'Download CSV (${filtered.length} items)',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
