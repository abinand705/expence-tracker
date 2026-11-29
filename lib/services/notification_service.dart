import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../models/budget_item.dart';
import '../models/transaction_item.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _isInitialized = false;
  final Set<String> _alertedCategories = {};

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const DarwinInitializationSettings initializationSettingsDarwin =
          DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings initializationSettings =
          InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsDarwin,
        macOS: initializationSettingsDarwin,
      );

      await _notificationsPlugin.initialize(
        initializationSettings,
      );

      // Request notification permissions for Android 13+ (API 33+)
      final androidImplementation =
          _notificationsPlugin.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidImplementation != null) {
        await androidImplementation.requestNotificationsPermission();
      }

      _isInitialized = true;
    } catch (e) {
      debugPrint('NotificationService initialization notice: $e');
    }
  }

  /// Sends a local notification to device indicating that spending has exceeded budget
  Future<void> showBudgetExceededNotification({
    required String category,
    required double spent,
    required double budgetLimit,
  }) async {
    try {
      const AndroidNotificationDetails androidDetails =
          AndroidNotificationDetails(
        'budget_alerts_channel',
        'Budget Alerts',
        channelDescription:
            'Notifications when category spending exceeds budget',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
      );

      const DarwinNotificationDetails darwinDetails =
          DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

      const NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      final id = category.hashCode.abs() % 100000;
      final spentFormatted = spent.toStringAsFixed(
        spent.truncateToDouble() == spent ? 0 : 2,
      );
      final limitFormatted = budgetLimit.toStringAsFixed(
        budgetLimit.truncateToDouble() == budgetLimit ? 0 : 2,
      );

      await _notificationsPlugin.show(
        id,
        '⚠️ Budget Exceeded: $category',
        'You have spent ₹$spentFormatted on $category, exceeding your budget limit of ₹$limitFormatted.',
        platformDetails,
      );
    } catch (e) {
      debugPrint('Error showing budget exceeded notification: $e');
    }
  }

  /// Evaluates transactions against budgets. If spent > monthlyLimit and not yet alerted,
  /// triggers a device notification. If spent <= limit, resets the alert state.
  Future<void> checkBudgetExceeded({
    required List<TransactionItem> transactions,
    required List<BudgetItem> budgets,
  }) async {
    for (final budget in budgets) {
      final categoryKey = budget.categoryName.trim().toLowerCase();
      if (categoryKey.isEmpty || budget.monthlyLimit <= 0) continue;

      final spent = transactions
          .where((t) =>
              t.type == TransactionType.expense &&
              t.category.trim().toLowerCase() == categoryKey)
          .fold<double>(0.0, (sum, t) => sum + t.amount);

      if (spent > budget.monthlyLimit) {
        if (!_alertedCategories.contains(categoryKey)) {
          _alertedCategories.add(categoryKey);
          await showBudgetExceededNotification(
            category: budget.categoryName,
            spent: spent,
            budgetLimit: budget.monthlyLimit.toDouble(),
          );
        }
      } else {
        _alertedCategories.remove(categoryKey);
      }
    }
  }

  /// Clears alerted state for testing or user resets
  void resetAlertState() {
    _alertedCategories.clear();
  }
}
