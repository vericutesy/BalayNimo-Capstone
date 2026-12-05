import 'package:flutter/material.dart';

import 'package:balaynimo/features/favorites/presentation/favorites_page.dart';
import 'package:balaynimo/features/map/presentation/map_page.dart';
import 'package:balaynimo/features/search/presentation/search_page.dart';

/// Tenant home: bottom navigation across Explore, Saved and Account.
/// (Map, Messages and Applications tabs join in later phases.)
class TenantShell extends StatefulWidget {
  const TenantShell({super.key, required this.account});

  /// The account tab content (profile, verification, logout).
  final Widget account;

  @override
  State<TenantShell> createState() => _TenantShellState();
}

class _TenantShellState extends State<TenantShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: [
        const SearchPage(),
        const MapPage(),
        const FavoritesPage(),
        widget.account,
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.search), label: 'Explore'),
          NavigationDestination(
              icon: Icon(Icons.map_outlined),
              selectedIcon: Icon(Icons.map),
              label: 'Map'),
          NavigationDestination(
              icon: Icon(Icons.favorite_border),
              selectedIcon: Icon(Icons.favorite),
              label: 'Saved'),
          NavigationDestination(
              icon: Icon(Icons.person_outline),
              selectedIcon: Icon(Icons.person),
              label: 'Account'),
        ],
      ),
    );
  }
}
