import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

abstract final class Brand {
  static const midnight = Color(0xFF101D35);
  static const navy = Color(0xFF17263F);
  static const emerald = Color(0xFF10B981);
  static const mint = Color(0xFF6EE7B7);

  static const night = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy, midnight],
  );

  /// Looks a person can give an account. All carry white text.
  static const accountStyles = [
    LinearGradient(colors: [Color(0xFF1D3358), Color(0xFF2F5290)]),
    LinearGradient(colors: [Color(0xFF064E3B), Color(0xFF0B7A5A)]),
    LinearGradient(colors: [Color(0xFF0B3B4A), Color(0xFF14687A)]),
    LinearGradient(colors: [Color(0xFF312E63), Color(0xFF5450A0)]),
    LinearGradient(colors: [Color(0xFF5A1F3C), Color(0xFF933A62)]),
    LinearGradient(colors: [Color(0xFF3B4252), Color(0xFF5D6780)]),
  ];

  static LinearGradient accountStyle(int i) =>
      accountStyles[i % accountStyles.length];
}

/// A theme a person picks, in light and dark. Navy text reads well on every
/// [strong]; a test checks that and the other pairs.
enum Accent {
  emerald(
    'Emerald',
    Brand.mint,
    Brand.emerald,
    Color(0xFF0D4A4F),
    Color(0xFF047857),
  ),
  sky(
    'Sky',
    Color(0xFFA5DBFA),
    Color(0xFF45AEEB),
    Color(0xFF123F6B),
    Color(0xFF17609A),
  ),
  violet(
    'Violet',
    Color(0xFFD0C2FF),
    Color(0xFFA78BFA),
    Color(0xFF372A6B),
    Color(0xFF5B3FC0),
  ),
  amber(
    'Amber',
    Color(0xFFFCDD9A),
    Color(0xFFF5A524),
    Color(0xFF4E3A1E),
    Color(0xFF835500),
  ),
  rose(
    'Rose',
    Color(0xFFFBC3D1),
    Color(0xFFF27C9B),
    Color(0xFF56243F),
    Color(0xFFA8325A),
  ),
  ocean(
    'Ocean',
    Color(0xFF9BE8F0),
    Color(0xFF22B8CF),
    Color(0xFF0B4A5E),
    Color(0xFF0B6B7D),
    base: Color(0xFF06222E),
    raised: Color(0xFF0D3140),
    page: Color(0xFFF0F8FA),
  ),
  forest(
    'Forest',
    Color(0xFFC3E6A1),
    Color(0xFF7CB342),
    Color(0xFF2F5323),
    Color(0xFF3F6B1D),
    base: Color(0xFF14231A),
    raised: Color(0xFF1E3226),
    page: Color(0xFFF5F8F1),
  ),
  sunset(
    'Sunset',
    Color(0xFFFFC9AE),
    Color(0xFFFF8A5B),
    Color(0xFF7A2E4A),
    Color(0xFFA83E16),
    base: Color(0xFF2A1530),
    raised: Color(0xFF3A2040),
    page: Color(0xFFFFF6F1),
  ),
  cherry(
    'Cherry',
    Color(0xFFFFB8BC),
    Color(0xFFF4727B),
    Color(0xFF6B1A2E),
    Color(0xFFB02A3C),
    base: Color(0xFF250F18),
    raised: Color(0xFF371925),
    page: Color(0xFFFCF5F6),
  ),
  orchid(
    'Orchid',
    Color(0xFFF0BEF5),
    Color(0xFFD77BE3),
    Color(0xFF5A2468),
    Color(0xFF8E2F9E),
    base: Color(0xFF211329),
    raised: Color(0xFF30203A),
    page: Color(0xFFFAF5FB),
  ),
  coffee(
    'Coffee',
    Color(0xFFE8CDB0),
    Color(0xFFC99A68),
    Color(0xFF553A26),
    Color(0xFF7D5226),
    base: Color(0xFF231A14),
    raised: Color(0xFF33271F),
    page: Color(0xFFFAF6F0),
  ),
  gold(
    'Black and gold',
    Color(0xFFF3DFA2),
    Color(0xFFDDB648),
    Color(0xFF4A3B12),
    Color(0xFF765A00),
    base: Color(0xFF14130F),
    raised: Color(0xFF23211A),
    page: Color(0xFFFAF8F1),
  ),
  graphite(
    'Graphite',
    Color(0xFFD5DBE3),
    Color(0xFFA9B4C2),
    Color(0xFF3B4552),
    Color(0xFF4A5563),
    base: Color(0xFF16191D),
    raised: Color(0xFF22262C),
    page: Color(0xFFF5F6F7),
  ),
  black(
    'Pitch black',
    Color(0xFF6EE7B7),
    Color(0xFF10B981),
    Color(0xFF0A2A22),
    Color(0xFF047857),
    base: Color(0xFF000000),
    raised: Color(0xFF121416),
    page: Color(0xFFF6F6F6),
  );

  const Accent(
    this.label,
    this.soft,
    this.strong,
    this.deep,
    this.ink, {
    this.base = Brand.midnight,
    this.raised = Brand.navy,
    this.page = const Color(0xFFF4F7F9),
  });

  static Accent named(String name) => values.asNameMap()[name] ?? emerald;

  final String label;
  final Color soft, strong, deep;

  /// For text and icons on light backgrounds.
  final Color ink;

  /// The menu bar, headers and dark mode's background, and its panels.
  final Color base, raised;

  /// Light mode's background.
  final Color page;

  /// Every color in this theme.
  Shades shades(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final mode = dark ? Shades.dark : Shades.light;
    final card = dark ? raised : mode.card;
    Color over(double white) =>
        Color.alphaBlend(Colors.white.withValues(alpha: white), raised);
    final own = dark && base != Brand.midnight;
    return mode.copyWith(
      accent: this,
      accentInk: dark ? soft : ink,
      tint: Color.alphaBlend(strong.withValues(alpha: dark ? .22 : .14), card),
      page: dark ? base : page,
      card: card,
      line: own ? over(.14) : null,
      fieldLine: own ? over(.48) : null,
      quiet: own ? over(.7) : null,
    );
  }

  LinearGradient get growth => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [soft, strong],
  );
  LinearGradient get horizon => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [base, deep],
  );
}

/// Colors a person can give a category.
enum Tone {
  green('Green', Color(0xFF047857), Color(0xFF6EE7B7)),
  teal('Teal', Color(0xFF0F6F7C), Color(0xFF7ADBE6)),
  blue('Blue', Color(0xFF1D5FA8), Color(0xFF93C5FD)),
  violet('Violet', Color(0xFF6440C4), Color(0xFFC4B5FD)),
  pink('Pink', Color(0xFFAD2F74), Color(0xFFF9A8D4)),
  red('Red', Color(0xFFB3362E), Color(0xFFFCA5A5)),
  orange('Orange', Color(0xFFA34A0B), Color(0xFFFDBA74)),
  yellow('Yellow', Color(0xFF7A5C00), Color(0xFFFDE047));

  const Tone(this.label, this._onLight, this._onDark);
  final String label;
  final Color _onLight, _onDark;

  /// For icons, readable on the page and on a pale wash of itself.
  Color ink(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _onDark : _onLight;
}

/// Colors that differ between light and dark mode.
class Shades extends ThemeExtension<Shades> {
  const Shades({
    this.accent = Accent.emerald,
    this.accentInk = const Color(0xFF047857),
    required this.page,
    required this.card,
    required this.line,
    required this.ink,
    required this.quiet,
    required this.positive,
    required this.alert,
    required this.warn,
    required this.fieldLine,
    required this.tint,
    required this.moneyIn,
    required this.moneyOut,
  });

  final Color page,
      card,
      line,
      fieldLine,
      ink,
      quiet,
      positive,
      alert,
      warn,
      tint;

  final Accent accent;
  final Color accentInk;

  /// Chart colors, checked against each other for color blindness.
  final Color moneyIn, moneyOut;

  static const light = Shades(
    page: Color(0xFFF4F7F9),
    card: Colors.white,
    line: Color(0xFFD9E0E8),
    ink: Brand.midnight,
    quiet: Color(0xFF52617A),
    positive: Color(0xFF047857),
    alert: Color(0xFFB3362E),
    warn: Color(0xFF835500),
    fieldLine: Color(0xFF748298),
    tint: Color(0xFFE0F6EE),
    moneyIn: Brand.emerald,
    moneyOut: Color(0xFF3D6FC4),
  );

  static const dark = Shades(
    page: Color(0xFF101D35),
    card: Brand.navy,
    line: Color(0xFF2C3E5C),
    ink: Colors.white,
    quiet: Color(0xFFA9B7CC),
    positive: Brand.mint,
    alert: Color(0xFFFF9B8F),
    warn: Color(0xFFF5C563),
    fieldLine: Color(0xFF7D8FAC),
    tint: Color(0xFF17443F),
    moneyIn: Brand.emerald,
    moneyOut: Color(0xFF6B8FE0),
  );

  @override
  Shades copyWith({
    Accent? accent,
    Color? accentInk,
    Color? tint,
    Color? page,
    Color? card,
    Color? line,
    Color? fieldLine,
    Color? quiet,
  }) => Shades(
    accent: accent ?? this.accent,
    accentInk: accentInk ?? this.accentInk,
    tint: tint ?? this.tint,
    page: page ?? this.page,
    card: card ?? this.card,
    line: line ?? this.line,
    fieldLine: fieldLine ?? this.fieldLine,
    ink: ink,
    quiet: quiet ?? this.quiet,
    positive: positive,
    alert: alert,
    warn: warn,
    moneyIn: moneyIn,
    moneyOut: moneyOut,
  );

  @override
  Shades lerp(Shades? other, double t) => t < .5 ? this : other ?? this;
}

extension ThemeShortcuts on BuildContext {
  Shades get shades => Theme.of(this).extension<Shades>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

const tabular = [FontFeature.tabularFigures()];

const lightStatusBar = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
);

final _themes = <(Brightness, Accent), ThemeData>{};

/// Kept once made. A new one is slow to make, and handing the app a new one
/// after each change would redraw every screen for the length of a fade.
ThemeData moneyTheme(Brightness brightness, [Accent accent = Accent.emerald]) =>
    _themes[(brightness, accent)] ??= _makeTheme(brightness, accent);

ThemeData _makeTheme(Brightness brightness, Accent accent) {
  final dark = brightness == Brightness.dark;
  final s = accent.shades(brightness);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accent.strong,
        brightness: brightness,
      ).copyWith(
        primary: s.accentInk,
        onPrimary: dark ? Brand.midnight : Colors.white,
        secondaryContainer: s.tint,
        onSecondaryContainer: s.ink,
        surface: s.page,
        onSurface: s.ink,
        onSurfaceVariant: s.quiet,
        surfaceContainerLowest: s.card,
        surfaceContainerLow: s.card,
        surfaceContainer: s.card,
        surfaceContainerHigh: s.card,
        surfaceContainerHighest: s.card,
        outline: s.quiet,
        outlineVariant: s.line,
        error: s.alert,
        surfaceTint: Colors.transparent,
      );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Figtree');
  final t = base.textTheme;
  const shape = StadiumBorder();
  return base.copyWith(
    extensions: [s],
    // A plain slide. Android's default fades whole screens over each other,
    // which slower phones can't draw smoothly.
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: CupertinoPageTransitionsBuilder()},
    ),
    scaffoldBackgroundColor: s.page,
    textTheme: t.copyWith(
      displaySmall: t.displaySmall?.copyWith(
        fontSize: 40,
        height: 1.1,
        fontWeight: FontWeight.w700,
        letterSpacing: -.8,
      ),
      bodyLarge: t.bodyLarge?.copyWith(letterSpacing: 0),
      bodyMedium: t.bodyMedium?.copyWith(fontSize: 15, letterSpacing: 0),
      bodySmall: t.bodySmall?.copyWith(fontSize: 14, letterSpacing: 0),
      labelMedium: t.labelMedium?.copyWith(fontSize: 14),
      headlineSmall: t.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
      titleLarge: t.titleLarge?.copyWith(fontWeight: FontWeight.w700),
      titleMedium: t.titleMedium?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
    ),
    dividerTheme: DividerThemeData(color: s.line, space: 1, thickness: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: s.page,
      foregroundColor: s.ink,
      titleTextStyle: t.titleLarge?.copyWith(
        color: s.ink,
        fontSize: 20,
        fontWeight: FontWeight.w700,
      ),
      systemOverlayStyle: dark ? lightStatusBar : SystemUiOverlayStyle.dark,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: s.card,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: s.fieldLine),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: s.fieldLine),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: shape,
        textStyle: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        foregroundColor: s.ink,
        side: BorderSide(color: s.fieldLine),
        shape: shape,
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: s.card,
      selectedColor: s.tint,
      side: BorderSide(color: s.line),
      labelStyle: t.labelLarge?.copyWith(color: s.ink),
      checkmarkColor: s.ink,
      shape: shape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: s.page,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: accent.base,
      indicatorColor: accent.strong,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => t.labelMedium?.copyWith(
          fontSize: 14,
          color: states.contains(WidgetState.selected)
              ? Colors.white
              : const Color(0xFFB4C0D4),
          fontWeight: FontWeight.w600,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? Brand.midnight
              : const Color(0xFFB4C0D4),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // Lifted off a dark page, which would otherwise swallow it.
      backgroundColor: dark ? s.tint : accent.base,
      contentTextStyle: TextStyle(color: Colors.white, fontFamily: 'Figtree'),
      actionTextColor: accent.soft,
    ),
  );
}
