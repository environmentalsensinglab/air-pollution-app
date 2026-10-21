// Quiet placeholders shown while a list, table or chart loads for the first
// time: grey blocks in the shape of the content, so the layout does not jump
// when the data arrives. They pulse gently, and stand still when the device
// asks to reduce motion.

import 'package:flutter/material.dart';
import 'package:mobile/core/theme/app_theme.dart';

class SkeletonBlock extends StatefulWidget {
  const SkeletonBlock({super.key, this.width, this.height = 14});
  final double? width;
  final double height;

  @override
  State<SkeletonBlock> createState() => _SkeletonBlockState();
}

class _SkeletonBlockState extends State<SkeletonBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHigh;
    final still = MediaQuery.of(context).disableAnimations;
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Opacity(
          opacity: still ? 0.7 : 0.45 + 0.35 * _controller.value,
          child: Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(color: color, borderRadius: kBorderRadius),
          ),
        ),
      ),
    );
  }
}

/// Placeholder cards shaped like the sensor list.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6});
  final int count;

  @override
  Widget build(BuildContext context) {
    final line = Theme.of(context).colorScheme.outlineVariant;
    return Semantics(
      liveRegion: true,
      label: 'Loading',
      child: ListView.builder(
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        itemBuilder: (context, i) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: kBorderRadius,
            border: Border.all(color: line),
          ),
          child: const Row(
            children: [
              SkeletonBlock(width: 48, height: 48),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBlock(width: 160, height: 16),
                    SizedBox(height: 10),
                    SkeletonBlock(height: 12),
                    SizedBox(height: 6),
                    SkeletonBlock(width: 120, height: 12),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder rows shaped like a data table.
class SkeletonTable extends StatelessWidget {
  const SkeletonTable({super.key, this.rows = 8});
  final int rows;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: 'Loading',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const SkeletonBlock(height: 28),
          for (var i = 0; i < rows; i++) ...[
            const SizedBox(height: 14),
            const Row(
              children: [
                Expanded(flex: 3, child: SkeletonBlock(height: 14)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBlock(height: 14)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBlock(height: 14)),
                SizedBox(width: 12),
                Expanded(child: SkeletonBlock(height: 14)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Placeholder shaped like a chart.
class SkeletonChart extends StatelessWidget {
  const SkeletonChart({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: 'Loading',
      child: const Padding(
        padding: EdgeInsets.fromLTRB(16, 24, 16, 16),
        child: Column(
          children: [
            Expanded(child: SkeletonBlock(height: double.infinity)),
            SizedBox(height: 12),
            Row(
              children: [
                SkeletonBlock(width: 80, height: 12),
                SizedBox(width: 16),
                SkeletonBlock(width: 80, height: 12),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
