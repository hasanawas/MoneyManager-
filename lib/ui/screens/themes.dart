import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../widgets/common.dart';

/// Every theme, each drawn in its own colors.
class Themes extends StatelessWidget {
  const Themes({super.key});

  @override
  Widget build(BuildContext context) {
    final store = Money.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Theme')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'system', label: Text('Auto')),
              ButtonSegment(value: 'light', label: Text('Light')),
              ButtonSegment(value: 'dark', label: Text('Dark')),
            ],
            selected: {store.themeName},
            onSelectionChanged: (s) => store.setSetting('theme', s.first),
          ),
          const SizedBox(height: 8),
          Text(
            'Auto follows your phone.',
            style: TextStyle(color: context.shades.quiet),
          ),
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 12.0;
              final across = (box.maxWidth / 170).floor().clamp(2, 4);
              return Wrap(
                spacing: gap,
                runSpacing: 16,
                children: [
                  for (final a in Accent.values)
                    SizedBox(
                      width: (box.maxWidth - gap * (across - 1)) / across,
                      child: _Choice(
                        a,
                        chosen: a == context.shades.accent,
                        onTap: () => store.setSetting('accent', a.name),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.accent, {required this.chosen, required this.onTap});

  final Accent accent;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = accent.shades(Theme.of(context).brightness);

    Widget bar(double width, Color color, {double height = 6}) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(height / 2),
      ),
    );

    // A small drawing of the home screen.
    final preview = Container(
      height: 118,
      clipBehavior: Clip.antiAlias,
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: chosen ? context.shades.accentInk : context.shades.line,
          width: chosen ? 3 : 1,
        ),
      ),
      decoration: BoxDecoration(
        color: s.page,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(gradient: accent.horizon),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 7,
              children: [
                bar(64, Colors.white, height: 8),
                bar(92, accent.strong, height: 5),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: s.card,
                  border: Border.all(color: s.line),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: s.tint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.shopping_cart_outlined,
                        size: 14,
                        color: s.accentInk,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 6,
                        children: [bar(44, s.ink), bar(28, s.quiet)],
                      ),
                    ),
                    Container(
                      width: 30,
                      height: 18,
                      decoration: BoxDecoration(
                        gradient: accent.growth,
                        borderRadius: BorderRadius.circular(9),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      selected: chosen,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            preview,
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      accent.label,
                      style: TextStyle(
                        fontWeight: chosen ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                  if (chosen)
                    Icon(
                      Icons.check_circle,
                      size: 20,
                      color: context.shades.accentInk,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
