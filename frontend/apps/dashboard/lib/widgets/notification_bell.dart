import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';

/// The top-bar bell: unread badge and a dropdown with the review queue,
/// published payouts and (administrators only) security reports.
class NotificationBell extends ConsumerStatefulWidget {
  const NotificationBell({super.key});

  @override
  ConsumerState<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends ConsumerState<NotificationBell> {
  final _menu = MenuController();
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(notificationsProvider);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      ref.invalidate(notificationsProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _markRead(NotificationItem item) => _run(() => ref.read(apiProvider).markNotificationsRead([item.key]));

  void _markAllRead() => _run(() => ref.read(apiProvider).markAllNotificationsRead());

  void _open(NotificationItem item) {
    _menu.close();
    if (!item.read) _markRead(item);
    context.go(item.link);
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(notificationsProvider);
    final list = async.value;
    final unread = list?.unread ?? 0;
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(-330, 8),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(PsbcColors.surface),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
        elevation: const WidgetStatePropertyAll(8),
      ),
      menuChildren: [
        SizedBox(
          width: 380,
          child: _Panel(
            list: list,
            error: async.hasError && list == null,
            busy: _busy,
            onOpen: _open,
            onMarkRead: _markRead,
            onMarkAllRead: _markAllRead,
            onRetry: () => ref.invalidate(notificationsProvider),
          ),
        ),
      ],
      builder: (context, controller, _) => DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: PsbcSoft.raised),
        child: IconButton(
          tooltip: unread > 0 ? 'Notifications: ${Fmt.count(unread)} unread' : 'Notifications',
          onPressed: () {
            if (controller.isOpen) {
              controller.close();
            } else {
              ref.invalidate(notificationsProvider); // fresh list when opened
              controller.open();
            }
          },
          style: IconButton.styleFrom(
            backgroundColor: PsbcSoft.canvas,
            fixedSize: const Size(40, 40),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Colors.white, width: 1.2),
            ),
          ),
          icon: Badge(
            isLabelVisible: unread > 0,
            backgroundColor: const Color(0xFFFBF1D8),
            textColor: const Color(0xFF8A5A0B),
            offset: const Offset(8, -8),
            label: Text(unread > 99 ? '99+' : Fmt.count(unread), style: const TextStyle(fontWeight: FontWeight.w700)),
            child: const Icon(Icons.notifications_none_rounded, size: 22, color: PsbcColors.primaryInk),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.list,
    required this.error,
    required this.busy,
    required this.onOpen,
    required this.onMarkRead,
    required this.onMarkAllRead,
    required this.onRetry,
  });

  final NotificationList? list;
  final bool error;
  final bool busy;
  final void Function(NotificationItem) onOpen;
  final void Function(NotificationItem) onMarkRead;
  final VoidCallback onMarkAllRead;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final items = list?.items ?? const <NotificationItem>[];
    final unread = list?.unread ?? 0;
    Widget body;
    if (error) {
      body = Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Text('Notifications could not be loaded.', style: t.bodyMedium),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      );
    } else if (list == null) {
      body = const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    } else if (items.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(
          children: [
            const Icon(Icons.notifications_off_outlined, color: PsbcColors.textSubtle, size: 32),
            const SizedBox(height: 8),
            Text('You are all caught up.', style: t.bodyMedium),
          ],
        ),
      );
    } else {
      // Not a ListView: menus measure their content, which lazy lists cannot do.
      // The server sends at most 50 items.
      body = ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 420),
        child: SingleChildScrollView(
          primary: false, // the menu panel already uses the primary controller
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: PsbcSoft.line),
                _Tile(item: items[i], busy: busy, onOpen: onOpen, onMarkRead: onMarkRead),
              ],
            ],
          ),
        ),
      );
    }
    final hidden = (list?.total ?? 0) - items.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 10, 10),
          child: Row(
            children: [
              Flexible(
                child: Text('Notifications', style: t.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(width: 8),
              if (unread > 0)
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBF1D8),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${Fmt.count(unread)} unread',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Color(0xFF8A5A0B), fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                ),
              const Spacer(),
              TextButton(
                onPressed: unread > 0 && !busy ? onMarkAllRead : null,
                child: const Text('Mark all as read'),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: PsbcSoft.line),
        body,
        if (hidden > 0) ...[
          const Divider(height: 1, color: PsbcSoft.line),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${Fmt.count(hidden)} older notifications are not shown. Open the review queue to see everything.',
              style: t.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.item, required this.busy, required this.onOpen, required this.onMarkRead});
  final NotificationItem item;
  final bool busy;
  final void Function(NotificationItem) onOpen;
  final void Function(NotificationItem) onMarkRead;

  static (IconData, Color, Color) _look(String kind) => switch (kind) {
    'SECURITY' => (Icons.shield_outlined, const Color(0xFFB3261E), const Color(0xFFFBE9E7)),
    'PAYOUT' => (Icons.payments_outlined, const Color(0xFF157347), const Color(0xFFE5EEE9)),
    'PROXY_REQUEST' => (Icons.how_to_reg_outlined, const Color(0xFF8A5A0B), const Color(0xFFFBF1D8)),
    _ => (Icons.fact_check_outlined, const Color(0xFF8A5A0B), const Color(0xFFFBF1D8)),
  };

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (icon, ink, fill) = _look(item.kind);
    return Material(
      color: item.read ? PsbcColors.surface : const Color(0xFFF7FAF8),
      child: InkWell(
        onTap: () => onOpen(item),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(radius: 17, backgroundColor: fill, child: Icon(icon, size: 18, color: ink)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: t.titleSmall!.copyWith(fontWeight: item.read ? FontWeight.w500 : FontWeight.w700),
                    ),
                    if (item.body.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(item.body, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                    const SizedBox(height: 4),
                    Text(Fmt.dateTime(item.at), style: t.bodySmall!.copyWith(color: PsbcColors.textSubtle)),
                  ],
                ),
              ),
              if (item.read)
                const SizedBox(width: 40)
              else
                IconButton(
                  tooltip: 'Mark as read',
                  onPressed: busy ? null : () => onMarkRead(item),
                  icon: const Icon(Icons.done_rounded, size: 18),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
