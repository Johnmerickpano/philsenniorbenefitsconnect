import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import '../providers.dart';
import '../ui.dart';

/// What happened, as offered to staff (keys match the API).
const securityCategories = [
  ('SUSPICIOUS_LOGIN', 'Suspicious sign-in or someone used my account'),
  ('WRONG_DATA_CHANGE', 'A record was changed and I did not do it'),
  ('DATA_LEAK', 'Personal data may have been shared or exposed'),
  ('PHISHING', 'Suspicious message asking for my password'),
  ('LOST_DEVICE', 'Lost or stolen office device'),
  ('OTHER', 'Other security concern'),
];

/// Opens the "Report a security concern" form.
Future<void> showSecurityReportDialog(BuildContext context) =>
    showDialog(context: context, builder: (_) => const SecurityReportDialog());

class SecurityReportDialog extends ConsumerStatefulWidget {
  const SecurityReportDialog({super.key});

  @override
  ConsumerState<SecurityReportDialog> createState() => _SecurityReportDialogState();
}

class _SecurityReportDialogState extends ConsumerState<SecurityReportDialog> {
  String? _category;
  final _description = TextEditingController();
  Map<String, String> _errors = {};
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final errors = <String, String>{
      if (_category == null) 'category': 'Choose what happened.',
      if (_description.text.trim().length < 10) 'description': 'Describe what happened (at least 10 characters).',
    };
    if (errors.isNotEmpty) {
      setState(() => _errors = errors);
      return;
    }
    try {
      await ref.read(apiProvider).reportSecurityConcern(_category!, _description.text.trim());
      ref.refreshData();
      if (!mounted) return;
      Navigator.pop(context);
      notify(
        'Report sent. An administrator will review it. If your account may be in use by someone else, change your password now.',
      );
    } on ApiException catch (e) {
      setState(() {
        _errors = e.fields;
        _error = e.fields.isEmpty ? e.message : null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => FormDialog(
    icon: Icons.report_gmailerrorred_outlined,
    title: context.tr('Report a security concern'),
    subtitle: context.tr(
      'Tell the administrators about anything that could put records or accounts at risk. Your report is recorded with your staff ID.',
    ),
    width: 520,
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('CANCEL'))),
      BusyButton(label: context.tr('Send report'), icon: Icons.send_rounded, onPressed: _send),
    ],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormSelect<String>(
          label: context.tr('What happened?'),
          required: true,
          value: _category,
          items: [for (final (key, label) in securityCategories) (key, context.tr(label))],
          error: _errors['category'],
          onChanged: (v) => setState(() => _category = v),
        ),
        const SizedBox(height: 14),
        FormText(
          label: context.tr('Describe it'),
          required: true,
          controller: _description,
          maxLines: 5,
          hint: context.tr('When did it happen, what did you see, which record or account?'),
          error: _errors['description'],
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          InfoNotice(
            icon: Icons.error_outline,
            title: _error!,
            background: PsbcColors.dangerBg,
            foreground: PsbcColors.danger,
          ),
        ],
        const SizedBox(height: 14),
        InfoNotice(
          icon: Icons.info_outline,
          title: context.tr('Urgent? Also tell an administrator in person or by phone.'),
          background: PsbcColors.info,
          foreground: PsbcColors.infoInk,
        ),
      ],
    ),
  );
}
