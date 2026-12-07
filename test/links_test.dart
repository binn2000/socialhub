import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_learning/services/link_opener.dart';
import 'package:flutter_learning/utils/linkify.dart';
import 'package:flutter_learning/widgets/linkified_text.dart';

void main() {
  group('splitLinks (same rules as the web)', () {
    test('finds http(s) addresses and leaves sentence punctuation outside', () {
      expect(splitLinks('Xem https://example.com/a?b=1, nhé.'), [
        const LinkSegment('Xem '),
        const LinkSegment('https://example.com/a?b=1', isLink: true),
        const LinkSegment(', nhé.'),
      ]);
      expect(
        splitLinks('(https://example.com)')[1],
        const LinkSegment('https://example.com', isLink: true),
      );
    });

    test('keeps a closing bracket that belongs to the address', () {
      final parts = splitLinks(
        'a https://vi.wikipedia.org/wiki/Hà_Nội_(thành_phố) b',
      );
      expect(
        parts[1].value,
        'https://vi.wikipedia.org/wiki/Hà_Nội_(thành_phố)',
      );
    });

    test('never links other schemes or hosts without a dot', () {
      const text = 'javascript:alert(1) data:text/html,x file:///etc/passwd';
      expect(splitLinks(text), [const LinkSegment(text)]);
      expect(splitLinks('http://abc'), [const LinkSegment('http://abc')]);
      expect(splitLinks('chữ thường'), [const LinkSegment('chữ thường')]);
    });
  });

  group('openExternalLink', () {
    final real = linkLauncher;
    tearDown(() => linkLauncher = real);

    test('opens only http and https addresses', () async {
      final opened = <String>[];
      linkLauncher = (uri) async {
        opened.add('$uri');
        return true;
      };
      expect(await openExternalLink('https://example.com/x'), isTrue);
      expect(await openExternalLink('javascript:alert(1)'), isFalse);
      expect(await openExternalLink('file:///etc/passwd'), isFalse);
      expect(await openExternalLink('intent://evil#Intent;end'), isFalse);
      expect(await openExternalLink('not a url'), isFalse);
      expect(opened, ['https://example.com/x']);
    });

    test('a launcher that throws is reported as "could not open"', () async {
      linkLauncher = (uri) async => throw Exception('no browser');
      expect(await openExternalLink('https://example.com'), isFalse);
    });
  });

  testWidgets('tapping a link in a message opens it; a refusal is reported', (
    tester,
  ) async {
    final real = linkLauncher;
    addTearDown(() => linkLauncher = real);
    final opened = <String>[];
    final failed = <String>[];
    var canOpen = true;
    linkLauncher = (uri) async {
      opened.add('$uri');
      return canOpen;
    };
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LinkifiedText(
            'Xem https://example.com/a nhé',
            onOpenFailed: failed.add,
          ),
        ),
      ),
    );

    // Tap the link span itself, not the plain text around it.
    final richText = tester.widget<RichText>(find.byType(RichText).first);
    void tapLink() {
      TapGestureRecognizer? found;
      richText.text.visitChildren((span) {
        if (span is TextSpan && span.recognizer is TapGestureRecognizer) {
          found = span.recognizer as TapGestureRecognizer;
        }
        return true;
      });
      found!.onTap!();
    }

    tapLink();
    await tester.pump();
    expect(opened, ['https://example.com/a']);
    expect(failed, isEmpty);

    canOpen = false;
    tapLink();
    await tester.pump();
    expect(failed, ['https://example.com/a']);
  });
}
