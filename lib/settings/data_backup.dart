import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_file_dialog/flutter_file_dialog.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:line_icons/line_icons.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../service/opml_build.dart';
import '../state/podcast_group.dart';
import '../state/setting_state.dart';
import '../type/settings_backup.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';

class DataBackup extends StatefulWidget {
  const DataBackup({super.key});

  @override
  State<DataBackup> createState() => _DataBackupState();
}

class _DataBackupState extends State<DataBackup> {
  Widget _sectionHeader(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
    child: Text(
      title,
      style: context.textTheme.titleSmall?.copyWith(color: context.accentColor),
    ),
  );

  ButtonStyle _actionButtonStyle(Color color) => OutlinedButton.styleFrom(
    foregroundColor: color,
    side: BorderSide(color: color.withValues(alpha: 0.6)),
    shape: const StadiumBorder(),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final saveColor = context.accentColor;
    final shareColor = context.secondary;
    final importColor = context.error;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          title: Text(s.settingsBackup),
          leading: CustomBackButton(),
          backgroundColor: context.background,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sectionHeader(context, s.subscribe),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: Text(
                    s.subscribeExportDes,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        style: _actionButtonStyle(saveColor),
                        icon: const Icon(LineIcons.save, size: 18),
                        label: Text(s.save),
                        onPressed: () async {
                          final file = await _exportOpml(context);
                          await _saveFile(file);
                        },
                      ),
                      OutlinedButton.icon(
                        style: _actionButtonStyle(shareColor),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: Text(s.share),
                        onPressed: () async {
                          final file = await _exportOpml(context);
                          await _shareFile(file);
                        },
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                _sectionHeader(context, s.settings),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: Text(
                    s.settingsExportDes,
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: context.onSurfaceVariant,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        style: _actionButtonStyle(saveColor),
                        icon: const Icon(LineIcons.save, size: 18),
                        label: Text(s.save),
                        onPressed: () async {
                          final file = await _exportSetting(context);
                          await _saveFile(file);
                        },
                      ),
                      OutlinedButton.icon(
                        style: _actionButtonStyle(shareColor),
                        icon: const Icon(Icons.share_rounded, size: 18),
                        label: Text(s.share),
                        onPressed: () async {
                          final file = await _exportSetting(context);
                          await _shareFile(file);
                        },
                      ),
                      OutlinedButton.icon(
                        style: _actionButtonStyle(importColor),
                        icon: const Icon(LineIcons.paperclip, size: 18),
                        label: Text(s.import),
                        onPressed: () => _getFilePath(context),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<File> _exportOpml(BuildContext context) async {
    final groups = context.read<GroupList>().groups;
    final opml = PodcastsBackup(groups).omplBuilder();
    final tempdir = await getTemporaryDirectory();
    final now = DateTime.now();
    final datePlus =
        '${now.year}${now.month}${now.day}${now.second}';
    final file = File(path.join(tempdir.path, 'tsacdop_opml_$datePlus.xml'));
    await file.writeAsString(opml.toXmlString());
    return file;
  }

  Future<void> _saveFile(File file) async {
    final params = SaveFileDialogParams(sourceFilePath: file.path);
    await FlutterFileDialog.saveFile(params: params);
  }

  Future<void> _shareFile(File file) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/plain')],
        fileNameOverrides: [file.path.split('/').last],
      ),
    );
  }

  Future<File> _exportSetting(BuildContext context) async {
    final settings = context.read<SettingState>();
    final settingsBack = await settings.backup();
    final json = settingsBack.toJson();
    final tempdir = await getTemporaryDirectory();
    final now = DateTime.now();
    final datePlus =
        '${now.year}${now.month}${now.day}${now.second}';
    final file = File(
      path.join(tempdir.path, 'tsacdop_settings_$datePlus.json'),
    );
    await file.writeAsString(jsonEncode(json));
    return file;
  }

  Future<void> _importSetting(String filePath, BuildContext context) async {
    final s = context.s;
    final settings = context.read<SettingState>();
    final file = File(filePath);
    try {
      final json = file.readAsStringSync();
      final backup = SettingsBackup.fromJson(jsonDecode(json));
      await settings.restore(backup);
      Fluttertoast.showToast(
        msg: s.toastImportSettingsSuccess,
        gravity: ToastGravity.BOTTOM,
      );
    } catch (e) {
      developer.log(e.toString(), name: 'Import settings');
      Fluttertoast.showToast(
        msg: s.toastFileError,
        gravity: ToastGravity.BOTTOM,
      );
    }
  }

  Future<void> _getFilePath(BuildContext context) async {
    final s = context.s;
    try {
      final pickedFiles = await FilePicker.pickFiles(type: FileType.any);
      if (pickedFiles.isEmpty) {
        return;
      }
      Fluttertoast.showToast(
        msg: s.toastReadFile,
        gravity: ToastGravity.BOTTOM,
      );
      final filePath = pickedFiles.first.path;
      if (filePath != null && context.mounted) {
        await _importSetting(filePath, context);
      }
    } on PlatformException catch (e) {
      developer.log(e.toString(), name: 'Get file path');
    }
  }
}
