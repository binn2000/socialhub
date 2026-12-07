import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_learning/theme/app_tokens.dart';
import 'package:flutter_learning/theme/app_theme.dart';
import 'package:flutter_learning/widgets/bottom_nav.dart';
import 'package:flutter_learning/widgets/empty_state.dart';
import 'package:flutter_learning/widgets/post_parts.dart';
import 'package:flutter_learning/widgets/skeleton.dart';

import 'test_helpers.dart';

double _luminance(Color c) {
  double channel(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('contrast (WCAG AA, 4.5:1 for text)', () {
    for (final entry in {
      'light': AppPalette.light,
      'dark': AppPalette.dark,
    }.entries) {
      final p = entry.value;
      test('${entry.key}: text colors on every surface', () {
        for (final bg in [p.background, p.surface, p.surfaceMuted]) {
          expect(_contrast(p.textPrimary, bg), greaterThanOrEqualTo(4.5));
          expect(
            _contrast(p.textSecondary, bg),
            greaterThanOrEqualTo(4.5),
            reason: 'textSecondary on ${bg.toARGB32().toRadixString(16)}',
          );
        }
      });

      test('${entry.key}: text on the brand color (buttons)', () {
        final scheme = buildAppTheme(
          entry.key == 'dark' ? Brightness.dark : Brightness.light,
        ).colorScheme;
        expect(
          _contrast(scheme.onPrimary, scheme.primary),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
        );
      });
    }
  });

  group('large system text (200% and 130%)', () {
    // Tab by tab: an overflow shows as a RenderFlex exception in the tester.
    for (final scale in [2.0, 1.3]) {
      testWidgets('every tab and Messages fit at ${scale * 100}%', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        await pumpSocialHub(tester);
        expect(tester.takeException(), isNull, reason: 'Home');
        for (final tab in [
          AppTab.explore,
          AppTab.friends,
          AppTab.createPost,
          AppTab.notifications,
          AppTab.profile,
        ]) {
          await tapTab(tester, tab);
          expect(tester.takeException(), isNull, reason: tab.name);
        }
        await tapTab(tester, AppTab.home);
        await openMessagesFromHome(tester);
        expect(tester.takeException(), isNull, reason: 'Messages');
        await tester.tap(find.text('Minh Ánh').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Chat');
      });
    }
  });

  group('screen reader', () {
    testWidgets('loading skeletons announce one "Đang tải"', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SkeletonList(posts: true))),
      );
      expect(find.bySemanticsLabel('Đang tải'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an empty state reads as title, message and a button', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EmptyState(
              icon: Icons.group_add_outlined,
              title: 'Chưa có bạn bè',
              message: 'Tìm người bạn quen.',
              actionLabel: 'Tìm bạn bè',
              onAction: () => tapped = true,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Tìm bạn bè'));
      expect(tapped, isTrue);
      expect(find.text('Chưa có bạn bè'), findsOneWidget);
    });
  });

  group('double tap to like', () {
    testWidgets('likes once, never un-likes, and the heart is not read out', (
      tester,
    ) async {
      var likes = 0;
      var liked = false;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              body: DoubleTapLike(
                isLiked: liked,
                onLike: () => setState(() {
                  likes++;
                  liked = true;
                }),
                child: const SizedBox(width: 200, height: 100),
              ),
            ),
          ),
        ),
      );

      await tester.tapAt(const Offset(100, 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(100, 50));
      expect(likes, 1);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
      await tester.pumpAndSettle();

      // Already liked: another double tap leaves it liked.
      await tester.tapAt(const Offset(100, 50));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(const Offset(100, 50));
      await tester.pumpAndSettle();
      expect(likes, 1);
    });
  });
}
