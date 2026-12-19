import 'package:flutter/material.dart';

/// Content-shaped loading state. A short pulse respects reduced-motion settings
/// and settles, so slow local reads never produce an endless flashing surface.
class ContentSkeleton extends StatelessWidget {
  const ContentSkeleton({super.key, this.rows = 4});
  final int rows;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'A carregar dados',
    liveRegion: true,
    child: ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: .35, end: .75),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 700),
        curve: Curves.easeInOut,
        builder: (context, value, child) =>
            Opacity(opacity: value, child: child),
        child: SingleChildScrollView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < rows; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    children: [
                      _block(context, 52, 52),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _block(context, double.infinity, 16),
                            const SizedBox(height: 12),
                            FractionallySizedBox(
                              widthFactor: .6,
                              child: _block(context, double.infinity, 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _block(BuildContext context, double width, double height) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(12),
    ),
  );
}
