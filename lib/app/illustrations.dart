import 'package:flutter/material.dart';

import 'theme.dart';
import 'motion.dart';

/// Generated artwork bundled with the app, also available offline.
class ShopIllustration extends StatelessWidget {
  const ShopIllustration({super.key, this.height = 220});
  final double height;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: Image.asset(
      'assets/illustrations/shop-hero.png',
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      cacheWidth: 1000,
      excludeFromSemantics: true,
    ),
  );
}

class IllustratedIcon extends StatelessWidget {
  const IllustratedIcon(this.name, {super.key, this.size = 82});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => MotionIllustration(
    child: Image.asset(
      'assets/illustrations/$name-icon.png',
      width: size,
      height: size,
      cacheWidth: 320,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
    ),
  );
}

class ColourIcon extends StatelessWidget {
  const ColourIcon(this.icon, {super.key, required this.color, this.size = 36});
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size + 12,
    height: size + 12,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(13),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color.lerp(color, Colors.white, .25)!, color],
      ),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .2),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Icon(icon, color: Colors.white, size: size - 4),
  );
}

class GrowthBars extends StatelessWidget {
  const GrowthBars({super.key});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 92,
      height: 72,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final h in [20.0, 34.0, 42.0, 56.0, 72.0])
            Container(
              width: 12,
              height: h,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(3),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: .55),
                    Colors.white.withValues(alpha: .15),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class SummaryBanner extends StatelessWidget {
  const SummaryBanner({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.icon = Icons.storefront_rounded,
    this.color = KadurnoTheme.green,
  });
  final String label, value;
  final String? caption;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          color == KadurnoTheme.green
              ? const Color(0xFF258C68)
              : Color.lerp(color, Colors.white, .12)!,
          color == KadurnoTheme.green ? const Color(0xFF23614E) : color,
        ],
      ),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: .16),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(color: Colors.white),
              ),
              if (caption != null) ...[
                const SizedBox(height: 6),
                Text(
                  caption!,
                  style: const TextStyle(
                    color: Color(0xFFE2EDE7),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 12),
        const GrowthBars(),
      ],
    ),
  );
}

class EmptyNotice extends StatelessWidget {
  const EmptyNotice({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inventory_2_outlined,
  });
  final String title, message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Color(0xFFE2EBE2),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 36, color: KadurnoTheme.green),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}
