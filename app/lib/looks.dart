// The looks and title fonts a student can pick in Settings, and which ones
// are in use. Pink lemonade with handwritten titles is what everyone starts
// with; the others are for people who want something quieter or just
// different. theme.dart turns the chosen look into the app's theme.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A colour scheme. The hero and accent colours and the ink on them are the
/// same in light and dark, as in the logo; only the page around them changes.
/// The ink [onHero] is used on both, so a look's hero and accent are either
/// both light or both dark.
class Look {
  const Look({
    required this.id,
    required this.name,
    required this.note,
    required this.hero,
    required this.onHero,
    required this.onHeroMuted,
    required this.accent,
    required this.accentDeep,
    required this.edge,
    required this.heroText,
    required this.rule,
    required this.ruleDark,
    required this.page,
    required this.card,
    required this.ink,
    required this.ink2,
    required this.primary,
    required this.onPrimary,
    required this.pageDark,
    required this.cardDark,
    required this.inkDark,
    required this.ink2Dark,
    required this.primaryDark,
    required this.onPrimaryDark,
    this.stroke = 2,
    this.hard = true,
  });

  final String id;
  final String name;

  /// One line under the name in the picker.
  final String note;

  /// The Now card and the other raised cards.
  final Color hero;
  final Color onHero;
  final Color onHeroMuted;

  /// Buttons, the selected tab, switches that are on.
  final Color accent;
  final Color accentDeep;

  /// The outline of anything filled with the hero or the accent colour.
  final Color edge;

  /// The hero colour dark enough to read as text on the light page.
  final Color heroText;

  /// The outline of cards, buttons and fields, on the light and the dark page.
  final Color rule, ruleDark;

  final Color page, card, ink, ink2, primary, onPrimary;
  final Color pageDark, cardDark, inkDark, ink2Dark, primaryDark, onPrimaryDark;

  /// Outline width: 2 for the sticker looks, 1 for the quiet ones.
  final double stroke;

  /// Raised cards throw a hard black shadow, like a sticker.
  final bool hard;

  /// The accent is too dark to be seen on a dark page.
  bool get accentIsDark => accent.computeLuminance() < 0.2;
  bool get heroIsDark => hero.computeLuminance() < 0.2;
}

const lemonade = Look(
  id: 'lemonade',
  name: 'Pink lemonade',
  note: 'Pink, lemon and black outlines',
  hero: Color(0xFFEC6989),
  onHero: Color(0xFF1A1113),
  onHeroMuted: Color(0xFF3D1520),
  accent: Color(0xFFFAE474),
  accentDeep: Color(0xFFE5BE12),
  edge: Color(0xFF1A1113),
  heroText: Color(0xFFB8355A),
  rule: Color(0xFF1A1113),
  ruleDark: Color(0xFF000000),
  page: Color(0xFFFFD3E0),
  card: Color(0xFFFFF5F8),
  ink: Color(0xFF1A1113),
  ink2: Color(0xFF5E2E3C),
  primary: Color(0xFF1A1113),
  onPrimary: Color(0xFFFAE474),
  pageDark: Color(0xFF1C0E14),
  cardDark: Color(0xFF2A1720),
  inkDark: Color(0xFFFCEAF0),
  ink2Dark: Color(0xFFD8A9B9),
  primaryDark: Color(0xFFFAE474),
  onPrimaryDark: Color(0xFF1A1113),
);

const _lemon = Look(
  id: 'lemon',
  name: 'Lemon',
  note: 'Yellow first, pink second',
  hero: Color(0xFFFFE14D),
  onHero: Color(0xFF1E1B10),
  onHeroMuted: Color(0xFF4A4420),
  accent: Color(0xFFF58CA6),
  accentDeep: Color(0xFFC94468),
  edge: Color(0xFF1E1B10),
  heroText: Color(0xFF7A6200),
  rule: Color(0xFF1E1B10),
  ruleDark: Color(0xFF000000),
  page: Color(0xFFFFF4C2),
  card: Color(0xFFFFFCEE),
  ink: Color(0xFF1E1B10),
  ink2: Color(0xFF5C5326),
  primary: Color(0xFF1E1B10),
  onPrimary: Color(0xFFFFE14D),
  pageDark: Color(0xFF16140A),
  cardDark: Color(0xFF242013),
  inkDark: Color(0xFFFFF8DC),
  ink2Dark: Color(0xFFD6CB94),
  primaryDark: Color(0xFFFFE14D),
  onPrimaryDark: Color(0xFF1E1B10),
);

const _wine = Look(
  id: 'wine',
  name: 'Calm wine',
  note: 'Deep wine on cream, thin lines',
  hero: Color(0xFF7A1F35),
  onHero: Color(0xFFFFF4EA),
  onHeroMuted: Color(0xFFF0CFCF),
  accent: Color(0xFF571327),
  accentDeep: Color(0xFF3A0B18),
  edge: Color(0xFF3A0B18),
  heroText: Color(0xFF7A1F35),
  rule: Color(0xFFD8C6BA),
  ruleDark: Color(0xFF3B2A2E),
  page: Color(0xFFF6EEE6),
  card: Color(0xFFFFFBF6),
  ink: Color(0xFF2A1418),
  ink2: Color(0xFF6E5357),
  primary: Color(0xFF7A1F35),
  onPrimary: Color(0xFFFFF4EA),
  pageDark: Color(0xFF171012),
  cardDark: Color(0xFF22181B),
  inkDark: Color(0xFFF6E9E6),
  ink2Dark: Color(0xFFC9AFB2),
  primaryDark: Color(0xFFF0A9B8),
  onPrimaryDark: Color(0xFF3A0B18),
  stroke: 1,
  hard: false,
);

const _paper = Look(
  id: 'paper',
  name: 'Ink and paper',
  note: 'Navy on off-white, almost no colour',
  hero: Color(0xFF2F3258),
  onHero: Color(0xFFF4F0E6),
  onHeroMuted: Color(0xFFC9C8DC),
  accent: Color(0xFF1E2040),
  accentDeep: Color(0xFF15162E),
  edge: Color(0xFF15162E),
  heroText: Color(0xFF2F3258),
  rule: Color(0xFFCFC8B8),
  ruleDark: Color(0xFF2E3040),
  page: Color(0xFFF1EDE3),
  card: Color(0xFFFBF8F1),
  ink: Color(0xFF1D1E2C),
  ink2: Color(0xFF5B5C6E),
  primary: Color(0xFF2F3258),
  onPrimary: Color(0xFFF4F0E6),
  pageDark: Color(0xFF121319),
  cardDark: Color(0xFF1C1D26),
  inkDark: Color(0xFFECEAE2),
  ink2Dark: Color(0xFFAEB0C2),
  primaryDark: Color(0xFFB9BCF0),
  onPrimaryDark: Color(0xFF15162E),
  stroke: 1,
  hard: false,
);

const _forest = Look(
  id: 'forest',
  name: 'Forest',
  note: 'Dark green on pale sage',
  hero: Color(0xFF1F4D3A),
  onHero: Color(0xFFF3F0E2),
  onHeroMuted: Color(0xFFC4D6CB),
  accent: Color(0xFF163A2A),
  accentDeep: Color(0xFF0E2619),
  edge: Color(0xFF0E2619),
  heroText: Color(0xFF1F4D3A),
  rule: Color(0xFFC6D0C0),
  ruleDark: Color(0xFF29362F),
  page: Color(0xFFEEF1E6),
  card: Color(0xFFFAFBF5),
  ink: Color(0xFF14221B),
  ink2: Color(0xFF51635A),
  primary: Color(0xFF1F4D3A),
  onPrimary: Color(0xFFF3F0E2),
  pageDark: Color(0xFF0F1512),
  cardDark: Color(0xFF18201C),
  inkDark: Color(0xFFE6EEE8),
  ink2Dark: Color(0xFFA9BBB0),
  primaryDark: Color(0xFF9AD4B6),
  onPrimaryDark: Color(0xFF0E2619),
  stroke: 1,
  hard: false,
);

const _sky = Look(
  id: 'sky',
  name: 'Sky',
  note: 'Light blue and sunny yellow',
  hero: Color(0xFF9CCBF5),
  onHero: Color(0xFF0F1B2A),
  onHeroMuted: Color(0xFF2C4560),
  accent: Color(0xFFFFD86B),
  accentDeep: Color(0xFFE0AE1B),
  edge: Color(0xFF0F1B2A),
  heroText: Color(0xFF1F5E96),
  rule: Color(0xFF0F1B2A),
  ruleDark: Color(0xFF000000),
  page: Color(0xFFDCEEFF),
  card: Color(0xFFF6FAFF),
  ink: Color(0xFF0F1B2A),
  ink2: Color(0xFF44586E),
  primary: Color(0xFF0F1B2A),
  onPrimary: Color(0xFFFFD86B),
  pageDark: Color(0xFF0D141C),
  cardDark: Color(0xFF17212C),
  inkDark: Color(0xFFE8F1FA),
  ink2Dark: Color(0xFFA6B8CB),
  primaryDark: Color(0xFFFFD86B),
  onPrimaryDark: Color(0xFF0F1B2A),
);

/// The looks that are always there, in the order the picker shows them.
const builtInLooks = [lemonade, _lemon, _sky, _wine, _paper, _forest];

/// The id of the look made from the phone's own colours.
const phoneLookId = 'phone';

/// The look made from the colours Android takes from the wallpaper
/// (Android 12 and later). [c] holds them by tone, as cookie_bridge's
/// phoneColors gives them; null when a tone is missing.
Look? phoneLook(Map<String, int>? c) {
  if (c == null) return null;
  Color? at(String k) => c[k] == null ? null : Color(c[k]!);
  final hero = at('a1_200'),
      accent = at('a3_200'),
      deep = at('a3_400'),
      strong = at('a1_600'),
      strongDark = at('a1_800'),
      n10 = at('n1_10'),
      n50 = at('n1_50'),
      n800 = at('n1_800'),
      n900 = at('n1_900'),
      v200 = at('n2_200'),
      v300 = at('n2_300'),
      v700 = at('n2_700');
  if ([
    hero,
    accent,
    deep,
    strong,
    strongDark,
    n10,
    n50,
    n800,
    n900,
    v200,
    v300,
    v700
  ].contains(null)) {
    return null;
  }
  return Look(
    id: phoneLookId,
    name: 'Match my phone',
    note: 'Colours from your wallpaper',
    hero: hero!,
    onHero: n900!,
    onHeroMuted: v700!,
    accent: accent!,
    accentDeep: deep!,
    edge: v700,
    heroText: strong!,
    rule: v300!,
    ruleDark: v700,
    page: n50!,
    card: n10!,
    ink: n900,
    ink2: v700,
    primary: strong,
    onPrimary: Colors.white,
    pageDark: n900,
    cardDark: n800!,
    inkDark: n50,
    ink2Dark: v200!,
    primaryDark: hero,
    onPrimaryDark: strongDark!,
    stroke: 1,
    hard: false,
  );
}

/// How titles, big numbers and buttons are lettered.
class TitleFont {
  const TitleFont(this.id, this.name, this.note, this.family, this.body,
      {this.weight = FontWeight.w400, this.scale = 1, this.spacing = 0});
  final String id;
  final String name;
  final String note;

  /// Null is the phone's own font.
  final String? family;

  /// The font of everything read in sentences.
  final String? body;
  final FontWeight weight;

  /// Sizes in the app were chosen for the handwritten font, which runs
  /// small; the others are set this much smaller to take the same room.
  final double scale;
  final double spacing;
}

const handwritten = TitleFont(
    'hand', 'Handwritten', 'Schoolbell, as on the logo', 'Schoolbell', 'Geist');

const titleFonts = [
  handwritten,
  TitleFont('clean', 'Clean', 'Plain and easy to read', 'Geist', 'Geist',
      weight: FontWeight.w700, scale: 0.8, spacing: -0.4),
  TitleFont('round', 'Rounded', 'Soft and friendly', 'VarelaRound', 'Geist',
      scale: 0.82, spacing: -0.2),
  TitleFont(
      'serif', 'Classic', 'Like a newspaper heading', 'DMSerifDisplay', 'Geist',
      scale: 0.86),
  TitleFont('phone', "Phone's own", 'The font the rest of your phone uses',
      null, null,
      weight: FontWeight.w700, scale: 0.8, spacing: -0.3),
];

/// Light, dark, or whatever the phone is set to.
const themeModes = {
  'system': ThemeMode.system,
  'light': ThemeMode.light,
  'dark': ThemeMode.dark,
};

/// What is in use now. Read through Brand in theme.dart.
Look currentLook = lemonade;
TitleFont currentFont = handwritten;
ThemeMode currentMode = ThemeMode.system;

/// Counts up whenever the look, font or mode changes; the app listens.
final lookChanged = ValueNotifier<int>(0);

Map<String, int>? _phoneColors(SharedPreferences prefs) {
  try {
    final raw = jsonDecode(prefs.getString('phone_colors') ?? '') as Map;
    return {for (final e in raw.entries) '${e.key}': (e.value as num).toInt()};
  } catch (_) {
    return null;
  }
}

/// The looks this phone can show: the built-in ones, and its own colours
/// when it has them.
List<Look> looksFor(SharedPreferences prefs) {
  final own = phoneLook(_phoneColors(prefs));
  return [...builtInLooks, if (own != null) own];
}

/// Remembers the phone's wallpaper colours (null: it has none to give).
Future<void> savePhoneColors(
    SharedPreferences prefs, Map<String, int>? colors) async {
  final old = prefs.getString('phone_colors');
  final now = colors == null ? null : jsonEncode(colors);
  if (old == now) return;
  now == null
      ? await prefs.remove('phone_colors')
      : await prefs.setString('phone_colors', now);
  // The wallpaper changed while "Match my phone" is on: follow it.
  if (prefs.getString('look') == phoneLookId) applyLooks(prefs);
}

/// Puts the saved choices in use. Anything unknown falls back to the
/// starting look, font and mode.
void applyLooks(SharedPreferences prefs) {
  final id = prefs.getString('look');
  final font = prefs.getString('title_font');
  currentLook =
      looksFor(prefs).firstWhere((l) => l.id == id, orElse: () => lemonade);
  currentFont =
      titleFonts.firstWhere((f) => f.id == font, orElse: () => handwritten);
  currentMode = themeModes[prefs.getString('theme_mode')] ?? ThemeMode.system;
  lookChanged.value++;
}

Future<void> chooseLook(SharedPreferences prefs, String id) async {
  await prefs.setString('look', id);
  applyLooks(prefs);
}

Future<void> chooseFont(SharedPreferences prefs, String id) async {
  await prefs.setString('title_font', id);
  applyLooks(prefs);
}

Future<void> chooseMode(SharedPreferences prefs, String id) async {
  await prefs.setString('theme_mode', id);
  applyLooks(prefs);
}
