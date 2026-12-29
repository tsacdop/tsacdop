import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:tuple/tuple.dart';

import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../widgets/custom_widget.dart';

class SyncingSetting extends StatelessWidget {
  const SyncingSetting({super.key});

  static const _intervals = <int>[1, 2, 4, 8, 24, 48];

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final settings = Provider.of<SettingState>(context, listen: false);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: context.overlay,
      child: Scaffold(
        backgroundColor: context.background,
        appBar: AppBar(
          title: Text(s.settingsSyncing),
          leading: CustomBackButton(),
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: context.background,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 16),
            child: Selector<SettingState, Tuple2<bool?, int?>>(
              selector: (_, settings) =>
                  Tuple2(settings.autoUpdate, settings.updateInterval),
              builder: (_, data, _) {
                final isAutoSync = data.item1 ?? true;
                final interval = _intervals.contains(data.item2)
                    ? data.item2!
                    : 24;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                      child: Text(
                        s.settingsSyncing,
                        style: context.textTheme.titleSmall?.copyWith(
                          color: context.accentColor,
                        ),
                      ),
                    ),
                    ListTile(
                      onTap: () {
                        if (isAutoSync) {
                          settings.autoUpdate = false;
                          settings.cancelWork();
                        } else {
                          settings.autoUpdate = true;
                          settings.setWorkManager(interval);
                        }
                      },
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: Text(s.settingsEnableSyncing),
                      subtitle: Text(s.settingsEnableSyncingDes),
                      trailing: Switch(
                        value: isAutoSync,
                        onChanged: (boo) {
                          settings.autoUpdate = boo;
                          if (boo) {
                            settings.setWorkManager(interval);
                          } else {
                            settings.cancelWork();
                          }
                        },
                      ),
                    ),
                    ListTile(
                      enabled: isAutoSync,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: Text(s.settingsUpdateInterval),
                      subtitle: Text(s.settingsUpdateIntervalDes),
                      trailing: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          borderRadius: BorderRadius.circular(12),
                          dropdownColor: context.surfaceContainerHigh,
                          elevation: 4,
                          value: interval,
                          onChanged: isAutoSync
                              ? (int? value) async {
                                  if (value == null) return;
                                  await settings.cancelWork();
                                  settings.setWorkManager(value);
                                }
                              : null,
                          items: _intervals.map<DropdownMenuItem<int>>((e) {
                            return DropdownMenuItem<int>(
                              value: e,
                              child: Text(s.hoursCount(e)),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
