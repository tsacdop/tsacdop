import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:line_icons/line_icons.dart';

import '../util/app_info.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';

class AboutApp extends StatefulWidget {
  const AboutApp({super.key});

  @override
  State<AboutApp> createState() => _AboutAppState();
}

class _AboutAppState extends State<AboutApp> {
  late final Future<String> _version = AppInfo.version;
  final List<OverlayEntry> _activeOverlays = [];

  @override
  void dispose() {
    for (final entry in _activeOverlays) {
      if (entry.mounted) {
        entry.remove();
      }
    }
    _activeOverlays.clear();
    super.dispose();
  }

  OverlayEntry _createOverlayEntry(TapDownDetails detail) {
    final offset = detail.globalPosition;
    return OverlayEntry(
      builder: (_) => Positioned(
        left: offset.dx - 5,
        top: offset.dy - 120,
        child: IgnorePointer(
          child: Container(
            width: 20,
            height: 120,
            color: Colors.transparent,
            alignment: Alignment.topCenter,
            child: const HeartSet(height: 120, width: 20),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final isDark = context.brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          backgroundColor: context.background,
          title: Text(s.homeToprightMenuAbout),
          scrolledUnderElevation: 1,
          leading: const CustomBackButton(),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            scrollDirection: Axis.vertical,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 20.0,
                vertical: 16.0,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Image(
                          image: AssetImage('assets/logo.png'),
                          height: 80,
                        ),
                        const SizedBox(height: 8),
                        FutureBuilder<String>(
                          future: _version,
                          builder: (context, snapshot) => Text(
                            s.version(snapshot.data ?? ''),
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: context.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
                    child: Text(
                      'Tsacdop is a podcast player built with flutter, a clean, simply beautiful and friendly app.',
                      textAlign: TextAlign.center,
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: context.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton(
                        onPressed: () =>
                            'https://tsacdop.stonegate.me/#/privacy'.launchUrl,
                        style: TextButton.styleFrom(
                          foregroundColor: context.accentColor,
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text(s.privacyPolicy),
                      ),
                      Container(
                        height: 4,
                        width: 4,
                        decoration: BoxDecoration(
                          color: context.accentColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            'https://tsacdop.stonegate.me/#/changelog'
                                .launchUrl,
                        style: TextButton.styleFrom(
                          foregroundColor: context.accentColor,
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: Text(s.changelog),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Material(
                    color: context.primaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: context.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _listItem(
                          context,
                          'Twitter @tsacdop',
                          LineIcons.twitter,
                          'https://twitter.com/tsacdop',
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          color: context.outlineVariant.withValues(alpha: 0.4),
                        ),
                        _listItem(
                          context,
                          'GitHub',
                          LineIcons.alternateGithub,
                          'https://github.com/stonega/tsacdop',
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          color: context.outlineVariant.withValues(alpha: 0.4),
                        ),
                        _listItem(
                          context,
                          'Telegram',
                          LineIcons.telegram,
                          'https://t.me/joinchat/Bk3LkRpTHy40QYC78PK7Qg',
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          color: context.outlineVariant.withValues(alpha: 0.4),
                        ),
                        _listItem(
                          context,
                          'Reddit',
                          LineIcons.redditLogo,
                          'https://www.reddit.com/r/Tsacdop',
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Center(
                    child: ElevatedButton(
                      onPressed: () =>
                          'https://www.buymeacoffee.com/stonegate'.launchUrl,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFDD00),
                        foregroundColor: const Color(0xFF1C1917),
                        elevation: 0,
                        enableFeedback: true,
                        minimumSize: const Size(180, 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: const <Widget>[
                          Flexible(
                            child: Text(
                              'Buy Me A Coffee',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1C1917),
                              ),
                            ),
                          ),
                          SizedBox(width: 10),
                          Image(
                            image: AssetImage('assets/buymeacoffee.png'),
                            height: 20,
                            fit: BoxFit.fitHeight,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 10),
                        child: Row(
                          children: [
                            Text(
                              s.translators,
                              style: context.textTheme.titleSmall?.copyWith(
                                color: context.accentColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.favorite,
                              color: context.error,
                              size: 16,
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: context.primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: context.outlineVariant.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            _translatorInfo(context, name: 'Atrate'),
                            Divider(
                              height: 1,
                              thickness: 0.5,
                              color: context.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            _translatorInfo(context, name: 'ppp', flag: 'fr'),
                            Divider(
                              height: 1,
                              thickness: 0.5,
                              color: context.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            _translatorInfo(
                              context,
                              name: 'Joel Israel',
                              flag: 'mx',
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.5,
                              color: context.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            _translatorInfo(
                              context,
                              name: 'Bruno Pinheiro',
                              flag: 'pt',
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.5,
                              color: context.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            _translatorInfo(
                              context,
                              name: 'Edoardo Maria Elidoro',
                              flag: 'it',
                            ),
                            Divider(
                              height: 1,
                              thickness: 0.5,
                              color: context.outlineVariant.withValues(
                                alpha: 0.4,
                              ),
                            ),
                            _translatorInfo(
                              context,
                              name: 'Murat T. Akyuz',
                              flag: 'tr',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Container(
                    constraints: const BoxConstraints(minHeight: 50),
                    alignment: Alignment.center,
                    child: GestureDetector(
                      onTapDown: (detail) async {
                        final overlayEntry = _createOverlayEntry(detail);
                        _activeOverlays.add(overlayEntry);
                        Overlay.of(context).insert(overlayEntry);
                        await Future.delayed(const Duration(seconds: 2));
                        if (overlayEntry.mounted) {
                          overlayEntry.remove();
                        }
                        _activeOverlays.remove(overlayEntry);
                      },
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Image.asset(
                            'assets/text.png',
                            height: 25,
                            color: isDark ? context.onSurfaceVariant : null,
                            colorBlendMode: isDark ? BlendMode.srcIn : null,
                          ),
                          const SizedBox(width: 10),
                          Icon(
                            Icons.favorite,
                            color: context.accentColor,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const FlutterLogo(size: 18),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _listItem(
    BuildContext context,
    String text,
    IconData icons,
    String url,
  ) => InkWell(
    borderRadius: BorderRadius.circular(12),
    onTap: () => url.launchUrl,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48.0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        child: Row(
          children: <Widget>[
            Icon(icons, color: context.accentColor, size: 22),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(
              Icons.open_in_new,
              size: 16,
              color: context.onSurfaceVariant,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _translatorInfo(
    BuildContext context, {
    required String name,
    String? flag,
  }) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 48.0),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        children: <Widget>[
          Icon(LineIcons.user, color: context.accentColor, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (flag != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image(
                image: AssetImage('assets/$flag.png'),
                height: 20,
                width: 30,
                fit: BoxFit.cover,
              ),
            ),
        ],
      ),
    ),
  );
}
