import 'package:flutter/widgets.dart';

import 'translations.dart';

/// Languages offered by the ENG switcher.
enum AppLanguage {
  en('ENG', 'English'),
  ceb('CEB', 'Bisaya'),
  fil('FIL', 'Filipino');

  const AppLanguage(this.code, this.label);
  final String code;
  final String label;

  static AppLanguage fromCode(String? code) =>
      AppLanguage.values.firstWhere((l) => l.code == code, orElse: () => AppLanguage.en);
}

/// Provides the selected language to the widget tree. The apps keep the
/// language in their own state (Riverpod) and pass the current value here,
/// so this design package stays independent of any state library.
class PsbcLocale extends InheritedWidget {
  const PsbcLocale({super.key, required this.language, required super.child});

  final AppLanguage language;

  static AppLanguage of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PsbcLocale>()?.language ?? AppLanguage.en;

  @override
  bool updateShouldNotify(PsbcLocale oldWidget) => oldWidget.language != language;
}

/// Translates [english] into the selected language. The English text is the
/// key, so untranslated strings fall back to English. Use {name} placeholders.
String translate(AppLanguage language, String english, [Map<String, Object?> args = const {}]) {
  var text = language == AppLanguage.en ? english : (translations[english]?[language] ?? english);
  args.forEach((key, value) => text = text.replaceAll('{$key}', '${value ?? ''}'));
  return text;
}

extension PsbcTranslate on BuildContext {
  AppLanguage get language => PsbcLocale.of(this);

  /// `context.tr('Check my record')`
  String tr(String english, [Map<String, Object?> args = const {}]) => translate(language, english, args);
}
