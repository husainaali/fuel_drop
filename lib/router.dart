import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';

import 'data/models.dart';
import 'data/session.dart';
import 'screens/customer.dart';
import 'screens/customer_track.dart';
import 'screens/driver.dart';
import 'screens/office.dart';
import 'screens/office_admin.dart';
import 'screens/onboarding.dart';
import 'screens/settings.dart';
import 'widgets/common.dart';
import 'widgets/transitions.dart';

/// Navigation lives in Riverpod. A location is a path string ('/c/track/42');
/// the page stack is that location plus its parents, so system back and the
/// iOS swipe gesture land where the on-screen Back buttons do.
final navProvider = NotifierProvider<Nav, List<String>>(Nav.new);

String homeOf(Role r) => switch (r) { Role.customer => '/c', Role.driver => '/d', Role.office => '/o' };

class Nav extends Notifier<List<String>> {
  @override
  List<String> build() {
    // Sign-in / sign-out resets navigation to the right home screen.
    ref.watch(sessionProvider.select((s) => (s.ready, s.user?.uid, s.user?.role)));
    return _stack(_guard('/'));
  }

  void go(String location) => state = _stack(_guard(location));

  void pop() {
    if (state.length > 1) state = state.sublist(0, state.length - 1);
  }

  /// Called by the Navigator after it pops a page (back button / gesture).
  void _removed(String? location) {
    if (state.isNotEmpty && state.last == location) pop();
  }

  /// Keeps users inside the screens their role may see.
  String _guard(String loc) {
    final s = ref.read(sessionProvider);
    if (!s.ready) return '/splash';
    final path = Uri.parse(loc).path;
    final u = s.user;
    final public = path == '/' || path == '/login' || path == '/register';
    if (u == null) return public ? loc : '/';
    final home = homeOf(u.role);
    if (public || path == '/splash' || !path.startsWith(home)) return home;
    return loc;
  }

  static List<String> _stack(String loc) {
    final parent = _parentOf(Uri.parse(loc).pathSegments);
    return parent == null ? [loc] : [..._stack(parent), loc];
  }

  static String? _parentOf(List<String> seg) => switch (seg) {
        ['login'] || ['register'] => '/',
        [final r, 'settings', _] => '/$r/settings',
        ['c', 'receipt', final id] => '/c/track/$id',
        ['d', 'dispense', final id] => '/d/job/$id',
        ['d', 'handover', final id] => '/d/dispense/$id',
        ['c', _, ...] => '/c',
        ['d', _, ...] => '/d',
        ['o', _, ...] => '/o',
        _ => null,
      };
}

Widget _screen(String loc) {
  final uri = Uri.parse(loc);
  final q = uri.queryParameters;
  return switch (uri.pathSegments) {
    ['splash'] => const Scaffold(body: Center(child: FdLogo(width: 90))),
    [] => const WelcomeScreen(),
    ['login'] => const LoginScreen(),
    ['register'] => const RegisterScreen(),
    // Profile and settings (every role)
    [_, 'settings'] => const SettingsScreen(),
    [_, 'settings', final page] => SettingsPage(page: page),
    // Customer
    ['c'] => const CustomerHome(),
    ['c', 'assets'] => const AssetsScreen(),
    ['c', 'asset'] => const AddAssetScreen(),
    ['c', 'order'] => OrderScreen(later: q['mode'] == 'later'),
    ['c', 'schedules'] => const SchedulesScreen(),
    ['c', 'track', final id] => TrackScreen(orderId: id),
    ['c', 'receipt', final id] => ReceiptScreen(orderId: id),
    // Driver
    ['d'] => const DriverRouteScreen(),
    ['d', 'job', final id] => DriverJobScreen(orderId: id),
    ['d', 'dispense', final id] => DriverDispenseScreen(orderId: id),
    ['d', 'handover', final id] => DriverHandoverScreen(orderId: id),
    // Office (web dashboard ≥ 900 px, mobile layout below)
    ['o'] => const DispatchScreen(),
    ['o', 'ledger'] => const LedgerScreen(),
    ['o', 'customers'] => const CustomersScreen(),
    ['o', 'team'] => const TeamScreen(),
    ['o', 'assign', final id] => AssignScreen(orderId: id),
    _ => const Scaffold(body: Center(child: Text('Page not found'))),
  };
}

/// Renders [navProvider] as a Navigator page stack.
class AppRouterDelegate extends RouterDelegate<Object>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Object> {
  AppRouterDelegate(this.ref) {
    _sub = ref.listenManual(navProvider, (_, _) => notifyListeners());
  }

  final WidgetRef ref;
  late final ProviderSubscription<List<String>> _sub;

  @override
  final navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => Navigator(
        key: navigatorKey,
        pages: [
          for (final loc in ref.read(navProvider)) BlurFadePage(key: ValueKey(loc), name: loc, child: _screen(loc)),
        ],
        onDidRemovePage: (page) => ref.read(navProvider.notifier)._removed(page.name),
      );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  void dispose() {
    _sub.close();
    super.dispose();
  }
}

extension ProviderContext on BuildContext {
  /// One-off provider read from widgets that aren't Consumers (callbacks only).
  T read<T>(ProviderListenable<T> provider) => ProviderScope.containerOf(this, listen: false).read(provider);

  void go(String location) => read(navProvider.notifier).go(location);
}
