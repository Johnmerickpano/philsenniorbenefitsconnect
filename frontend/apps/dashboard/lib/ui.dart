import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

/// User-facing text for any error thrown by the API client.
String errorText(Object error) => error is ApiException ? error.message : 'Something went wrong. Please try again.';

/// The app-wide messenger, so a toast survives the page that raised it
/// (for example "Signed in" while the login page is replaced by the dashboard).
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Bottom-right toast. Success toasts use the dark institutional green; errors red.
void toast(BuildContext context, String message, {bool error = false}) =>
    _show(messengerKey.currentState ?? ScaffoldMessenger.maybeOf(context), message, error: error);

/// A toast that does not need a page: safe after the page that started the work has closed.
void notify(String message, {bool error = false}) => _show(messengerKey.currentState, message, error: error);

void _show(ScaffoldMessengerState? messenger, String message, {bool error = false}) {
  if (messenger == null) return;
  final screen = MediaQuery.sizeOf(messenger.context).width;
  const width = 400.0, gap = 24.0;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        // Pin to the bottom-right corner on wide screens; full width (with margins) on narrow ones.
        margin: EdgeInsets.fromLTRB(screen > width + gap * 2 ? screen - width - gap : gap, 0, gap, gap),
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(PsbcRadii.card)),
        elevation: 6,
        duration: const Duration(seconds: 4),
        showCloseIcon: true,
        closeIconColor: Colors.white70,
        content: Row(
          children: [
            Icon(
              error ? Icons.error_outline : Icons.check_circle_rounded,
              color: error ? Colors.white : const Color(0xFF9FD9B5),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: const TextStyle(fontSize: 13.5, height: 1.35))),
          ],
        ),
        backgroundColor: error ? PsbcColors.danger : PsbcColors.panel,
      ),
    );
}

/// Section header: title (with optional badge), one-line description, actions.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.subtitle, this.actions = const [], this.badge});
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  final Widget? badge;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 12,
      spacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: t.headlineMedium),
                if (badge != null) ...[const SizedBox(width: 10), badge!],
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
            ],
          ],
        ),
        if (actions.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
      ],
    );
  }
}

/// One white panel per section: header, then body.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.header, required this.child, this.padBody = true});
  final Widget header;
  final Widget child;
  final bool padBody;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      // Generous inset on wide screens (design screenshots); tighter on phones.
      final pad = c.maxWidth > 700 ? 24.0 : 16.0;
      return PsbcCard(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(padding: EdgeInsets.fromLTRB(pad, pad + 4, pad, 20), child: header),
            // Tables draw their own rounded box, so every body gets the same inset.
            Padding(padding: EdgeInsets.fromLTRB(pad, 0, pad, pad), child: child),
          ],
        ),
      );
    },
  );
}

/// "Restricted" badge for sections with access-controlled data.
class RestrictedBadge extends StatelessWidget {
  const RestrictedBadge({super.key});

  @override
  Widget build(BuildContext context) => Pill(
    context.tr('Restricted'),
    background: PsbcColors.dangerBg,
    foreground: PsbcColors.danger,
    icon: Icons.lock_outline,
  );
}

/// Dialog frame used by all forms.
class FormDialog extends StatelessWidget {
  const FormDialog({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    required this.actions,
    this.width = 560,
    this.icon,
  });
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (icon != null) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(icon, color: PsbcColors.primaryInk, size: 20),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.titleLarge),
                        if (subtitle != null) ...[const SizedBox(height: 4), Text(subtitle!, style: t.bodySmall)],
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Close'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 8), child: child),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: Wrap(alignment: WrapAlignment.end, spacing: 10, runSpacing: 10, children: actions),
            ),
          ],
        ),
      ),
    );
  }
}

/// Labelled text input bound to a server-side field error.
class FormText extends StatelessWidget {
  const FormText({
    super.key,
    required this.label,
    required this.controller,
    this.error,
    this.hint,
    this.obscure = false,
    this.keyboard,
    this.formatters,
    this.suffix,
    this.maxLines = 1,
    this.autofocus = false,
    this.onSubmitted,
    this.required = false,
    this.autofill,
  });
  final String label;
  final TextEditingController controller;
  final String? error;
  final String? hint;
  final bool obscure;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final Widget? suffix;
  final int maxLines;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final bool required;
  final Iterable<String>? autofill;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text.rich(
        TextSpan(
          text: label,
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: PsbcColors.danger),
              ),
          ],
        ),
        style: Theme.of(context).textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w600, color: PsbcColors.text),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        obscureText: obscure,
        keyboardType: keyboard,
        inputFormatters: formatters,
        maxLines: maxLines,
        autofocus: autofocus,
        onSubmitted: onSubmitted,
        autofillHints: autofill,
        decoration: InputDecoration(hintText: hint, errorText: error, suffixIcon: suffix),
      ),
    ],
  );
}

/// Labelled dropdown.
class FormSelect<T> extends StatelessWidget {
  const FormSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.error,
    this.required = false,
  });
  final String label;
  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final String? error;
  final bool required;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text.rich(
        TextSpan(
          text: label,
          children: [
            if (required)
              const TextSpan(
                text: ' *',
                style: TextStyle(color: PsbcColors.danger),
              ),
          ],
        ),
        style: Theme.of(context).textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w600, color: PsbcColors.text),
      ),
      const SizedBox(height: 6),
      DropdownButtonFormField<T>(
        initialValue: value,
        isExpanded: true,
        items: [for (final (v, label) in items) DropdownMenuItem(value: v, child: Text(label))],
        onChanged: onChanged,
        decoration: InputDecoration(errorText: error),
        borderRadius: BorderRadius.circular(PsbcRadii.control),
      ),
    ],
  );
}

/// Confirmation dialog; returns true when confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => FormDialog(
      title: title,
      width: 440,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.tr('CANCEL'))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: PsbcColors.danger) : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
      ],
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    ),
  );
  return result ?? false;
}

/// Button that shows a spinner while [onPressed] runs.
class BusyButton extends StatefulWidget {
  const BusyButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.outlined = false,
    this.danger = false,
  });
  final String label;
  final Future<void> Function()? onPressed;
  final IconData? icon;
  final bool outlined;
  final bool danger;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onPressed == null || _busy ? null : _run;
    final icon = _busy
        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
        : (widget.icon == null ? null : Icon(widget.icon, size: 18));
    final label = Text(widget.label);
    if (widget.outlined) {
      return icon == null
          ? OutlinedButton(onPressed: onPressed, child: label)
          : OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label);
    }
    final style = widget.danger ? FilledButton.styleFrom(backgroundColor: PsbcColors.danger) : null;
    return icon == null
        ? FilledButton(style: style, onPressed: onPressed, child: label)
        : FilledButton.icon(style: style, onPressed: onPressed, icon: icon, label: label);
  }
}

/// Grid that switches between 1..[max] columns by available width.
class ResponsiveGrid extends StatelessWidget {
  const ResponsiveGrid({super.key, required this.children, this.minItemWidth = 240, this.max = 4, this.spacing = 16});
  final List<Widget> children;
  final double minItemWidth;
  final int max;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final columns = (c.maxWidth / minItemWidth).floor().clamp(1, max);
      final width = (c.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final child in children) SizedBox(width: width, child: child)],
      );
    },
  );
}

String relationshipLabel(BuildContext context, String? value) => context.tr(switch (value) {
  'SPOUSE' => 'Spouse',
  'SON' => 'Son',
  'DAUGHTER' => 'Daughter',
  'GRANDCHILD' => 'Grandchild',
  'SIBLING' => 'Sibling',
  'PARENT' => 'Parent',
  'PARENT_IN_LAW' => 'Parent-in-law',
  'CHILD_IN_LAW' => 'Son- or daughter-in-law',
  'NIECE' => 'Niece',
  'NEPHEW' => 'Nephew',
  'IN_LAW' => 'In-law (unspecified)',
  'OTHER_RELATIVE' => 'Other relative',
  'CAREGIVER' => 'Caregiver',
  'NEIGHBOR' => 'Neighbor',
  _ => 'Other',
});

/// Relationships accepted on new registrations (same list as the server).
/// The first group is within the 2nd degree; the rest are allowed but flagged.
const relationshipChoices = [
  'SPOUSE',
  'SON',
  'DAUGHTER',
  'GRANDCHILD',
  'SIBLING',
  'PARENT',
  'PARENT_IN_LAW',
  'CHILD_IN_LAW',
  'NIECE',
  'NEPHEW',
  'OTHER_RELATIVE',
  'CAREGIVER',
  'NEIGHBOR',
  'OTHER',
];

const _secondDegree = {
  'SPOUSE',
  'SON',
  'DAUGHTER',
  'GRANDCHILD',
  'SIBLING',
  'PARENT',
  'PARENT_IN_LAW',
  'CHILD_IN_LAW',
};

/// Whether a relationship is within the 2nd degree (others need staff judgement
/// and a barangay caretaker certificate).
bool isSecondDegree(String? relationship) => _secondDegree.contains(relationship);

/// Amber "staff decide" pill for relationships outside the 2nd degree.
Widget relationshipFlag(BuildContext context) => Tooltip(
  message: context.tr('Not within the 2nd degree: staff decide. A barangay caretaker certificate is required.'),
  child: Pill(
    context.tr('Staff decide'),
    background: PsbcColors.warningBg,
    foreground: PsbcColors.warning,
    icon: Icons.warning_amber_rounded,
  ),
);

/// App / Walk-in source chip.
Widget sourceChip(BuildContext context, String source) => source == 'APP'
    ? Pill(
        context.tr('App'),
        background: PsbcColors.info,
        foreground: PsbcColors.infoInk,
        icon: Icons.phone_android_rounded,
      )
    : Pill(
        context.tr('Walk-in'),
        background: PsbcColors.neutralBg,
        foreground: PsbcColors.neutralInk,
        icon: Icons.storefront_outlined,
      );

/// Online request status pill (For review / Incomplete / Verified / Denied).
Widget requestStatusPill(BuildContext context, String status) => switch (status) {
  'FOR_REVIEW' => Pill(
    context.tr('Request: For review'),
    background: PsbcColors.warningBg,
    foreground: PsbcColors.warning,
  ),
  'INCOMPLETE' => Pill(
    context.tr('Request: Incomplete'),
    background: PsbcColors.dangerBg,
    foreground: PsbcColors.danger,
  ),
  'VERIFIED' => Pill(
    context.tr('Request: Verified'),
    background: PsbcColors.successBg,
    foreground: PsbcColors.success,
  ),
  _ => Pill(context.tr('Request: Denied'), background: PsbcColors.neutralBg, foreground: PsbcColors.neutralInk),
};

String conditionLabel(BuildContext context, String? value) => context.tr(switch (value) {
  'BEDRIDDEN' => 'Bedridden',
  'SEVERELY_ILL' => 'Severely ill',
  'MOBILITY_IMPAIRED' => 'Mobility impaired',
  _ => 'Other condition',
});

/// Renders a Riverpod [AsyncValue]: loading / error (with retry) / empty / data.
/// While a provider reloads after `refreshData()`, the previous data stays visible.
class AsyncValueView<T> extends StatelessWidget {
  const AsyncValueView({
    super.key,
    required this.value,
    required this.builder,
    this.onRetry,
    this.isEmpty,
    this.empty,
    this.loading,
    this.compact = false,
  });
  final AsyncValue<T> value;
  final Widget Function(BuildContext context, T data) builder;
  final VoidCallback? onRetry;
  final bool Function(T data)? isEmpty;
  final Widget? empty;
  final Widget? loading;
  final bool compact;

  @override
  Widget build(BuildContext context) => value.when(
    loading: () => loading ?? const LoadingRows(),
    error: (error, _) => ErrorState(compact: compact, message: errorText(error), onRetry: onRetry),
    data: (data) => (isEmpty?.call(data) ?? false) ? (empty ?? const SizedBox.shrink()) : builder(context, data),
  );
}
