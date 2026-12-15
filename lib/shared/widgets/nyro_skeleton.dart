import 'package:material_ui/material_ui.dart';

import '../../core/theme/nyro_tokens.dart';

/// Restrained dark tonal skeleton loader for track lists (zero continuous
/// ticker overhead, matching exact fixed row geometry so content never jumps).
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
        itemExtent: NyroLayout.trackRowHeight,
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
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(tokens.radiusSm),
                    border: Border.all(color: tokens.hairlineFaint),
                  ),
                ),
                const SizedBox(width: NyroSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      FractionallySizedBox(
                        widthFactor: titleFactor,
                        child: Container(
                          height: 13,
                          decoration: BoxDecoration(
                            color: fill,
                            borderRadius: BorderRadius.circular(NyroRadius.xs),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        width: 42,
                        height: 10,
                        decoration: BoxDecoration(
                          color: subFill,
                          borderRadius: BorderRadius.circular(NyroRadius.xs),
                        ),
                      ),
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

/// Restrained dark skeleton loader for Playlists screen.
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
          Container(
            height: 108,
            decoration: BoxDecoration(
              color: tokens.deck,
              borderRadius: BorderRadius.circular(tokens.radiusLg),
              border: Border.all(color: tokens.hairline),
            ),
          ),
          const SizedBox(height: NyroSpacing.md),
          for (var i = 0; i < 4; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: NyroSpacing.xs),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: tokens.deck,
                      borderRadius: BorderRadius.circular(tokens.radiusSm),
                    ),
                  ),
                  const SizedBox(width: NyroSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: i.isEven ? 160 : 124,
                          height: 14,
                          decoration: BoxDecoration(
                            color: tokens.deckElevated,
                            borderRadius: BorderRadius.circular(NyroRadius.xs),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: 84,
                          height: 10,
                          decoration: BoxDecoration(
                            color: tokens.deck,
                            borderRadius: BorderRadius.circular(NyroRadius.xs),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
