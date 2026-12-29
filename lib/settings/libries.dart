import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';
import 'licenses.dart' as licenses;

class Libries extends StatelessWidget {
  const Libries({super.key});

  Widget _sectionHeader(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Text(
      title,
      style: context.textTheme.titleSmall?.copyWith(color: context.accentColor),
    ),
  );

  Widget _libraryTile(BuildContext context, licenses.Libries entry) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
    onTap: () => entry.link.launchUrl,
    title: Text(entry.name),
    subtitle: Text(entry.license),
    trailing: Icon(
      Icons.open_in_new_rounded,
      size: 16,
      color: context.onSurfaceVariant,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(context.s.settingsLibraries),
          leading: CustomBackButton(),
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: context.background,
        ),
        body: SafeArea(
          top: false,
          child: Scrollbar(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  _sectionHeader(context, 'Google'),
                  for (final entry in licenses.google)
                    _libraryTile(context, entry),
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Divider(height: 1),
                  ),
                  _sectionHeader(context, context.s.fonts),
                  for (final entry in licenses.fonts)
                    _libraryTile(context, entry),
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Divider(height: 1),
                  ),
                  _sectionHeader(context, context.s.plugins),
                  for (final entry in licenses.plugins)
                    _libraryTile(context, entry),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
