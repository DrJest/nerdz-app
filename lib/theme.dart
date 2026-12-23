import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Colours of the Nerdz Minimal template (tpl/1), dark by default like the website.
class NerdzColors extends ThemeExtension<NerdzColors> {
  const new({
    required this.muted,
    required this.border,
    required this.good,
    required this.bad,
    required this.news,
    required this.quoteBg,
    required this.codeBg,
  });

  final Color muted;
  final Color border;
  final Color good;
  final Color bad;
  final Color news;
  final Color quoteBg;
  final Color codeBg;

  static const light = NerdzColors(
    muted: Color(0xff666d7c),
    border: Color(0xffe3e6eb),
    good: Color(0xff1a7d36),
    bad: Color(0xffcf222e),
    news: Color(0xff946219),
    quoteBg: Color(0xfff7f8fa),
    codeBg: Color(0xfff3f4f6),
  );

  static const dark = NerdzColors(
    muted: Color(0xff8d95a3),
    border: Color(0xff2a2f38),
    good: Color(0xff4ac26b),
    bad: Color(0xffff6b6b),
    news: Color(0xffe3b341),
    quoteBg: Color(0xff1b1f26),
    codeBg: Color(0xff12151a),
  );

  @override
  NerdzColors copyWith() => this;

  @override
  NerdzColors lerp(ThemeExtension<NerdzColors>? other, double t) => t < .5 ? this : (other as NerdzColors? ?? this);
}

/// The font families of the system, on Linux: main asks the runner for them.
final installedFonts = <String>{};

/// The first of [fonts] that is installed, then the emojis, then the others. The font that the
/// engine picks by itself for the emojis can be one that it does not draw. The other fonts have
/// some in black and white, and the font of the emojis has digits and spaces: so it is the second.
List<String> _withEmojis(List<String> fonts) => [
  fonts.firstWhere(installedFonts.contains, orElse: () => fonts.first),
  'Noto Color Emoji',
  ...fonts,
];

/// The font of the text on Linux: the one of Material, or the ones Flutter takes in its place.
List<String> get _linuxFonts => _withEmojis(const [
  'Roboto',
  'Ubuntu',
  'Adwaita Sans',
  'Cantarell',
  'Noto Sans',
  'Liberation Sans',
  'Arial',
  // it has emojis of its own
  'DejaVu Sans',
]);

/// The font of the code on Linux: what the engine takes for "monospace" there is not the font set
/// in the desktop, and can be a bad one.
List<String> get _linuxCodeFonts => _withEmojis(const [
  'Noto Sans Mono',
  'DejaVu Sans Mono',
  'Roboto Mono',
  'Cascadia Code',
  'Cascadia Mono',
  'JetBrains Mono',
  'Source Code Pro',
  'Hack',
  'Fira Code',
  'Adwaita Mono',
  'Ubuntu Mono',
  'Liberation Mono',
  'monospace',
]);

bool get _isLinux => defaultTargetPlatform == TargetPlatform.linux;

/// The font of the code.
TextStyle get monospace {
  if (!_isLinux) return const TextStyle(fontFamily: 'monospace');
  final [first, ...others] = _linuxCodeFonts;
  return TextStyle(fontFamily: first, fontFamilyFallback: others);
}

extension NerdzTheme on BuildContext {
  NerdzColors get nc => Theme.of(this).extension<NerdzColors>()!;
}

ThemeData buildTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final accent = dark ? const Color(0xff6ea2ff) : const Color(0xff2363ec);
  final bg = dark ? const Color(0xff0f1115) : const Color(0xfff5f6f8);
  final surface = dark ? const Color(0xff171a20) : Colors.white;
  final text = dark ? const Color(0xffe7e9ee) : const Color(0xff16181d);
  final colors = dark ? NerdzColors.dark : NerdzColors.light;

  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xff0f1115) : Colors.white,
    surface: surface,
    onSurface: text,
    error: colors.bad,
    outlineVariant: colors.border,
  );

  return ThemeData(
    useMaterial3: true,
    fontFamily: _isLinux ? _linuxFonts.first : null,
    fontFamilyFallback: _isLinux ? _linuxFonts.sublist(1) : null,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    extensions: [colors],
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: Border(bottom: BorderSide(color: colors.border)),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.border),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: .16),
      height: 64,
    ),
    dividerTheme: DividerThemeData(color: colors.border, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: colors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: colors.border),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    chipTheme: ChipThemeData(side: BorderSide(color: colors.border)),
  );
}
