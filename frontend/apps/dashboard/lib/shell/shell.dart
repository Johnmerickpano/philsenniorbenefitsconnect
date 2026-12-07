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
  _NavItem('/', 'Dashboard', Icons.space_dashboard_outlined),
  _NavItem('/records', 'Beneficiary Records', Icons.groups_2_outlined),
  _NavItem('/review', 'Review Queue', Icons.fact_check_outlined, badge: true),
  _NavItem('/proxies', 'Proxy & Bedridden', Icons.personal_injury_outlined),
  _NavItem('/batch', 'Excel Batch & Reports', Icons.table_view_outlined),
  _NavItem('/payouts', 'Payout Schedules', Icons.calendar_month_outlined),
];
const _administration = [
  _NavItem('/audit', 'Audit Log', Icons.history_rounded, adminOnly: true),
  _NavItem('/staff', 'Staff Access', Icons.manage_accounts_outlined, adminOnly: true),
  _NavItem('/settings', 'Settings', Icons.settings_outlined, adminOnly: true),
  _NavItem('/security', 'Security Reports', Icons.shield_outlined, adminOnly: true, securityBadge: true),
  _NavItem('/profile', 'My Profile', Icons.person_outline_rounded),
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
        drawer: wide ? null : Drawer(width: 248, backgroundColor: PsbcSoft.canvas, child: sidebar),
        body: Row(
          children: [
            if (wide) SizedBox(width: 240, child: sidebar),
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
                              style: Theme.of(context).textTheme.bodySmall,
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
          padding: const EdgeInsets.fromLTRB(10, 18, 10, 6),
          child: Text(
            context.tr(label).toUpperCase(),
            style: t.labelSmall!.copyWith(
              fontWeight: FontWeight.w600,
              color: PsbcColors.textMuted,
              letterSpacing: 0.9,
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
        color: PsbcSoft.canvas,
        border: Border(right: BorderSide(color: PsbcSoft.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(padding: EdgeInsets.fromLTRB(20, 18, 14, 0), child: _BrandHeader()),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              children: [section('Overview', _overview), section('Administration', _administration)],
            ),
          ),
          // Office note in a white card at the bottom.
          Container(
            margin: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            decoration: BoxDecoration(
              color: PsbcSoft.canvas,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white, width: 1.2),
              boxShadow: PsbcSoft.raised,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.lock_outline_rounded, size: 16, color: PsbcColors.textMuted),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        context.tr('Updates, imports and exports are logged to your staff ID.'),
                        style: t.bodySmall!.copyWith(height: 1.45),
                      ),
                    ),
                  ],
                ),
                // Administrative Staff report security incidents to the administrators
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
                const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider(color: PsbcSoft.line)),
                Text(
                  'Office for Senior Citizens Affairs',
                  style: t.bodySmall!.copyWith(fontWeight: FontWeight.w600, color: PsbcColors.heading),
                ),
                Text('City of Oroquieta, Misamis Occidental', style: t.bodySmall!.copyWith(height: 1.45)),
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
    // Active: filled forest-green pill with white icon and text.
    Widget badge(int count, Color bg, Color fg) => Container(
      constraints: const BoxConstraints(minWidth: 22),
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(PsbcRadii.pill)),
      child: Text(
        Fmt.count(count),
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        selected: active,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            boxShadow: active
                ? [
                    const BoxShadow(color: Color(0x4D144237), blurRadius: 16, offset: Offset(2, 6)),
                  ]
                : null,
          ),
          child: Material(
            color: active ? PsbcSoft.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                Scaffold.maybeOf(context)?.closeDrawer();
                context.go(item.path);
              },
              hoverColor: active ? Colors.transparent : PsbcSoft.primary.withValues(alpha: 0.05),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                child: Row(
                  children: [
                    Icon(item.icon, size: 19, color: active ? Colors.white : PsbcColors.textMuted),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        context.tr(item.label),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                          letterSpacing: -0.1,
                          color: active ? Colors.white : const Color(0xFF3B443F),
                        ),
                      ),
                    ),
                    if (openFlags > 0)
                      badge(openFlags, active ? const Color(0xFFFBF1D8) : const Color(0xFFFBF1D8), const Color(0xFF8A5A0B)),
                    if (openReports > 0)
                      badge(openReports, const Color(0xFFF7E4E6), const Color(0xFF9F1D2B)),
                  ],
                ),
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
    if (profile == null) return const SizedBox(height: 64);
    final openFlags = ref.watch(openFlagsProvider).value ?? 0;
    final t = Theme.of(context).textTheme;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: const BoxDecoration(
        color: PsbcSoft.canvas,
        border: Border(bottom: BorderSide(color: PsbcSoft.line)),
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
          // Bell in a raised soft tile.
          DecoratedBox(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: PsbcSoft.raised),
            child: IconButton(
              tooltip: openFlags > 0 ? 'Review queue: ${Fmt.count(openFlags)} waiting' : 'Review queue: nothing waiting',
              onPressed: () => context.go('/review'),
              style: IconButton.styleFrom(
                backgroundColor: PsbcSoft.canvas,
                fixedSize: const Size(40, 40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: const BorderSide(color: Colors.white, width: 1.2),
                ),
              ),
              icon: Badge(
                isLabelVisible: openFlags > 0,
                backgroundColor: const Color(0xFFFBF1D8),
                textColor: const Color(0xFF8A5A0B),
                offset: const Offset(8, -8),
                label: Text(Fmt.count(openFlags), style: const TextStyle(fontWeight: FontWeight.w700)),
                child: const Icon(Icons.notifications_none_rounded, size: 22, color: PsbcColors.primaryInk),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Container(width: 1, height: 36, color: PsbcSoft.line),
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
                      radius: 18,
                      backgroundColor: PsbcSoft.avatar,
                      child: Text(
                        profile.initials,
                        style: const TextStyle(fontWeight: FontWeight.w600, color: PsbcSoft.primary, fontSize: 15),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (MediaQuery.of(context).size.width > 820)
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(profile.fullName, style: t.titleSmall!.copyWith(fontSize: 13.5)),
                          Text('${context.tr(profile.roleLabel)} · ${profile.staffId}', style: t.bodySmall),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () => ref.read(authProvider.notifier).signOut(),
            icon: const Icon(Icons.logout_rounded, size: 18, color: PsbcColors.heading),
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
    constraints: const BoxConstraints(maxWidth: 384),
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
        backgroundColor: const WidgetStatePropertyAll(PsbcSoft.well),
        constraints: const BoxConstraints(minHeight: 40, maxHeight: 40),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 16)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: PsbcSoft.wellBorder),
          ),
        ),
        hintStyle: const WidgetStatePropertyAll(TextStyle(color: PsbcColors.textMuted, fontSize: 14.5)),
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
                color: PsbcSoft.primary,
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

/// Sidebar header: the PhilSenior logo (hand-and-family mark with
/// "PHILSENIOR / BENEFITS CONNECT").
class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) => const Align(
    alignment: Alignment.centerLeft,
    child: PsbcWordmark(logoSize: 40),
  );
}
