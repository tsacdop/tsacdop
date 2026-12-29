import 'package:flutter/material.dart';

import '../util/extension_helper.dart';

Future generalDialog(
  BuildContext context, {
  Widget? title,
  Widget? content,
  List<Widget>? actions,
}) async => await showGeneralDialog(
  context: context,
  barrierDismissible: true,
  barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
  barrierColor: Colors.black54,
  transitionDuration: const Duration(milliseconds: 200),
  transitionBuilder: (context, animation, secondaryAnimation, child) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
        child: child,
      ),
    );
  },
  pageBuilder: (context, animation, secondaryAnimation) => AlertDialog(
    elevation: 6,
    surfaceTintColor: Colors.transparent,
    backgroundColor: context.dialogBackgroundColor,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.0)),
    titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 12),
    title: title == null
        ? null
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: title,
          ),
    content: content == null
        ? null
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: content,
          ),
    contentPadding: EdgeInsets.fromLTRB(
      24,
      title == null ? 20 : 4,
      24,
      actions == null || actions.isEmpty ? 20 : 12,
    ),
    actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    actions: actions,
  ),
);

Future generalSheet(
  BuildContext context, {
  Widget? child,
  String? title,
}) async => await showModalBottomSheet(
  useRootNavigator: true,
  isScrollControlled: true,
  backgroundColor: context.colorScheme.surfaceContainerLow,
  clipBehavior: Clip.antiAlias,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(20.0)),
  ),
  elevation: 4,
  context: context,
  builder: (context) {
    final media = MediaQuery.of(context);
    final statusHeight = media.padding.top;
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: media.size.height - statusHeight - 64,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 4,
                width: 36,
                margin: const EdgeInsets.only(top: 12.0, bottom: 4.0),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2.0),
                  color: context.outlineVariant,
                ),
              ),
              if (title != null && title.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                  child: Text(
                    title,
                    style: context.textTheme.titleMedium,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Divider(height: 1),
              ],
              if (child != null)
                Flexible(child: SingleChildScrollView(child: child)),
            ],
          ),
        ),
      ),
    );
  },
);
