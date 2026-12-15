import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

class TrackListSkeleton extends StatelessWidget {
  const TrackListSkeleton({super.key, this.itemCount = 8});

  final int itemCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    const widths = [0.64, 0.52, 0.74, 0.46, 0.68, 0.58, 0.70, 0.50];

    return Semantics(
      label: 'Loading tracks',
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.only(
          top: NyroSpacing.xs,
          bottom: NyroLayout.listBottomClearance,
        ),
        itemExtent: NyroLayout.scaledTrackRowHeight(context),
        itemCount: itemCount,
        itemBuilder: (context, index) {
          final titleFactor = widths[index % widths.length];
          final alpha = (1.0 - index * 0.08).clamp(0.35, 1.0);
          final fill = tokens.deckElevated.withValues(alpha: alpha);
          final subFill = tokens.deck.withValues(alpha: alpha);

          return Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              NyroSpacing.md,
              10,
              NyroSpacing.md,
              10,
            ),
            child: Row(
              children: [
                _SkeletonBox(
                  width: NyroLayout.trackArtworkSize,
                  height: NyroLayout.trackArtworkSize,
                  color: fill,
                  radius: tokens.radiusSm,
                  borderColor: tokens.hairlineFaint,
                ),
                const SizedBox(width: NyroSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FractionallySizedBox(
                        widthFactor: titleFactor,
                        child: _SkeletonBox(height: 13, color: fill),
                      ),
                      const SizedBox(height: 8),
                      _SkeletonBox(width: 42, height: 10, color: subFill),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class PlaylistListSkeleton extends StatelessWidget {
  const PlaylistListSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.nyro;
    return Semantics(
      label: 'Loading playlists',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          NyroSpacing.md,
          NyroSpacing.sm,
          NyroSpacing.md,
          NyroLayout.listBottomClearance,
        ),
        children: [
          _SkeletonBox(
            height: 108,
            color: tokens.deck,
            radius: tokens.radiusLg,
            borderColor: tokens.hairline,
          ),
          const SizedBox(height: NyroSpacing.md),
          for (var i = 0; i < 4; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: NyroSpacing.xs),
              child: Row(
                children: [
                  _SkeletonBox(
                    width: 56,
                    height: 56,
                    color: tokens.deck,
                    radius: tokens.radiusSm,
                  ),
                  const SizedBox(width: NyroSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SkeletonBox(
                          width: i.isEven ? 160 : 124,
                          height: 14,
                          color: tokens.deckElevated,
                        ),
                        const SizedBox(height: 8),
                        _SkeletonBox(width: 84, height: 10, color: tokens.deck),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  const _SkeletonBox({
    this.width,
    required this.height,
    required this.color,
    this.radius = NyroRadius.xs,
    this.borderColor,
  });

  final double? width;
  final double height;
  final Color color;
  final double radius;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final border = borderColor;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: border == null ? null : Border.all(color: border),
      ),
    );
  }
}
