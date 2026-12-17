import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/theme/things_theme.dart';

/// Shows a sleek floating Things-style SnackBar with a one-tap "撤销" (Undo) action.
void showUndoSnackBar(
  BuildContext context, {
  required String message,
  required VoidCallback onUndo,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      duration: const Duration(milliseconds: 3500),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      action: SnackBarAction(
        label: '撤销',
        textColor: ThingsColors.inboxBlue,
        onPressed: () {
          HapticFeedback.selectionClick();
          onUndo();
        },
      ),
    ),
  );
}
