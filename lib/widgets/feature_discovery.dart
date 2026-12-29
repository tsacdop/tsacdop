import 'package:feature_discovery/feature_discovery.dart';
import 'package:flutter/material.dart';

import '../util/extension_helper.dart';

const String addFeature = 'addFeature';
const String menuFeature = 'menuFeature';
const String playlistFeature = 'playlistFeature';
const String longTapFeature = 'longTapFeature';
const String groupsFeature = 'groupsFeature';
const String podcastFeature = 'podcastFeature';

const String addGroupFeature = 'addGroupFeature';
const String configureGroup = 'configureFeature';
const String configurePodcast = 'configurePodcast';

Widget featureDiscoveryOverlay(
  BuildContext context, {
  required String featureId,
  Color? buttonColor,
  Color? backgroundColor,
  required Widget child,
  required Widget tapTarget,
  required String title,
  required String description,
}) {
  final s = context.s;
  final scheme = context.colorScheme;
  final resolvedBg = backgroundColor ?? scheme.primary;
  final isBgDark =
      ThemeData.estimateBrightnessForColor(resolvedBg) == Brightness.dark;
  final fgColor = isBgDark ? Colors.white : const Color(0xFF1A1C1E);
  final resolvedButtonBg = buttonColor ?? fgColor.withValues(alpha: 0.16);
  return DescribedFeatureOverlay(
    featureId: featureId,
    tapTarget: IconTheme(
      data: IconThemeData(color: scheme.onSurface),
      child: tapTarget,
    ),
    targetColor: scheme.surfaceContainerLowest,
    textColor: fgColor,
    title: Text(
      title,
      style: context.textTheme.titleLarge?.copyWith(color: fgColor),
    ),
    backgroundColor: resolvedBg,
    overflowMode: OverflowMode.wrapBackground,
    onDismiss: () {
      return Future.value(true);
    },
    description: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          description,
          style: context.textTheme.bodyMedium?.copyWith(
            color: fgColor.withValues(alpha: 0.9),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton(
              style: TextButton.styleFrom(
                backgroundColor: resolvedButtonBg,
                foregroundColor: fgColor,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Text(
                s.understood,
                style: context.textTheme.labelLarge?.copyWith(color: fgColor),
              ),
              onPressed: () async =>
                  FeatureDiscovery.completeCurrentStep(context),
            ),
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: fgColor.withValues(alpha: 0.85),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
              child: Text(
                s.dismiss,
                style: context.textTheme.labelLarge?.copyWith(
                  color: fgColor.withValues(alpha: 0.85),
                ),
              ),
              onPressed: () => FeatureDiscovery.dismissAll(context),
            ),
          ],
        ),
      ],
    ),
    child: child,
  );
}
