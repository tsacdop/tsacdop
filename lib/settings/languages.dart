import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../local_storage/key_value_storage.dart';
import '../state/setting_state.dart';
import '../util/extension_helper.dart';

class _LanguageOption {
  final String key;
  final String label;
  final Locale locale;

  const _LanguageOption({
    required this.key,
    required this.label,
    required this.locale,
  });
}

const List<_LanguageOption> _languages = [
  _LanguageOption(key: 'en', label: 'English', locale: Locale('en')),
  _LanguageOption(
    key: 'zh_Hans',
    label: '简体中文',
    locale: Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
  ),
  _LanguageOption(key: 'fr', label: 'Français', locale: Locale('fr')),
  _LanguageOption(key: 'es', label: 'Español', locale: Locale('es')),
  _LanguageOption(key: 'pt', label: 'Português', locale: Locale('pt')),
  _LanguageOption(key: 'it', label: 'Italiano', locale: Locale('it')),
  _LanguageOption(key: 'ru', label: 'Русский', locale: Locale('ru')),
  _LanguageOption(key: 'tr', label: 'Türkçe', locale: Locale('tr')),
  _LanguageOption(key: 'el', label: 'Ελληνικά', locale: Locale('el')),
];

class LanguagesSetting extends StatefulWidget {
  const LanguagesSetting({super.key});

  @override
  State<LanguagesSetting> createState() => _LanguagesSettingState();
}

class _LanguagesSettingState extends State<LanguagesSetting> {
  static const String _systemDefaultKey = '';
  late String _selectedKey;

  String _keyForLocale(Locale? locale) {
    if (locale == null) return _systemDefaultKey;
    if (locale.languageCode == 'zh') return 'zh_Hans';
    for (final lang in _languages) {
      if (lang.locale.languageCode == locale.languageCode) {
        return lang.key;
      }
    }
    return _systemDefaultKey;
  }

  @override
  void initState() {
    super.initState();
    _selectedKey = _keyForLocale(context.read<SettingState>().locale);
    _syncStoredPreference();
  }

  Future<void> _syncStoredPreference() async {
    final stored = await KeyValueStorage(localeKey).getStringList();
    if (!mounted) return;
    if (stored.isEmpty && _selectedKey != _systemDefaultKey) {
      setState(() => _selectedKey = _systemDefaultKey);
    }
  }

  Future<void> _selectKey(String? key) async {
    if (key == null) return;
    final settings = context.read<SettingState>();
    setState(() => _selectedKey = key);
    if (key == _systemDefaultKey) {
      await settings.setLocale(null);
    } else {
      final option = _languages.firstWhere((e) => e.key == key);
      await settings.setLocale(option.locale);
    }
  }

  Widget _langListTile(String label, {required String value}) => ListTile(
    title: Text(label, style: context.textTheme.bodyMedium),
    onTap: () => _selectKey(value),
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
    trailing: Radio<String>(value: value),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return RadioGroup<String>(
      groupValue: _selectedKey,
      onChanged: _selectKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _langListTile(s.systemDefault, value: _systemDefaultKey),
          for (final lang in _languages)
            _langListTile(lang.label, value: lang.key),
          const Divider(height: 1),
          ListTile(
            onTap: () =>
                'mailto:tsacdop.app@gmail.com?subject=Tsacdop localization project'
                    .launchUrl,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 6,
            ),
            dense: true,
            title: Align(
              alignment: Alignment.centerLeft,
              child: Image(
                image: Theme.of(context).brightness == Brightness.light
                    ? const AssetImage('assets/localizely_logo.png')
                    : const AssetImage('assets/localizely_logo_light.png'),
                height: 20,
              ),
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                "If you'd like to contribute to localization project, please contact me.",
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
