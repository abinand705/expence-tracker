import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shake/shake.dart';
import '../controllers/auth_controller.dart';
import '../models/budget_item.dart';
import '../models/transaction_item.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../theme/app_theme.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/app_drawer.dart';
import '../widgets/floating_bottom_bar.dart';
import 'analytics_screen.dart';
import 'auth_screen.dart';
import 'budgets_screen.dart';
import 'home_screen.dart';
import 'settings_screen.dart';
import 'transactions_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final ThemeController? themeController;
  final AuthController? authController;
  final FirestoreService? firestoreService;

  const MainNavigationScreen({
    super.key,
    this.themeController,
    this.authController,
    this.firestoreService,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen>
    with WidgetsBindingObserver {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;
  final List<TransactionItem> _transactions = [];
  final List<BudgetItem> _budgets = [];

  late final FirestoreService _firestoreService;
  StreamSubscription<List<TransactionItem>>? _transactionsSub;
  StreamSubscription<List<BudgetItem>>? _budgetsSub;
  final NotificationService _notificationService = NotificationService();
  String? _lastUserId;
  ShakeDetector? _shakeDetector;
  bool _isAddSheetOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _subscribeToUserData();
    _initShakeDetector();
    widget.authController?.addListener(_onAuthChanged);
  }

  void _initShakeDetector() {
    try {
      _shakeDetector = ShakeDetector.autoStart(
        onPhoneShake: (_) {
          if (!mounted || _isAddSheetOpen) return;
          _openAddTransactionSheet(TransactionType.expense);
        },
        shakeThresholdGravity: 2.7,
      );
    } catch (e) {
      debugPrint('Shake detector notice: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      try {
        _shakeDetector?.startListening();
      } catch (_) {}
    }
  }

  void _onAuthChanged() {
    final currentUserId = widget.authController?.userId ?? 'guest_user';
    if (currentUserId != _lastUserId) {
      _subscribeToUserData();
    }
  }

  void _subscribeToUserData() {
    _transactionsSub?.cancel();
    _budgetsSub?.cancel();
    final userId = widget.authController?.userId ?? 'guest_user';
    _lastUserId = userId;

    _transactionsSub =
        _firestoreService.streamTransactions(userId).listen((items) {
      if (!mounted) return;
      setState(() {
        _transactions.clear();
        _transactions.addAll(items);
      });
      _notificationService.checkBudgetExceeded(
        transactions: _transactions,
        budgets: _budgets,
      );
    });

    _budgetsSub = _firestoreService.streamBudgets(userId).listen((budgets) {
      if (!mounted) return;
      setState(() {
        _budgets.clear();
        _budgets.addAll(budgets);
      });
      _notificationService.checkBudgetExceeded(
        transactions: _transactions,
        budgets: _budgets,
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    try {
      _shakeDetector?.stopListening();
    } catch (_) {}
    widget.authController?.removeListener(_onAuthChanged);
    _transactionsSub?.cancel();
    _budgetsSub?.cancel();
    super.dispose();
  }

  void _openAddTransactionSheet(TransactionType type) {
    if (_isAddSheetOpen) return;
    _isAddSheetOpen = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => AddTransactionSheet(
        initialType: type,
        firestoreService: _firestoreService,
        authController: widget.authController,
        onAdd: (transaction) async {
          setState(() {
            _transactions.removeWhere((t) => t.id == transaction.id);
            _transactions.insert(0, transaction);
          });
          _notificationService.checkBudgetExceeded(
            transactions: _transactions,
            budgets: _budgets,
          );
          final userId = widget.authController?.userId ?? 'guest_user';
          try {
            await _firestoreService.saveTransaction(userId, transaction);
          } catch (e) {
            debugPrint('Error saving transaction: $e');
          }
        },
      ),
    ).whenComplete(() {
      _isAddSheetOpen = false;
    });
  }

  void _deleteTransaction(String id) {
    setState(() {
      _transactions.removeWhere((t) => t.id == id);
    });
    final userId = widget.authController?.userId ?? 'guest_user';
    _firestoreService.deleteTransaction(userId, id);
  }

  void _openAuth() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AuthScreen(
          authController: widget.authController ?? AuthController(),
        ),
      ),
    );
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsScreen(
          themeController: widget.themeController,
          authController: widget.authController,
          onOpenAuth: _openAuth,
          onClearAllData: () {
            setState(() {
              _transactions.clear();
            });
            final userId = widget.authController?.userId ?? 'guest_user';
            _firestoreService.clearAllTransactions(userId);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final List<Widget> pages = [
      HomeScreen(
        transactions: _transactions,
        onAddTransaction: _openAddTransactionSheet,
        onSeeAll: () => setState(() => _currentIndex = 1),
        onDeleteTransaction: _deleteTransaction,
        onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      TransactionsScreen(
        transactions: _transactions,
        onAddTransaction: () =>
            _openAddTransactionSheet(TransactionType.expense),
        onDeleteTransaction: _deleteTransaction,
        onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      AnalyticsScreen(
        transactions: _transactions,
        onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
      ),
      BudgetsScreen(
        transactions: _transactions,
        onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
        firestoreService: _firestoreService,
        authController: widget.authController,
      ),
    ];

    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      drawer: AppDrawer(
        selectedIndex: _currentIndex,
        authController: widget.authController,
        firestoreService: _firestoreService,
        onSelectTab: (index) {
          setState(() => _currentIndex = index);
        },
        onOpenSettings: _openSettings,
        onOpenAuth: _openAuth,
      ),
      body: SafeArea(
        child: Stack(
          children: [
            // Active Tab Content
            Positioned.fill(
              child: IndexedStack(
                index: _currentIndex,
                children: pages,
              ),
            ),

            // Persistent Floating Action Button (+) (Only on Home [0] and Transactions [1])
            if (_currentIndex == 0 || _currentIndex == 1)
              Positioned(
                right: 20,
                bottom: 96,
                child: FloatingActionButton(
                onPressed: () =>
                    _openAddTransactionSheet(TransactionType.expense),
                backgroundColor: isDark ? const Color(0xFF165945) : const Color(0xFF0A3026),
                elevation: 4,
                shape: const CircleBorder(),
                child: const Icon(
                  Icons.add,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),

            // Persistent Floating Bottom Navigation Bar (4 items, Settings removed)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: FloatingBottomBar(
                selectedIndex: _currentIndex,
                onItemSelected: (index) {
                  setState(() => _currentIndex = index);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
