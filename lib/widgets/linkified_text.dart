import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_learning/services/link_opener.dart';
import 'package:flutter_learning/utils/linkify.dart';

/// Message text in which web addresses can be tapped. Tapping opens the
/// address; when nothing can open it, [onOpenFailed] gets the address (the
/// chat then copies it).
class LinkifiedText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final Color? linkColor;
  final ValueChanged<String>? onOpenFailed;

  const LinkifiedText(
    this.text, {
    super.key,
    this.style,
    this.linkColor,
    this.onOpenFailed,
  });

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  Future<void> _open(String url) async {
    final opened = await openExternalLink(url);
    if (!opened) widget.onOpenFailed?.call(url);
  }

  @override
  Widget build(BuildContext context) {
    // Recognizers belong to the spans of this build only.
    _disposeRecognizers();
    final base = widget.style ?? DefaultTextStyle.of(context).style;
    final color =
        widget.linkColor ?? base.color ?? Theme.of(context).colorScheme.primary;
    return Text.rich(
      TextSpan(
        style: base,
        children: [
          for (final part in splitLinks(widget.text))
            if (part.isLink)
              TextSpan(
                text: part.value,
                style: TextStyle(
                  color: color,
                  decoration: TextDecoration.underline,
                  decorationColor: color,
                ),
                recognizer: (TapGestureRecognizer()
                  ..onTap = () => _open(part.value)),
                semanticsLabel: 'Liên kết ${part.value}',
              )
            else
              TextSpan(text: part.value),
        ],
      ),
    );
  }
}
