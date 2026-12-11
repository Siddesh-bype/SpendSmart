import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'home_screen.dart';
import 'analytics_screen.dart';
import 'budget_screen.dart';
import 'settings_screen.dart';
import 'groups_screen.dart';
import '../utils/design.dart';
import '../utils/theme.dart';
import '../providers/recurring_expense_provider.dart';
import '../providers/expense_provider.dart';

class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  // Tab a tap is animating to; pages passed on the way are ignored.
  int? _tapTarget;
  late final PageController _pageController;
  // One primary controller per tab so re-tapping the active tab can scroll
  // that tab back to the top. Page scroll views pick this up by inheritance
  // (Analytics can attach up to three, one per sub-tab).
  final _scrollControllers = List.generate(5, (_) => ScrollController());

  final List<Widget> _screens = const [
    HomeScreen(),
    AnalyticsScreen(),
    BudgetScreen(),
    GroupsScreen(),
    SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _generateDue());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController.dispose();
    for (final controller in _scrollControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Charges whatever fell due while the app was not watching.
  ///
  /// A launch-only run misses the common case: the app stays resident for days
  /// and a daily rule falls due in between.
  void _generateDue() {
    if (!mounted) return;
    // Never a floating future: a failed storage write must not surface as an
    // unhandled async error, and the next launch/resume retries it anyway.
    unawaited(
      ref
          .read(recurringExpenseProvider.notifier)
          .generateDueExpenses(ref.read(expenseProvider.notifier))
          .catchError(
            (Object error) => debugPrint('Recurring generation failed: $error'),
          ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _generateDue();
  }

  /// Scrolls every scroll view attached to [index]'s controller back to the
  /// top; Analytics keeps up to three attached (one per sub-tab).
  void _scrollToTop(int index) {
    final duration = AppMotion.duration(context, AppDuration.base);
    final curve = AppMotion.curve(context, Curves.easeOutCubic);
    for (final position in _scrollControllers[index].positions.toList()) {
      if (duration == Duration.zero) {
        position.jumpTo(0);
      } else {
        position.animateTo(0, duration: duration, curve: curve);
      }
    }
  }

  void _onTabTap(int index) {
    if (_currentIndex == index) {
      _scrollToTop(index);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = index);
    final duration = AppMotion.duration(context, AppDuration.base);
    if (duration == Duration.zero) {
      _pageController.jumpToPage(index);
    } else {
      _tapTarget = index;
      _pageController
          .animateToPage(
            index,
            duration: duration,
            curve: AppMotion.curve(context, Curves.easeOutCubic),
          )
          .whenComplete(() {
            // A rapid second tap replaces _tapTarget; only the latest
            // animation may clear it.
            if (_tapTarget == index) _tapTarget = null;
          });
    }
  }

  void _onPageChanged(int index) {
    if (_tapTarget != null && index != _tapTarget) return;
    if (_currentIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = SchemeTheme.of(context);

    final scaffold = Scaffold(
      extendBody: false,
      body: PageView(
        controller: _pageController,
        onPageChanged: _onPageChanged,
        children: [
          for (var i = 0; i < _screens.length; i++)
            PrimaryScrollController(
              controller: _scrollControllers[i],
              child: _KeepAliveTab(child: _screens[i]),
            ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(color: scheme.border, width: AppStroke.hairline),
          ),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                Expanded(
                  child: _navItem(
                    0,
                    Icons.home_rounded,
                    Icons.home_outlined,
                    'Home',
                    scheme,
                  ),
                ),
                Expanded(
                  child: _navItem(
                    1,
                    Icons.pie_chart_rounded,
                    Icons.pie_chart_outline_rounded,
                    'Analytics',
                    scheme,
                  ),
                ),
                Expanded(
                  child: _navItem(
                    2,
                    Icons.account_balance_wallet_rounded,
                    Icons.account_balance_wallet_outlined,
                    'Budget',
                    scheme,
                  ),
                ),
                Expanded(
                  child: _navItem(
                    3,
                    Icons.groups_rounded,
                    Icons.groups_outlined,
                    'Groups',
                    scheme,
                  ),
                ),
                Expanded(
                  child: _navItem(
                    4,
                    Icons.settings_rounded,
                    Icons.settings_outlined,
                    'Settings',
                    scheme,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // The four other screens are PageView bodies, not routes, so without this
    // the system back button leaves the app from any tab.
    return PopScope(
      canPop: _currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onTabTap(0);
      },
      child: scaffold,
    );
  }

  // Returns inner widget only; Expanded wrapper is applied at call site.
  Widget _navItem(
    int index,
    IconData activeIcon,
    IconData inactiveIcon,
    String label,
    SchemeTheme scheme,
  ) {
    final selected = _currentIndex == index;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: Colors.transparent,
        child: InkResponse(
          onTap: () => _onTabTap(index),
          radius: 28,
          splashColor: scheme.primary.withValues(alpha: 0.20),
          highlightColor: scheme.primary.withValues(alpha: 0.10),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: AppMotion.duration(context, AppDuration.base),
                curve: AppMotion.curve(context, Curves.easeOutExpo),
                padding: EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: selected ? 6 : 4,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.10)
                      : Colors.transparent,
                  borderRadius: AppRadius.fieldAll,
                ),
                child: Icon(
                  selected ? activeIcon : inactiveIcon,
                  color: selected ? scheme.primary : scheme.muted,
                  size: selected ? 22 : 20,
                ),
              ),
              const SizedBox(height: 2),
              AnimatedDefaultTextStyle(
                duration: AppMotion.duration(
                  context,
                  const Duration(milliseconds: 200),
                ),
                style: TextStyle(
                  fontSize: AppType.micro,
                  color: selected ? scheme.primary : scheme.muted,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  letterSpacing: 0.2,
                  height: 1.2,
                ),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KeepAliveTab extends StatefulWidget {
  const _KeepAliveTab({required this.child});

  final Widget child;

  @override
  State<_KeepAliveTab> createState() => _KeepAliveTabState();
}

class _KeepAliveTabState extends State<_KeepAliveTab>
    with AutomaticKeepAliveClientMixin<_KeepAliveTab> {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
