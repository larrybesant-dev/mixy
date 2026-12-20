import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/theme.dart';
import '../../../../core/layout/app_layout.dart';
import '../../../../widgets/brand_ui_kit.dart';
import 'category_card.dart';
import 'go_live_banner.dart';

class CategoryDirectory extends StatelessWidget {
  const CategoryDirectory({
    super.key,
    required this.categories,
    required this.onCategorySelected,
  });

  final List<({String label, String emoji, String? value})> categories;
  final void Function(String? value) onCategorySelected;

  static const Map<String?, List<Color>> _gradients = {
    null: [VelvetNoir.surface, VelvetNoir.neonViolet, VelvetNoir.primary],
    'music': [VelvetNoir.surface, VelvetNoir.neonViolet, VelvetNoir.secondary],
    'talk': [VelvetNoir.surface, VelvetNoir.primary, VelvetNoir.neonViolet],
    'gaming': [Color(0xFF0B1410), Color(0xFF0D3020), Color(0xFF4CAF50)],
    'dance': [Color(0xFF140A14), Color(0xFF350A30), Color(0xFFFF6EB4)],
    'dating': [Color(0xFF140A0D), Color(0xFF3D0A1A), Color(0xFFFF6E84)],
    'study': [Color(0xFF0A0F18), Color(0xFF0D2040), Color(0xFF64B5F6)],
    'art': [Color(0xFF14100A), Color(0xFF3A2808), Color(0xFFFFCA28)],
  };

  static const Map<String?, Color> _accents = {
    null: Color(0xFF00E5FF),
    'music': Color(0xFFFF2E93),
    'talk': Color(0xFF7B61FF),
    'gaming': Color(0xFF4CAF50),
    'dance': Color(0xFFFF6EB4),
    'dating': Color(0xFFFF6E84),
    'study': Color(0xFF64B5F6),
    'art': Color(0xFFFFCA28),
  };

  static const Map<String?, String> _images = {
    null: 'assets/images/room_categories/all_rooms.jpg',
    'music': 'assets/images/room_categories/music.jpg',
    'talk': 'assets/images/room_categories/talk.jpg',
    'gaming': 'assets/images/room_categories/gaming.jpg',
    'dance': 'assets/images/room_categories/dance.jpg',
    'dating': 'assets/images/room_categories/dating.jpg',
    'study': 'assets/images/room_categories/study.jpg',
    'art': 'assets/images/room_categories/art.jpg',
  };

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.paddingOf(context).top;
    return CustomScrollView(
      key: const PageStorageKey('category_scroll_position'),
      slivers: [
        SliverToBoxAdapter(
          child: Container(
            padding: EdgeInsets.fromLTRB(20, topPadding + 24, 20, 24),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [VelvetNoir.surfaceHigh, VelvetNoir.surface],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const MixvyAppBarLogo(fontSize: 18),
                const SizedBox(height: 10),
                Text(
                  'Find Your Vibe',
                  style: GoogleFonts.playfairDisplay(
                    fontSize: 30,
                    fontWeight: FontWeight.w700,
                    color: VelvetNoir.onSurface,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pick a room, join the moment.',
                  style: GoogleFonts.raleway(
                    fontSize: 13,
                    color: VelvetNoir.onSurfaceVariant,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(context.pageHorizontalPadding, 0,
                context.pageHorizontalPadding, 8),
            child: const GoLiveBanner(),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(context.pageHorizontalPadding + 4, 24,
                context.pageHorizontalPadding + 4, 12),
            child: Text(
              'BROWSE BY VIBE',
              style: GoogleFonts.raleway(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: VelvetNoir.primary.withValues(alpha: 0.7),
                letterSpacing: 2.0,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(context.pageHorizontalPadding, 0,
              context.pageHorizontalPadding, 32),
          sliver: SliverLayoutBuilder(
            builder: (ctx, constraints) {
              final w = constraints.crossAxisExtent;
              final useFourColumns = w >= 720;
              final cols = useFourColumns ? 4 : 2;
              final tileHeight = useFourColumns ? 158.0 : 138.0;
              return SliverGrid(
                delegate: SliverChildBuilderDelegate((_, i) {
                  final cat = categories[i];
                  final grads = _gradients[cat.value] ?? _gradients[null]!;
                  final accent = _accents[cat.value] ?? VelvetNoir.primary;
                  return CategoryCard(
                    label: cat.label,
                    emoji: cat.emoji,
                    gradientColors: grads,
                    accent: accent,
                    imageAsset: _images[cat.value]!,
                    onTap: () => onCategorySelected(cat.value),
                  );
                }, childCount: categories.length),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisExtent: tileHeight,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
