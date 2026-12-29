import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:line_icons/line_icons.dart';

import '../intro_slider/app_intro.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import '../widgets/feature_discovery.dart';
import '../widgets/general_dialog.dart';
import 'data_backup.dart';
import 'history.dart';
import 'languages.dart';
import 'layouts.dart';
import 'libries.dart';
import 'play_setting.dart';
import 'storage.dart';
import 'syncing.dart';
import 'theme.dart';

class Settings extends StatefulWidget {
  const Settings({super.key});

  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  Widget _sectionHeader(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(72, 20, 20, 8),
    child: Text(
      title,
      style: context.textTheme.titleSmall?.copyWith(color: context.accentColor),
    ),
  );

  Widget _iconBadge(
    BuildContext context,
    IconData icon, {
    required Color lightColor,
    required Color darkColor,
  }) {
    final isDark = context.brightness == Brightness.dark;
    final color = isDark ? darkColor : lightColor;
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: 20, color: color),
    );
  }

  Widget _feedbackItem(IconData icon, String name, String url) => ListTile(
    onTap: () {
      url.launchUrl;
      Navigator.pop(context);
    },
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    dense: true,
    title: Row(
      children: [
        Icon(icon, size: 20, color: context.onSurfaceVariant),
        const SizedBox(width: 16),
        Expanded(
          child: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settings),
          leading: CustomBackButton(),
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: context.background,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _sectionHeader(context, s.settingsPrefrence),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => ThemeSetting()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.adjust,
                    lightColor: context.accentColor,
                    darkColor: context.accentColor,
                  ),
                  title: Text(s.settingsAppearance),
                  subtitle: Text(s.settingsAppearanceDes),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => LayoutSetting()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.stopCircle,
                    lightColor: Colors.blue.shade700,
                    darkColor: Colors.blue.shade300,
                  ),
                  title: Text(s.settingsLayout),
                  subtitle: Text(s.settingsLayoutDes),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => PlaySetting()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.playCircle,
                    lightColor: Colors.red.shade600,
                    darkColor: Colors.red.shade300,
                  ),
                  title: Text(s.play),
                  subtitle: Text(s.settingsPlayDes),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => SyncingSetting()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.alternateCloudDownload,
                    lightColor: Colors.amber.shade800,
                    darkColor: Colors.amber.shade300,
                  ),
                  title: Text(s.settingsSyncing),
                  subtitle: Text(s.settingsSyncingDes),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => StorageSetting()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.save,
                    lightColor: Colors.green.shade700,
                    darkColor: Colors.green.shade300,
                  ),
                  title: Text(s.settingStorage),
                  subtitle: Text(s.settingsStorageDes),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => PlayedHistory()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    Icons.update,
                    lightColor: Colors.indigo.shade600,
                    darkColor: Colors.indigo.shade300,
                  ),
                  title: Text(s.settingsHistory),
                  subtitle: Text(s.settingsHistoryDes),
                ),
                ListTile(
                  onTap: () => generalSheet(
                    context,
                    title: s.settingsLanguages,
                    child: LanguagesSetting(),
                  ).then((_) {
                    if (mounted) setState(() {});
                  }),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.language,
                    lightColor: Colors.purple.shade600,
                    darkColor: Colors.purple.shade300,
                  ),
                  title: Text(s.settingsLanguages),
                  subtitle: Text(s.settingsLanguagesDes),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => DataBackup()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.codeFile,
                    lightColor: Colors.teal.shade700,
                    darkColor: Colors.teal.shade300,
                  ),
                  title: Text(s.settingsBackup),
                  subtitle: Text(s.settingsBackupDes),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Divider(height: 1),
                ),
                _sectionHeader(context, s.settingsInfo),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => Libries()),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.bookOpen,
                    lightColor: Colors.deepPurple.shade600,
                    darkColor: Colors.deepPurple.shade300,
                  ),
                  title: Text(s.settingsLibraries),
                  subtitle: Text(s.settingsLibrariesDes),
                ),
                ListTile(
                  onTap: () => generalSheet(
                    context,
                    title: s.settingsFeedback,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _feedbackItem(
                            LineIcons.github,
                            s.feedbackGithub,
                            'https://github.com/stonega/tsacdop/issues',
                          ),
                          _feedbackItem(
                            LineIcons.telegram,
                            s.feedbackTelegram,
                            'https://t.me/joinchat/Bk3LkRpTHy40QYC78PK7Qg',
                          ),
                          _feedbackItem(
                            LineIcons.envelopeOpenText,
                            s.feedbackEmail,
                            'mailto:tsacdop.app@gmail.com?subject=Tsacdop Feedback',
                          ),
                        ],
                      ),
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.bug,
                    lightColor: Colors.pink.shade600,
                    darkColor: Colors.pink.shade300,
                  ),
                  title: Text(s.settingsFeedback),
                  subtitle: Text(s.settingsFeedbackDes),
                ),
                ListTile(
                  onTap: () {
                    FeatureDiscovery.clearPreferences(context, <String>{
                      addFeature,
                      menuFeature,
                      playlistFeature,
                      groupsFeature,
                      addGroupFeature,
                      configureGroup,
                      configurePodcast,
                      podcastFeature,
                    });
                    Fluttertoast.showToast(
                      msg: s.toastDiscovery,
                      gravity: ToastGravity.BOTTOM,
                    );
                  },
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.capsules,
                    lightColor: Colors.orange.shade700,
                    darkColor: Colors.orange.shade300,
                  ),
                  title: Text(s.settingsDiscovery),
                ),
                ListTile(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => SlideIntro(goto: Goto.settings),
                    ),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 2,
                  ),
                  horizontalTitleGap: 16,
                  leading: _iconBadge(
                    context,
                    LineIcons.columns,
                    lightColor: Colors.blueGrey.shade600,
                    darkColor: Colors.blueGrey.shade300,
                  ),
                  title: Text(s.settingsAppIntro),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
