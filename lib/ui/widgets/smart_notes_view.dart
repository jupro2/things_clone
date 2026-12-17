import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:things_clone/core/theme/things_theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders lightweight Markdown (**bold**, *italic*, `code`, bullet lists) and
/// clickable links (URLs, emails, phone numbers) for Things 3 task/project notes.
/// Tapping non-link text invokes [onTapToEdit] to seamlessly enter edit mode.
class SmartNotesView extends StatefulWidget {
  final String text;
  final TextStyle baseStyle;
  final VoidCallback onTapToEdit;

  const SmartNotesView({
    super.key,
    required this.text,
    required this.baseStyle,
    required this.onTapToEdit,
  });

  /// Quick helper to inspect whether text contains rich tokens (URLs, emails, phones, markdown).
  static bool hasRichSyntax(String raw) {
    return _tokenRegex.hasMatch(raw) ||
        RegExp(r'^\s*[-*]\s+', multiLine: true).hasMatch(raw);
  }

  static final RegExp _tokenRegex = RegExp(
    r'(https?://[^\s\u4e00-\u9fff]+)'
    r'|(www\.[^\s\u4e00-\u9fff]+)'
    r'|([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})'
    r'|((?<!\d)(?:\+?86[\s\-]?)?1[3-9]\d{9}(?!\d))'
    r'|(\*\*[^*\n]+\*\*)'
    r'|(`[^`\n]+`)'
    r'|(\*[^*\n]+\*)',
  );

  @override
  State<SmartNotesView> createState() => _SmartNotesViewState();
}

class _SmartNotesViewState extends State<SmartNotesView> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  Future<void> _launchTarget(Uri uri, String displayText) async {
    HapticFeedback.selectionClick();
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        await Clipboard.setData(ClipboardData(text: displayText));
        if (mounted) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text('已复制到剪贴板：$displayText'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (_) {
      await Clipboard.setData(ClipboardData(text: displayText));
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text('已复制到剪贴板：$displayText'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  List<InlineSpan> _buildSpans(ThingsPalette palette) {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    final lines = widget.text.split('\n');

    for (int lineIdx = 0; lineIdx < lines.length; lineIdx++) {
      var line = lines[lineIdx];
      if (lineIdx > 0) {
        spans.add(const TextSpan(text: '\n'));
      }

      // Render "- item" / "* item" cleanly as "• item"
      final bulletMatch = RegExp(r'^(\s*)[-*]\s+').firstMatch(line);
      if (bulletMatch != null) {
        final indent = bulletMatch.group(1) ?? '';
        spans.add(TextSpan(
          text: '$indent• ',
          style: widget.baseStyle.copyWith(
            color: ThingsColors.primaryBlue,
            fontWeight: FontWeight.w700,
          ),
        ));
        line = line.substring(bulletMatch.end);
      }

      int cursor = 0;
      for (final match in SmartNotesView._tokenRegex.allMatches(line)) {
        if (match.start > cursor) {
          spans.add(TextSpan(text: line.substring(cursor, match.start)));
        }
        final full = match.group(0)!;
        if (match.group(1) != null || match.group(2) != null) {
          // URL
          final urlStr = full.startsWith('http') ? full : 'https://$full';
          final uri = Uri.tryParse(urlStr);
          final rec = TapGestureRecognizer()
            ..onTap = () {
              if (uri != null) _launchTarget(uri, full);
            };
          _recognizers.add(rec);
          spans.add(TextSpan(
            text: full,
            recognizer: rec,
            style: widget.baseStyle.copyWith(
              color: ThingsColors.primaryBlue,
              decoration: TextDecoration.underline,
              decorationColor: ThingsColors.primaryBlue.withValues(alpha: 0.55),
            ),
          ));
        } else if (match.group(3) != null) {
          // Email
          final uri = Uri(scheme: 'mailto', path: full);
          final rec = TapGestureRecognizer()
            ..onTap = () => _launchTarget(uri, full);
          _recognizers.add(rec);
          spans.add(TextSpan(
            text: full,
            recognizer: rec,
            style: widget.baseStyle.copyWith(
              color: ThingsColors.primaryBlue,
              decoration: TextDecoration.underline,
              decorationColor: ThingsColors.primaryBlue.withValues(alpha: 0.55),
            ),
          ));
        } else if (match.group(4) != null) {
          // Phone number
          final digits = full.replaceAll(RegExp(r'[\s\-]'), '');
          final uri = Uri(scheme: 'tel', path: digits);
          final rec = TapGestureRecognizer()
            ..onTap = () => _launchTarget(uri, full);
          _recognizers.add(rec);
          spans.add(TextSpan(
            text: full,
            recognizer: rec,
            style: widget.baseStyle.copyWith(
              color: ThingsColors.primaryBlue,
              decoration: TextDecoration.underline,
              decorationColor: ThingsColors.primaryBlue.withValues(alpha: 0.55),
            ),
          ));
        } else if (match.group(5) != null) {
          // **bold**
          spans.add(TextSpan(
            text: full.substring(2, full.length - 2),
            style: widget.baseStyle.copyWith(
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ));
        } else if (match.group(6) != null) {
          // `inline code`
          spans.add(TextSpan(
            text: ' ${full.substring(1, full.length - 1)} ',
            style: widget.baseStyle.copyWith(
              fontFamily: 'monospace',
              fontSize: (widget.baseStyle.fontSize ?? 14) - 0.8,
              color: palette.textPrimary,
              backgroundColor: palette.pillBg,
            ),
          ));
        } else if (match.group(7) != null) {
          // *italic*
          spans.add(TextSpan(
            text: full.substring(1, full.length - 1),
            style: widget.baseStyle.copyWith(fontStyle: FontStyle.italic),
          ));
        }
        cursor = match.end;
      }
      if (cursor < line.length) {
        spans.add(TextSpan(text: line.substring(cursor)));
      }
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final palette = ThingsPalette.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTapToEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: RichText(
          text: TextSpan(
            style: widget.baseStyle,
            children: _buildSpans(palette),
          ),
        ),
      ),
    );
  }
}
