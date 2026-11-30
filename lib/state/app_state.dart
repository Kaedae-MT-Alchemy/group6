import 'package:flutter/foundation.dart';

import '../data/brand_data.dart';
import '../data/models.dart';

/// Local demo presentation state (sample data only).
///
/// Backend operations — auth, payments, order creation, progress,
/// certificates, enquiries, roster mutations — go through Riverpod
/// repositories, never this class.
///
/// What remains here powers clearly-labelled offline/demo screens when
/// Supabase is not configured. Real session state lives in
/// `userProfileProvider` / `authControllerProvider`.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  // --- Session (display-only mirror; not used for authorization) ----------
  /// Display name mirror for shells that predate full Riverpod migration.
  /// Prefer `userProfileProvider` for anything security-related.
  String? userName;
  String userRole = 'Guest';
  bool get isSignedIn => userName != null;

  /// Demo-only role paint for offline shells. Never authorizes a route —
  /// route guards read `authGateProvider` from the server-backed profile.
  void setDemoIdentity({required String name, String role = 'Guest'}) {
    userName = name;
    userRole = role;
    notifyListeners();
  }

  void clearDemoIdentity() {
    userName = null;
    userRole = 'Guest';
    notifyListeners();
  }

  // --- Cart (legacy mirror; cartProvider is source of truth) --------------
  final List<CartLine> cart = [];

  int get cartCount => cart.fold(0, (sum, l) => sum + l.qty);
  double get subtotal =>
      cart.fold(0, (sum, l) => sum + l.product.price * l.qty);
  double get shipping =>
      cart.any((l) => !l.product.isDigital) ? 15.0 : 0.0;
  double get total => subtotal + shipping;

  void addToCart(Product p, {int qty = 1}) {
    final idx = cart.indexWhere((l) => l.product.id == p.id);
    final stock = effectiveStock(p);
    if (idx >= 0) {
      cart[idx].qty = (cart[idx].qty + qty).clamp(1, stock);
    } else {
      cart.add(CartLine(p, qty.clamp(1, stock)));
    }
    notifyListeners();
  }

  void setQty(Product p, int qty) {
    final idx = cart.indexWhere((l) => l.product.id == p.id);
    if (idx < 0) return;
    if (qty <= 0) {
      cart.removeAt(idx);
    } else {
      cart[idx].qty = qty.clamp(1, effectiveStock(p));
    }
    notifyListeners();
  }

  void clearCart() {
    cart.clear();
    notifyListeners();
  }

  // --- Learning (demo enrolments for offline dashboards) ------------------
  final Set<String> enrolled = {'eq-101'};
  String activeCourseId = 'eq-101';
  double activeProgress = 0.65;
  final Set<String> completedLessons = {'eq-101-l1', 'eq-101-l2'};
  bool certificateIssued = false;

  bool isEnrolled(String id) => enrolled.contains(id);

  void enrol(String id) {
    enrolled.add(id);
    activeCourseId = id;
    activeProgress = 0.0;
    notifyListeners();
  }

  void openCourse(String id) {
    activeCourseId = id;
    notifyListeners();
  }

  void markLessonComplete(double nextProgress) {
    activeProgress = nextProgress.clamp(0, 1);
    if (activeProgress >= 0.99) certificateIssued = true;
    notifyListeners();
  }

  // --- Demo orders (sample rows; real orders use OrderRepository) ---------
  final List<Map<String, dynamic>> orders = [
    {
      'id': '#MA1001',
      'date': '10 Sep 2026',
      'amount': 'RM120.00',
      'status': 'Paid',
      'customer': 'Aisyah Rahman',
      'type': 'digital',
      'items': 'EQ Journal Template Pack ×1, Mindfulness Card Deck ×1',
      'demo': true,
      'lines': [
        {'name': 'EQ Journal Template Pack', 'qty': 1, 'digital': true, 'price': 35.0},
        {'name': 'Mindfulness Card Deck (PDF)', 'qty': 1, 'digital': true, 'price': 30.0},
      ],
    },
  ];

  final List<Map<String, String>> digitalLibrary = [
    {
      'name': 'Emotional Clarity Workbook',
      'purchased': '10 Sep 2026',
      'file': 'PDF · 62 pages · 8.4 MB',
      'demo': 'true',
    },
  ];

  /// Demo checkout is disabled — real checkout goes through cartProvider
  /// and OrderRepository (server-created pending order).
  double checkout({String date = '12 Oct 2026'}) => 0;

  bool advanceOrderStatus(Map<String, dynamic> order) => false;

  // --- Demo roster ---------------------------------------------------------
  final List<Employee> roster = List.of(Content.employees);

  void addEmployee(String name, String dept, String email,
      {String role = 'Learner'}) {}
  void removeEmployee(String email) {}

  // --- Demo assignments ----------------------------------------------------
  final List<Map<String, String>> assignments = [
    {
      'course': 'Workplace Well-being Practitioner',
      'employees': 'Tan Wei Ming, Priya Nair',
      'count': '2',
      'deadline': '30 Oct 2026',
      'assigned': '12 Oct 2026',
    },
    {
      'course': 'Communicate with Impact',
      'employees': 'Jason Lee',
      'count': '1',
      'deadline': '05 Nov 2026',
      'assigned': '12 Oct 2026',
    },
  ];

  void assignCourse({
    required String course,
    required List<String> employees,
    required String deadline,
  }) {}

  // --- Enquiries / newsletter are server-side only -------------------------
  final List<Map<String, String>> enquiries = [];
  void submitEnquiry({
    required String name,
    required String email,
    required String type,
    required String message,
  }) {}

  final List<String> newsletter = [];
  bool subscribeNewsletter(String email) => false;

  // --- Admin (server feature flags via AdminRepository) --------------------
  final Map<String, String> courseStatus = {};
  final Map<String, int> stockOverrides = {};
  final Map<String, bool> adminSwitches = {
    'Email notifications': true,
    'New enrolment alerts': true,
  };

  String coursePublishStatus(String id) => courseStatus[id] ?? 'Published';
  void toggleCourseStatus(String id) {}
  int effectiveStock(Product p) => stockOverrides[p.id] ?? p.stock;
  void adjustStock(Product p, int delta) {}
  void setAdminSwitch(String key, bool value) {}
}
