# 💰 MoneyTrack — Personal Finance & Budget Management System

[![Flutter](https://img.shields.io/badge/Flutter-3.44.8-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.12.2-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Firebase](https://img.shields.io/badge/Firebase-Core%20%7C%20Auth%20%7C%20Firestore-FFCA28?logo=firebase&logoColor=black)](https://firebase.google.com)
[![Platform](https://img.shields.io/badge/Platform-Android%20%7C%20iOS%20%7C%20Web-green)](#)
[![Tests](https://img.shields.io/badge/Tests-14%20Passing-brightgreen)](#testing--verification)

**MoneyTrack** is a cross-platform personal finance mobile application developed with **Flutter** and **Cloud Firestore**. It empowers users to track income, expenses, and account transfers, set monthly category budgets, receive on-device overspending alerts, trigger quick transaction entry via phone shake gestures, export reports to CSV, and perform full JSON data backups and restores.

---

## 📑 Table of Contents

- [System Architecture](#-system-architecture)
- [Core Features](#-core-features)
- [Data Flow & Lifecycle](#-data-flow--lifecycle)
- [Database Schema (Cloud Firestore)](#-database-schema-cloud-firestore)
- [Folder Structure](#-folder-structure)
- [Prerequisites & Technology Stack](#-prerequisites--technology-stack)
- [Getting Started & Installation](#-getting-started--installation)
- [Configuration & Environment Variables](#-configuration--environment-variables)
- [Testing & Verification](#-testing--verification)
- [License](#-license)

---

## 🏛 System Architecture

MoneyTrack is architected using a clean, layered **Controller-Service-Repository** pattern. Business logic is strictly separated from presentation widgets, enabling resilience through dual-mode operation (Firebase live connection with automatic in-memory fallback for offline or testing environments).

```mermaid
flowchart TD
    subgraph UI ["Presentation Layer (Flutter UI)"]
        Nav["MainNavigationScreen"]
        Home["HomeScreen (Dashboard & Cash Flow)"]
        TxScreen["TransactionsScreen (Search & Filter)"]
        Analytics["AnalyticsScreen (Visual Breakdown)"]
        Budgets["BudgetsScreen (Limits & Categories)"]
        Settings["SettingsScreen (Theme & Currency)"]
        Auth["AuthScreen (Email & Google Sign-In)"]
        Drawer["AppDrawer (Navigation & Actions)"]
        Sheets["Bottom Sheets (Add Tx, CSV Export, Backup/Restore, Contact US)"]
    end

    subgraph Controllers ["State & Controllers Layer"]
        AuthCtrl["AuthController (Session & Google Sign-In)"]
        ThemeCtrl["ThemeController (Light / Dark Mode)"]
        ShakeDet["ShakeDetector (Motion Trigger)"]
    end

    subgraph Services ["Application Services Layer"]
        FS["FirestoreService (Streams & CRUD)"]
        Notif["NotificationService (Local Push Alerts)"]
        Export["FileExportService (CSV Generation)"]
        Contact["ContactService (FormConnect API Client)"]
    end

    subgraph Data ["Data & Remote Infrastructure"]
        Firestore[("Cloud Firestore")]
        FirebaseAuth["Firebase Authentication"]
        GoogleAuth["Google Identity Services"]
        LocalNotif["Android / iOS Notification Engine"]
        FormAPI["FormConnect REST API"]
    end

    UI --> Controllers
    Controllers --> Services
    UI --> Services
    Services --> Data
```

### Architectural Highlights

1. **Reactive Stream Binding**: View components subscribe to reactive Firestore streams (`streamTransactions`, `streamBudgets`, `streamCategories`). Changes propagate in real time without manual polling.
2. **Offline-Resilient Service Fallback**: `FirestoreService` provides built-in in-memory fallback controllers when remote Firebase instances are unreachable (e.g. headless unit tests or network failure).
3. **Core Library Desugaring**: Android configuration includes `desugar_jdk_libs:2.1.4` to ensure backward-compatible Java 8+ APIs across older Android runtime environments.
4. **Non-Intrusive Notifications**: Notification service maintains an alert registry to prevent spamming notifications during continuous frame re-renders or tab switches.

---

## ⚡ Core Features

### 1. Multi-Type Transaction Management
- Records **Income**, **Expense**, and **Transfer** transactions.
- Fields: Amount (integer precision), category, note, transaction type, date & time timestamp.
- Real-time search by note, category name, or payment channel.

### 2. Category-Level Monthly Budgets
- Set monthly limits for any expense category.
- Visual progress meters indicate percentage spent vs limit (`ratio = spent / limit`).
- Status highlights: Safe (green), Warning (amber), and Exceeded (crimson).
- **Deletion Protection**: Requires explicit user confirmation via an AlertDialog before deleting budgets.

### 3. Real-Time Overspending Device Notifications
- Whenever an expense transaction is logged or updated, total category expenditures for the current month are evaluated against active budget limits.
- If expenditures exceed the limit (`spent > limit`), a device notification is delivered via `flutter_local_notifications`:
  - Channel: `budget_alerts_channel` (High Priority / Max Importance)
  - Content: `⚠️ Budget Exceeded: <Category> — You have spent ₹X on <Category>, exceeding your limit of ₹Y.`

### 4. Shake-to-Add Gesture
- Integrated accelerometer detection (`shake` package).
- Shaking the device instantly summons the quick transaction entry panel from anywhere within the app.

### 5. Custom Categories System
- Seeded with **15 predefined categories** (10 expense, 5 income).
- Users can create custom categories with custom icons, color palettes, and subcategory assignment (Expense / Income).
- Stored under both top-level collections and subcollections for query performance.

### 6. Authentication & User Profiles
- **Google Sign-In** (`google_sign_in` + `firebase_auth` OAuth credential exchange).
- Standard **Email / Password** authentication with validation.
- User profile registration automatically records `username`, `user_Id`, and `email_Id` to the `users` Firestore collection.
- Safe Sign Out workflow: Confirmation dialog returns user directly to the Login page.

### 7. Data Portability & Backup
- **Export Data (CSV)**: Export transactions filtered by duration presets (This Month, Last Month, All Time) or a Custom Date Range picker.
- **Backup & Restore (JSON)**: Full database export to JSON including all transactions, custom budgets, and custom categories. Restoring replaces or merges state seamlessly into the current user's profile.

### 8. Contact & Feedback Support
- In-app support panel pre-populates authenticated user credentials (read-only) and accepts feedback.
- Asynchronously dispatched to FormConnect REST API via `http` using an environment API key.

---

## 🔄 Data Flow & Lifecycle

```mermaid
sequenceDiagram
    autonumber
    actor User
    participant UI as AddTransactionSheet
    participant Main as MainNavigationScreen
    participant FS as FirestoreService
    participant Notif as NotificationService
    participant Cloud as Cloud Firestore

    User->>UI: Enters Amount, Category, Note
    User->>UI: Taps "Save Transaction"
    UI->>Main: onAdd(TransactionItem)
    Main->>FS: saveTransaction(userId, item)
    FS->>Cloud: setDoc(users/{uid}/transactions/{id})
    Main->>Notif: checkBudgetExceeded(transactions, budgets)
    alt Spent > Monthly Limit
        Notif-->>User: Dispatches Push Notification ("⚠️ Budget Exceeded")
    end
    Cloud-->>FS: snapshots() emits updated transactions
    FS-->>Main: Stream emits updated List<TransactionItem>
    Main-->>User: Dashboard and Cash Flow update reactively
```

---

## 🗄 Database Schema (Cloud Firestore)

MoneyTrack organizes data hierarchically per authenticated user while indexing shared collections for category definitions.

```
firestore/
├── users/
│   └── {userId}/
│       ├── username: string
│       ├── user_Id: string
│       ├── email_Id: string
│       └── transactions/
│           └── {transactionId}/
│               ├── id: string
│               ├── title: string
│               ├── amount: number (integer)
│               ├── note: string
│               ├── type: string ("expense" | "income" | "transfer")
│               ├── category: string
│               ├── date: Timestamp
│               └── user_Id: string
│
├── transactions/
│   └── {transactionId}/ (Mirror collection for reporting & queries)
│
├── categories/
│   ├── expense/
│   │   ├── type: "expense"
│   │   ├── title: "Expense Categories"
│   │   └── items/
│   │       └── {categoryId}/ (Predefined category definitions)
│   ├── income/
│   │   ├── type: "income"
│   │   ├── title: "Income Categories"
│   │   └── items/
│   │       └── {categoryId}/
│   └── {categoryId}/ (Top-level index for predefined & user-created categories)
│       ├── category/expense_name: string
│       ├── icon: string
│       ├── colour: string
│       ├── subcategory: "expense" | "income"
│       └── user_Id: string ("all" or {userId})
│
└── budgets/
    └── {budgetId}/
        ├── category/expense_name: string
        ├── monthly_limit: number (integer)
        └── user_Id: string
```

---

## 📁 Folder Structure

```
expence-tracker/
├── android/                        # Android host configurations
│   ├── app/
│   │   ├── build.gradle.kts        # Desugaring, compileSdk, and dependencies
│   │   ├── google-services.json    # Firebase configuration & client IDs
│   │   └── src/main/AndroidManifest.xml # Permissions (VIBRATE, NOTIFICATIONS)
├── assets/                         # App icon and graphical assets
├── lib/
│   ├── controllers/
│   │   └── auth_controller.dart    # Authentication & session management
│   ├── models/
│   │   ├── budget_item.dart        # Budget entity (category, monthly_limit)
│   │   ├── category_item.dart      # Category model & predefined catalog
│   │   ├── transaction_item.dart   # Transaction entity & serializers
│   │   └── user_profile.dart       # User metadata model
│   ├── screens/
│   │   ├── analytics_screen.dart   # Analytics charts & spending breakdown
│   │   ├── auth_screen.dart        # Login, registration, & Google sign-in
│   │   ├── budgets_screen.dart     # Budgets & custom categories manager
│   │   ├── home_screen.dart        # Dashboard, balance, and cash flow
│   │   ├── main_navigation_screen.dart # Root container, tabs, & shake listener
│   │   ├── settings_screen.dart    # Theme, currency, & data management
│   │   └── transactions_screen.dart# Transaction ledger with search/filter
│   ├── services/
│   │   ├── contact_service.dart    # FormConnect REST API integration
│   │   ├── file_export_service.dart# CSV data export & share provider
│   │   ├── firestore_service.dart  # Firestore streams, CRUD, & JSON backup
│   │   └── notification_service.dart# Local push notifications & budget guard
│   ├── theme/
│   │   └── app_theme.dart          # Light and dark themes & color tokens
│   ├── widgets/
│   │   ├── add_transaction_sheet.dart # Transaction entry bottom sheet
│   │   ├── app_drawer.dart         # Sidebar navigation drawer
│   │   ├── backup_restore_sheet.dart  # JSON backup & restore modal
│   │   ├── contact_us_sheet.dart   # Customer feedback submission form
│   │   ├── export_data_sheet.dart  # CSV export date-range modal
│   │   ├── floating_bottom_bar.dart# Floating custom bottom navigation
│   │   └── total_balance_card.dart # Header balance overview card
│   ├── firebase_options.dart       # FlutterFire CLI generated options
│   └── main.dart                   # Application bootstrap & initialization
├── test/
│   ├── firebase_test.dart          # Unit tests for models, services, & APIs
│   └── widget_test.dart            # Widget integration & navigation tests
├── pubspec.yaml                    # Package dependencies & asset declarations
└── .env                            # Environment variables (API keys & endpoints)
```

---

## 🛠 Prerequisites & Technology Stack

- **Flutter SDK**: `>= 3.44.0` (Dart SDK `^3.12.0`)
- **Java Development Kit**: JDK 17
- **Android SDK**: `compileSdk = 36`, `minSdk = 23`
- **Key Flutter Dependencies**:
  - `firebase_core`, `firebase_auth`, `cloud_firestore`: Firebase integration
  - `google_sign_in`: Native Google OAuth
  - `flutter_local_notifications`: On-device budget exceeded alerts
  - `shake`: Accelerometer-based shake gesture detection
  - `file_picker`, `path_provider`, `share_plus`: File export and restore handling
  - `http`, `flutter_dotenv`: REST API communication & environment configuration

---

## 🚀 Getting Started & Installation

### 1. Clone the Repository
```bash
git clone https://github.com/your-username/moneytrack.git
cd moneytrack
```

### 2. Install Dependencies
```bash
flutter pub get
```

### 3. Configure Firebase
Ensure `google-services.json` is placed in `android/app/` with your Firebase project credentials. Ensure Google Sign-In and Cloud Firestore are enabled in the Firebase Console:
- Add SHA-1 and SHA-256 fingerprints to your Firebase Android App settings.
- Enable Google as a Sign-In Provider under Firebase Authentication.

### 4. Create Environment Configuration
Create a `.env` file in the project root:
```env
FORMCONNECT_API_KEY=your_formconnect_api_key
FORMCONNECT_API_URL=https://formconnect.onrender.com/api/submit
```

### 5. Run the Application
```bash
# Debug run on connected Android/iOS device
flutter run

# Or build the debug APK
flutter build apk --debug
```

---

## 🧪 Testing & Verification

MoneyTrack includes unit and widget test suites covering end-to-end flows, UI states, model serialization, and service fallbacks.

```bash
# Analyze code quality (0 lint warnings)
flutter analyze

# Execute all test suites
flutter test
```

### Verified Scenarios:
- ✅ **Navigation & Theming**: All bottom tabs, sidebar drawer, dark/light theme toggle.
- ✅ **Transaction Processing**: Add expense, income, and transfer with integer precision and timestamps.
- ✅ **Budget Alerts**: Evaluates category spending and triggers notification service on overspending.
- ✅ **Delete Dialogs**: Confirmation alerts before deleting transactions or category budget limits.
- ✅ **Export & Restore**: CSV formatting across date ranges and JSON serialization for full profile restore.
- ✅ **Feedback Submission**: Mocked API payload verification for FormConnect integration.

---

## 📄 License

This project is licensed under the MIT License — see the [LICENSE](LICENSE) file for details.
