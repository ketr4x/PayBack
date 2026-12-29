import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/friends/friend_profile_screen.dart';
import '../features/friends/friends_screen.dart';
import '../features/home/home_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/purchases/add_purchase_screen.dart';
import '../features/purchases/purchase_detail_screen.dart';
import '../features/purchases/purchases_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/squads/squads_screen.dart';
import '../providers/app_providers.dart';
import '../shared/widgets/payback_logo.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter createAppRouter() {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/purchases',
                builder: (context, state) => const PurchasesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/friends',
                builder: (context, state) => const FriendsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/insights',
                builder: (context, state) => const InsightsScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/purchases/new',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => AddPurchaseScreen(
          preselectedSquadId: state.uri.queryParameters['squadId'],
          preselectedFriendId: state.uri.queryParameters['friendId'],
        ),
      ),
      GoRoute(
        path: '/purchases/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => PurchaseDetailScreen(
          purchaseId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/purchases/:id/edit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => AddPurchaseScreen(
          purchaseId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/friends/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => FriendProfileScreen(
          friendId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/squads',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SquadsScreen(),
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
    ],
  );
}

class _AppShell extends ConsumerWidget {
  const _AppShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  void _onSelect(int index) {
    HapticFeedback.selectionClick();
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  Widget _badgedIcon(IconData icon, int count) {
    if (count <= 0) return Icon(icon);
    return Badge.count(
      count: count,
      maxCount: 99,
      child: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activePurchases =
        ref.watch(purchaseTotalsProvider.select((totals) => totals.active));
    final owingFriends = ref.watch(friendSummariesProvider.select(
      (summaries) => summaries.value?.where((f) => !f.isSettled).length ?? 0,
    ));
    final borderColor = Theme.of(context).colorScheme.outline;

    return LayoutBuilder(
      builder: (context, constraints) {
        final useRail = constraints.maxWidth >= 680;
        if (useRail) {
          return Scaffold(
            body: Row(
              children: [
                NavigationRail(
                  scrollable: true,
                  selectedIndex: navigationShell.currentIndex,
                  onDestinationSelected: _onSelect,
                  labelType: NavigationRailLabelType.all,
                  leading: Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 16),
                    child: Column(
                      children: [
                        const PayBackLogo(size: 38),
                        const SizedBox(height: 16),
                        FloatingActionButton.small(
                          heroTag: 'rail_add_purchase',
                          tooltip: 'New Purchase',
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            context.push('/purchases/new');
                          },
                          child: const Icon(Icons.add_rounded),
                        ),
                      ],
                    ),
                  ),
                  destinations: [
                    const NavigationRailDestination(
                      icon: Icon(Icons.home_outlined),
                      selectedIcon: Icon(Icons.home_rounded),
                      label: Text('Home'),
                    ),
                    NavigationRailDestination(
                      icon: _badgedIcon(
                        Icons.receipt_long_outlined,
                        activePurchases,
                      ),
                      selectedIcon: _badgedIcon(
                        Icons.receipt_long_rounded,
                        activePurchases,
                      ),
                      label: const Text('Purchases'),
                    ),
                    NavigationRailDestination(
                      icon: _badgedIcon(
                        Icons.people_outline_rounded,
                        owingFriends,
                      ),
                      selectedIcon: _badgedIcon(
                        Icons.people_rounded,
                        owingFriends,
                      ),
                      label: const Text('Friends'),
                    ),
                    const NavigationRailDestination(
                      icon: Icon(Icons.insights_outlined),
                      selectedIcon: Icon(Icons.insights_rounded),
                      label: Text('Insights'),
                    ),
                  ],
                ),
                VerticalDivider(width: 1, thickness: 1, color: borderColor),
                Expanded(child: navigationShell),
              ],
            ),
          );
        }

        return Scaffold(
          body: navigationShell,
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: borderColor.withValues(alpha: 0.7),
                  width: 1,
                ),
              ),
            ),
            child: NavigationBar(
              selectedIndex: navigationShell.currentIndex,
              onDestinationSelected: _onSelect,
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: _badgedIcon(
                    Icons.receipt_long_outlined,
                    activePurchases,
                  ),
                  selectedIcon: _badgedIcon(
                    Icons.receipt_long_rounded,
                    activePurchases,
                  ),
                  label: 'Purchases',
                ),
                NavigationDestination(
                  icon: _badgedIcon(Icons.people_outline_rounded, owingFriends),
                  selectedIcon: _badgedIcon(Icons.people_rounded, owingFriends),
                  label: 'Friends',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.insights_outlined),
                  selectedIcon: Icon(Icons.insights_rounded),
                  label: 'Insights',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
