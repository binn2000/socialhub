import 'package:flutter/material.dart';
import 'package:flutter_learning/theme/app_tokens.dart';

/// Soft skeleton placeholder blocks used while a screen's data is loading.
/// Uses a finite entrance fade so `pumpAndSettle` in widget tests completes
/// immediately while still giving a calm loading appearance.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;

  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = AppRadius.sm,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.45, end: 1),
      duration: AppMotion.slow,
      curve: AppMotion.curve,
      builder: (context, opacity, child) =>
          Opacity(opacity: opacity, child: child),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: palette.surfaceMuted,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// Skeleton shaped like a post card (header + text lines + media block).
class PostCardSkeleton extends StatelessWidget {
  final bool showMedia;

  const PostCardSkeleton({super.key, this.showMedia = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: AppDecorations.card(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              SkeletonBox(width: 40, height: 40, radius: AppRadius.full),
              SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 120, height: 14),
                    SizedBox(height: 6),
                    SkeletonBox(width: 80, height: 11),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          const SkeletonBox(width: double.infinity, height: 14),
          const SizedBox(height: AppSpacing.sm),
          const SkeletonBox(width: 220, height: 14),
          if (showMedia) ...[
            const SizedBox(height: AppSpacing.md),
            const SkeletonBox(
              width: double.infinity,
              height: 180,
              radius: AppRadius.md,
            ),
          ],
        ],
      ),
    );
  }
}

/// Skeleton shaped like one row of a list (avatar + two lines), used while
/// conversations, notifications, friends or search results load.
class ListRowSkeleton extends StatelessWidget {
  const ListRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: [
          SkeletonBox(width: 48, height: 48, radius: AppRadius.full),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(width: 140, height: 14),
                SizedBox(height: 8),
                SkeletonBox(width: double.infinity, height: 11),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A screen's worth of placeholders. Hidden from screen readers and replaced
/// by one "Đang tải" announcement, so a reader does not read 20 empty boxes.
class SkeletonList extends StatelessWidget {
  final int count;
  final bool posts;

  const SkeletonList({super.key, this.count = 4, this.posts = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Đang tải',
      liveRegion: true,
      child: ExcludeSemantics(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: posts
              ? const EdgeInsets.all(AppSpacing.lg)
              : const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            for (var i = 0; i < count; i++)
              if (posts)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: PostCardSkeleton(showMedia: i.isEven),
                )
              else
                const ListRowSkeleton(),
          ],
        ),
      ),
    );
  }
}
