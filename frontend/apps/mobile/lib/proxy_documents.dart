// OSCA's 8 requirements for a bedridden senior's representative, and the
// screens that send them as photos or files from the phone.

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:psbc_api/psbc_api.dart';
import 'package:psbc_ui/psbc_ui.dart';

import 'providers.dart';

/// One of OSCA's requirements. [key] matches the server's document key.
typedef Requirement = ({String key, String title, String text, bool required});

/// The official requirements (Bedridden Representative), in OSCA's order.
/// The Cebuano text is OSCA's own wording.
const List<Requirement> requirements = [
  (
    key: 'doc_med',
    title: 'Medical Certificate or Clinical Abstract',
    text:
        'Original copy from a licensed doctor (with PRC License Number) or the City Health Office, certifying that the senior citizen is bedridden and cannot travel.',
    required: true,
  ),
  (
    key: 'doc_letter',
    title: 'Authorization Letter',
    text:
        'Signed by the senior citizen, or if they can no longer sign, with a right thumbmark witnessed and signed by the Punong Barangay or the Barangay Senior Citizen President.',
    required: true,
  ),
  (
    key: 'doc_body_photo',
    title: 'Whole-body picture of the senior citizen',
    text: 'A recent photo showing the senior citizen lying down or in bed (printed on bond paper).',
    required: true,
  ),
  (
    key: 'doc_photo',
    title: 'Proof of Life picture',
    text:
        'A recent photo of the bedridden senior citizen and the representative together, holding the authorization letter and a current calendar or newspaper.',
    required: true,
  ),
  (
    key: 'doc_osca_id',
    title: "Senior citizen's OSCA ID",
    text: 'Original and 2–3 photocopies (with 3 specimen signatures or thumbmarks of the senior beside the photocopy).',
    required: true,
  ),
  (
    key: 'doc_id',
    title: "Representative's government-issued valid ID",
    text: 'Original and 2–3 photocopies (with 3 specimen signatures of the representative beside the photocopy).',
    required: true,
  ),
  (
    key: 'doc_relationship',
    title: 'Proof of Relationship',
    text:
        'Photocopy of the PSA Birth Certificate (if child or grandchild) or Marriage Certificate (if spouse) to prove that the representative is a relative.',
    required: true,
  ),
  (
    key: 'doc_barangay',
    title: 'Barangay Certification (if required)',
    text: 'A certification from the barangay that the senior is a resident and is truly bedridden in that place.',
    required: false,
  ),
];

/// Largest file the server accepts.
const maxUploadBytes = 5 * 1024 * 1024;

/// At most this many files per requirement (rejected ones not counted).
const maxFilesPerRequirement = 3;

/// A photo or file chosen on the phone, not sent yet.
class PickedDoc {
  const PickedDoc(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
}

/// Takes photos and picks files. Replaced in tests.
class DocumentPicker {
  const DocumentPicker();

  /// Opens the camera. Photos are shrunk so they upload quickly.
  Future<PickedDoc?> takePhoto() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1800,
      maxHeight: 1800,
      imageQuality: 75,
    );
    if (photo == null) return null;
    return PickedDoc(photo.name, await photo.readAsBytes());
  }

  /// Opens the phone's files: photos, PDF or Word documents.
  Future<PickedDoc?> chooseFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf', 'doc', 'docx'],
      compressionQuality: 75,
    );
    if (file == null) return null;
    return PickedDoc(file.name, await file.xFile.readAsBytes());
  }
}

final documentPickerProvider = Provider<DocumentPicker>((ref) => const DocumentPicker());

String fileSizeText(int bytes) =>
    bytes >= 1024 * 1024 ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB' : '${(bytes / 1024).ceil()} KB';

/// Required requirements with nothing chosen and nothing usable sent yet.
Set<String> missingRequirements(Map<String, List<PickedDoc>> picked, List<ProxyFile> sent) => {
  for (final r in requirements)
    if (r.required &&
        (picked[r.key] ?? const []).isEmpty &&
        !sent.any((f) => f.docKey == r.key && f.review != 'REJECTED'))
      r.key,
};

/// Sends every chosen file, one at a time. A sent file is removed from
/// [picked], so trying again only sends the rest. Throws on the first failure.
Future<void> uploadPicked(
  WidgetRef ref,
  SeniorLogin login,
  Map<String, List<PickedDoc>> picked, {
  void Function(int done, int total)? onProgress,
}) async {
  final total = picked.values.fold<int>(0, (n, list) => n + list.length);
  var done = 0;
  onProgress?.call(done, total);
  for (final r in requirements) {
    final list = picked[r.key];
    while (list != null && list.isNotEmpty) {
      final doc = list.first;
      await ref
          .read(lookupApiProvider)
          .uploadProxyFile(
            oscaId: login.oscaId,
            birthDate: login.birthDate,
            docKey: r.key,
            fileName: doc.name,
            bytes: doc.bytes,
          );
      list.removeAt(0);
      done++;
      onProgress?.call(done, total);
    }
  }
}

// ---------------------------------------------------------------- the list

/// The numbered list of requirements, with OSCA's description of each.
/// With [bring], it says what to bring to the office (originals and copies).
class RequirementsList extends StatelessWidget {
  const RequirementsList({super.key, this.bring = false});
  final bool bring;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in requirements.indexed)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: PsbcColors.cream, borderRadius: BorderRadius.circular(PsbcRadii.md)),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: PsbcColors.primary,
                  child: Text(
                    '${i + 1}',
                    style: t.titleSmall!.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.tr(r.title), style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk)),
                      const SizedBox(height: 2),
                      Text(context.tr(r.text), style: t.bodyLarge),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (bring)
          InfoNotice(
            large: true,
            icon: Icons.inventory_2_outlined,
            title: context.tr('Bring the originals'),
            message: context.tr(
              'The photos you sent were only for checking. Your representative must bring the original documents and photocopies to the OSCA office.',
            ),
          ),
      ],
    );
  }
}

/// The pop-up with OSCA's official requirements.
Future<void> showRequirementsDialog(BuildContext context, {bool bring = false}) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.tr(bring ? 'Bring these to the OSCA office' : 'Official requirements (Bedridden Representative)'),
              style: Theme.of(context).textTheme.titleLarge!.copyWith(color: PsbcColors.primaryInk),
            ),
            const SizedBox(height: 12),
            Flexible(child: SingleChildScrollView(child: RequirementsList(bring: bring))),
            const SizedBox(height: 12),
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('OK, I understand'))),
          ],
        ),
      ),
    ),
  ),
);

// ---------------------------------------------------------------- the editor

/// One card per requirement: what OSCA asks for, what was already sent (with
/// OSCA's review), what is chosen now, and buttons to take a photo or choose a file.
class DocumentsEditor extends ConsumerWidget {
  const DocumentsEditor({
    super.key,
    required this.picked,
    required this.onChanged,
    this.sent = const [],
    this.missing = const {},
    this.enabled = true,
  });

  /// Files chosen on the phone, by requirement key (changed in place).
  final Map<String, List<PickedDoc>> picked;
  final VoidCallback onChanged;

  /// Files already sent to OSCA.
  final List<ProxyFile> sent;

  /// Requirements to highlight as still needed.
  final Set<String> missing;
  final bool enabled;

  Future<void> _add(BuildContext context, WidgetRef ref, String key, bool camera) async {
    final messenger = ScaffoldMessenger.of(context);
    final tooLarge = context.tr('This file is too large. The limit is 5 MB.');
    final failed = context.tr('The photo or file could not be opened. Please try again.');
    try {
      final picker = ref.read(documentPickerProvider);
      final doc = camera ? await picker.takePhoto() : await picker.chooseFile();
      if (doc == null) return;
      if (doc.bytes.length > maxUploadBytes) {
        messenger.showSnackBar(SnackBar(content: Text(tooLarge)));
        return;
      }
      (picked[key] ??= []).add(doc);
      onChanged();
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in requirements.indexed)
          Builder(
            builder: (context) {
              final chosen = picked[r.key] ?? const <PickedDoc>[];
              final already = sent.where((f) => f.docKey == r.key).toList();
              final count = chosen.length + already.where((f) => f.review != 'REJECTED').length;
              final needed = missing.contains(r.key);
              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: PsbcColors.surface,
                  borderRadius: BorderRadius.circular(PsbcRadii.lg),
                  border: Border.all(color: needed ? PsbcColors.danger : PsbcColors.border, width: needed ? 2 : 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${i + 1}. ${context.tr(r.title)}',
                      style: t.titleMedium!.copyWith(color: PsbcColors.primaryInk),
                    ),
                    const SizedBox(height: 4),
                    Text(context.tr(r.text), style: t.bodyLarge!.copyWith(color: PsbcColors.textMuted)),
                    if (!r.required)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          context.tr('Only if OSCA asks for it.'),
                          style: t.bodyMedium!.copyWith(fontStyle: FontStyle.italic),
                        ),
                      ),
                    for (final f in already) _SentFileRow(file: f),
                    for (final (j, doc) in chosen.indexed)
                      _FileRow(
                        icon: Icons.check_circle_rounded,
                        color: PsbcColors.success,
                        title: doc.name,
                        subtitle: '${fileSizeText(doc.bytes.length)} · ${context.tr('Ready to send')}',
                        onRemove: enabled
                            ? () {
                                chosen.removeAt(j);
                                onChanged();
                              }
                            : null,
                      ),
                    if (needed)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          context.tr('Please add this document.'),
                          style: t.bodyLarge!.copyWith(color: PsbcColors.danger, fontWeight: FontWeight.w700),
                        ),
                      ),
                    if (enabled && count < maxFilesPerRequirement) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _add(context, ref, r.key, true),
                            icon: const Icon(Icons.photo_camera_outlined, size: 24),
                            label: Text(context.tr('Take photo')),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _add(context, ref, r.key, false),
                            icon: const Icon(Icons.attach_file_rounded, size: 24),
                            label: Text(context.tr('Choose file')),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.icon, required this.color, required this.title, required this.subtitle, this.onRemove});
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.bodyLarge, overflow: TextOverflow.ellipsis),
                Text(subtitle, style: t.bodyMedium!.copyWith(color: PsbcColors.textMuted)),
              ],
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: context.tr('Remove'),
              iconSize: 28,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded, color: PsbcColors.danger),
            ),
        ],
      ),
    );
  }
}

/// A file already sent, with OSCA's review.
class _SentFileRow extends StatelessWidget {
  const _SentFileRow({required this.file});
  final ProxyFile file;

  @override
  Widget build(BuildContext context) {
    final (label, color, icon) = switch (file.review) {
      'ACCEPTED' => ('Accepted by OSCA', PsbcColors.success, Icons.verified_rounded),
      'REJECTED' => ('Not accepted: please send a new one', PsbcColors.danger, Icons.error_outline_rounded),
      _ => ('Sent: waiting for OSCA', PsbcColors.blueInk, Icons.hourglass_top_rounded),
    };
    return _FileRow(
      icon: icon,
      color: color,
      title: file.fileName,
      subtitle: [context.tr(label), if (file.reviewNote.isNotEmpty) file.reviewNote].join(' · '),
    );
  }
}

/// Status of each requirement, for the status screen.
class SentDocumentsSummary extends StatelessWidget {
  const SentDocumentsSummary({super.key, required this.files});
  final List<ProxyFile> files;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in requirements.indexed)
          Builder(
            builder: (context) {
              final mine = files.where((f) => f.docKey == r.key).toList();
              final (label, color, icon) = mine.any((f) => f.review == 'ACCEPTED')
                  ? ('Accepted by OSCA', PsbcColors.success, Icons.verified_rounded)
                  : mine.any((f) => f.review == 'UPLOADED')
                  ? ('Sent: waiting for OSCA', PsbcColors.blueInk, Icons.hourglass_top_rounded)
                  : mine.isNotEmpty
                  ? ('Not accepted: please send a new one', PsbcColors.danger, Icons.error_outline_rounded)
                  : r.required
                  ? ('Not sent yet', PsbcColors.warning, Icons.radio_button_unchecked)
                  : ('Only if OSCA asks for it.', PsbcColors.textMuted, Icons.remove_circle_outline);
              final notes = [
                for (final f in mine)
                  if (f.review == 'REJECTED' && f.reviewNote.isNotEmpty) f.reviewNote,
              ];
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(icon, color: color, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${i + 1}. ${context.tr(r.title)}', style: t.titleSmall),
                          Text(context.tr(label), style: t.bodyLarge!.copyWith(color: color)),
                          for (final n in notes) Text(n, style: t.bodyLarge),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- add later

/// Sends more documents to a request that is being reviewed or waits for a fix.
class ProxyAddDocumentsScreen extends ConsumerStatefulWidget {
  const ProxyAddDocumentsScreen({super.key, required this.login, required this.sent});
  final SeniorLogin login;
  final List<ProxyFile> sent;

  @override
  ConsumerState<ProxyAddDocumentsScreen> createState() => _ProxyAddDocumentsScreenState();
}

class _ProxyAddDocumentsScreenState extends ConsumerState<ProxyAddDocumentsScreen> {
  final Map<String, List<PickedDoc>> _picked = {};
  bool _sending = false;
  String? _progress;
  String? _error;

  int get _count => _picked.values.fold(0, (n, l) => n + l.length);

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await uploadPicked(
        ref,
        widget.login,
        _picked,
        onProgress: (done, total) => setState(
          () => _progress = context.tr('Sending {done} of {total}…', {'done': done + 1, 'total': total}),
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('Your documents were sent.'))));
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _progress = null;
        _error = e.isNetwork
            ? 'No internet connection. Please check your mobile data or Wi-Fi and try again.'
            : (e.message.isEmpty ? 'Something went wrong. Please try again.' : e.message);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Send documents'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
          children: [
            Text(context.tr('Take a clear photo of each document, or choose a PDF or Word file.'), style: t.bodyLarge),
            const SizedBox(height: 14),
            DocumentsEditor(
              picked: _picked,
              sent: widget.sent,
              enabled: !_sending,
              onChanged: () => setState(() {}),
            ),
            if (_error != null) ...[
              InfoNotice(
                large: true,
                icon: Icons.error_outline,
                title: context.tr(_error!),
                background: PsbcColors.dangerBg,
                foreground: PsbcColors.danger,
              ),
              const SizedBox(height: 12),
            ],
            FilledButton.icon(
              onPressed: _sending || _count == 0 ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white),
                    )
                  : const Icon(Icons.cloud_upload_outlined, size: 26),
              label: Text(_progress ?? context.tr('Send {n} file(s)', {'n': _count})),
            ),
          ],
        ),
      ),
    );
  }
}
