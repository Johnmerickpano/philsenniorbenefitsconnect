import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../widgets/record_dialogs.dart';
import '../widgets/security_report_dialog.dart';

class _NavItem {
  const _NavItem(
    this.path,
    this.label,
    this.icon, {
    this.adminOnly = false,
    this.badge = false,
    this.securityBadge = false,
  });
  final String path;
  final String label;
  final IconData icon;
  final bool adminOnly;

  /// Shows the number of open review-queue flags.
  final bool badge;

  /// Shows the number of security reports not reviewed yet (red).
  final bool securityBadge;
}

const _overview = [
  _NavItem('/', 'Dashboard', Icons.speed_rounded),
  _NavItem('/records', 'Beneficiary Records', Icons.groups_2_outlined),
  _NavItem('/review', 'Review Queue', Icons.flag_outlined, badge: true),
  _NavItem('/proxies', 'Proxy & Bedridden', Icons.bed_outlined),
  _NavItem('/batch', 'Excel Batch & Reports', Icons.description_outlined),
  _NavItem('/payouts', 'Payout Schedules', Icons.calendar_month_outlined),
];
const _administration = [
  _NavItem('/audit', 'Audit Log', Icons.history_rounded, adminOnly: true),
  _NavItem('/staff', 'Staff Access', Icons.manage_accounts_outlined, adminOnly: true),
  _NavItem('/settings', 'Settings', Icons.settings_outlined, adminOnly: true),
  _NavItem('/security', 'Security Reports', Icons.gpp_maybe_outlined, adminOnly: true, securityBadge: true),
  _NavItem('/profile', 'My Profile', Icons.account_circle_outlined),
];

/// Sidebar + top bar around every signed-in page.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.location, required this.child, this.navigatorKey});
  final String location;
  final Widget child;

  /// The shell's inner navigator. When the page changes, menus and dropdowns
  /// still open on it are closed so they don't float over the new page.
  final GlobalKey<NavigatorState>? navigatorKey;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.navigatorKey?.currentState?.popUntil((route) => route.settings is Page);
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 1100;
      final sidebar = _Sidebar(location: widget.location);
      return Scaffold(
        drawer: wide ? null : Drawer(width: 260, child: sidebar),
        body: Row(
          children: [
            if (wide) SizedBox(width: 248, child: sidebar),
            Expanded(
              child: Column(
                children: [
                  _TopBar(showMenu: !wide),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(c.maxWidth > 700 ? 24 : 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          widget.child,
                          const SizedBox(height: 28),
                          Center(
                            child: Text(
                              'PhilSenior Benefits Connect · Office for Senior Citizens Affairs, City of Oroquieta',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.labelSmall!.copyWith(color: PsbcColors.textSubtle),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({required this.location});
  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final isAdmin = ref.watch(profileProvider)?.isAdmin ?? false;
    Widget section(String label, List<_NavItem> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
          child: Text(
            context.tr(label).toUpperCase(),
            style: t.labelSmall!.copyWith(
              fontWeight: FontWeight.w700,
              color: PsbcColors.textMuted,
              letterSpacing: 1.2,
              fontSize: 11.5,
            ),
          ),
        ),
        for (final item in items)
          if (!item.adminOnly || isAdmin) _NavTile(item: item, active: location == item.path),
      ],
    );
    return Container(
      decoration: const BoxDecoration(
        color: PsbcColors.surface,
        border: Border(right: BorderSide(color: PsbcColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 18, 16, 8), child: PsbcWordmark(logoSize: 36)),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [section('Overview', _overview), section('Administration', _administration)],
            ),
          ),
          // Office note in a rounded box at the bottom (design: ui.pdf).
          Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 14),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: PsbcColors.cream,
              borderRadius: BorderRadius.circular(PsbcRadii.card),
              border: Border.all(color: PsbcColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.lock_outline, size: 14, color: PsbcColors.textMuted),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        context.tr('Updates, imports and exports are logged to your staff ID.'),
                        style: t.labelSmall,
                      ),
                    ),
                  ],
                ),
                // Records Officers report security incidents to the administrators
                // (administrators receive them on the Security Reports page).
                if (!isAdmin) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: PsbcColors.danger,
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 30),
                      textStyle: t.labelSmall!.copyWith(fontWeight: FontWeight.w600),
                    ),
                    onPressed: () {
                      Scaffold.maybeOf(context)?.closeDrawer();
                      showSecurityReportDialog(context);
                    },
                    icon: const Icon(Icons.report_gmailerrorred_outlined, size: 16),
                    label: Text(context.tr('Report a security concern')),
                  ),
                ],
                const SizedBox(height: 10),
                Text(
                  'Office for Senior Citizens Affairs',
                  style: t.labelSmall!.copyWith(fontWeight: FontWeight.w700, color: PsbcColors.heading),
                ),
                Text('City of Oroquieta, Misamis Occidental', style: t.labelSmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavTile extends ConsumerWidget {
  const _NavTile({required this.item, required this.active});
  final _NavItem item;
  final bool active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final openFlags = item.badge ? ref.watch(openFlagsProvider).value ?? 0 : 0;
    final openReports = item.securityBadge ? ref.watch(securityReportsProvider).value?.$2 ?? 0 : 0;
    // Active: light green tint with a left accent bar (green marks the current location only).
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Semantics(
        selected: active,
        child: Material(
          color: active ? PsbcColors.mint : Colors.transparent,
          borderRadius: BorderRadius.circular(PsbcRadii.control),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Scaffold.maybeOf(context)?.closeDrawer();
              context.go(item.path);
            },
            child: Container(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: active ? PsbcColors.primary : Colors.transparent, width: 3)),
              ),
              padding: const EdgeInsets.fromLTRB(9, 9, 10, 9),
              child: Row(
                children: [
                  Icon(item.icon, size: 18, color: active ? PsbcColors.primary : PsbcColors.textMuted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.tr(item.label),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        color: active ? PsbcColors.primaryInk : PsbcColors.text,
                      ),
                    ),
                  ),
                  if (openFlags > 0)
                    Pill(Fmt.count(openFlags), background: PsbcColors.warningBg, foreground: PsbcColors.warning),
                  if (openReports > 0)
                    Pill(Fmt.count(openReports), background: PsbcColors.dangerBg, foreground: PsbcColors.danger),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({required this.showMenu});
  final bool showMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider);
    if (profile == null) return const SizedBox(height: 60);
    final openFlags = ref.watch(openFlagsProvider).value ?? 0;
    final t = Theme.of(context).textTheme;
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: PsbcColors.surface,
        border: Border(bottom: BorderSide(color: PsbcColors.border)),
      ),
      child: Row(
        children: [
          if (showMenu)
            IconButton(
              tooltip: context.tr('Menu'),
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu),
            ),
          const Expanded(
            child: Align(alignment: Alignment.centerLeft, child: _GlobalSearch()),
          ),
          const SizedBox(width: 12),
          IconButton(
            tooltip: openFlags > 0 ? 'Review queue: ${Fmt.count(openFlags)} waiting' : 'Review queue: nothing waiting',
            onPressed: () => context.go('/review'),
            icon: Badge(
              isLabelVisible: openFlags > 0,
              backgroundColor: PsbcColors.warning,
              label: Text(Fmt.count(openFlags)),
              child: const Icon(Icons.notifications_none_rounded, size: 22, color: PsbcColors.primaryInk),
            ),
          ),
          const SizedBox(width: 12),
          Container(width: 1, height: 28, color: PsbcColors.border),
          const SizedBox(width: 12),
          // Name and avatar open the user's own profile.
          Tooltip(
            message: context.tr('My profile'),
            child: InkWell(
              borderRadius: BorderRadius.circular(PsbcRadii.control),
              onTap: () => context.go('/profile'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: PsbcColors.mint,
                      child: Text(
                        profile.initials,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: PsbcColors.primaryInk,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (MediaQuery.of(context).size.width > 820)
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(profile.fullName, style: t.titleSmall!.copyWith(fontSize: 13.5)),
                          Text('${context.tr(profile.roleLabel)} · ${profile.staffId}', style: t.labelSmall),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
            onPressed: () => ref.read(authProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(context.tr('Sign out')),
          ),
        ],
      ),
    );
  }
}

/// "Search OSCA ID, full name or barangay" with a results dropdown.
class _GlobalSearch extends ConsumerStatefulWidget {
  const _GlobalSearch();

  @override
  ConsumerState<_GlobalSearch> createState() => _GlobalSearchState();
}

class _GlobalSearchState extends ConsumerState<_GlobalSearch> {
  final _controller = SearchController();
  Timer? _debounce;
  String _lastQuery = '';
  List<Json> _results = [];
  String? _error;

  Future<void> _search(String q) async {
    _lastQuery = q;
    if (q.trim().length < 2) {
      _results = [];
      return;
    }
    try {
      final results = await ref.read(apiProvider).search(q.trim());
      if (q == _lastQuery) {
        _results = results;
        _error = null;
      }
    } catch (e) {
      _error = e is ApiException ? e.message : 'Search failed';
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 520),
    child: SearchAnchor(
      searchController: _controller,
      viewHintText: context.tr('Search OSCA ID, full name or barangay'),
      viewConstraints: const BoxConstraints(maxHeight: 420),
      builder: (context, controller) => SearchBar(
        controller: controller,
        onTap: controller.openView,
        onChanged: (_) => controller.openView(),
        hintText: context.tr('Search OSCA ID, full name or barangay'),
        leading: const Icon(Icons.search, color: PsbcColors.textMuted, size: 20),
        elevation: const WidgetStatePropertyAll(0),
        backgroundColor: const WidgetStatePropertyAll(PsbcColors.surface),
        constraints: const BoxConstraints(minHeight: 38, maxHeight: 38),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(PsbcRadii.control),
            side: const BorderSide(color: PsbcColors.borderStrong),
          ),
        ),
        hintStyle: const WidgetStatePropertyAll(TextStyle(color: PsbcColors.textSubtle, fontSize: 13.5)),
      ),
      suggestionsBuilder: (context, controller) async {
        await _search(controller.text);
        if (!context.mounted) return const [];
        if (_error != null) return [ListTile(leading: const Icon(Icons.error_outline), title: Text(_error!))];
        if (controller.text.trim().length < 2) {
          return [ListTile(title: Text(context.tr('Type at least 2 characters')))];
        }
        if (_results.isEmpty) {
          return [ListTile(leading: const Icon(Icons.search_off), title: Text(context.tr('No matches found')))];
        }
        return [
          for (final r in _results)
            ListTile(
              leading: Icon(
                r['kind'] == 'BARANGAY' ? Icons.location_on_outlined : Icons.person_outline,
                color: PsbcColors.primary,
              ),
              title: Text('${r['display_name']}'),
              subtitle: Text(
                r['kind'] == 'BARANGAY'
                    ? context.tr('Barangay · show its records')
                    : [r['osca_id'], r['barangay_name']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
              ),
              trailing: r['record_status'] != null ? StatusPill(status: '${r['record_status']}') : null,
              onTap: () {
                controller.closeView('');
                if (r['kind'] == 'BARANGAY') {
                  context.go('/records?barangay=${r['barangay_code']}');
                } else {
                  showRecordDetail(context, '${r['beneficiary_id']}');
                }
              },
            ),
        ];
      },
    ),
  );
}
