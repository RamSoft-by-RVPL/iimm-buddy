import 'package:attendance_planner/looks.dart';
import 'package:attendance_planner/looks_ui.dart';
import 'package:attendance_planner/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + 0.05) / ((x > y ? y : x) + 0.05);
}

// A wallpaper palette as a Pixel gives it (a green wallpaper).
const pixel = {
  'a1_200': 0xFFB1D18A,
  'a1_600': 0xFF4C662B,
  'a1_800': 0xFF354E16,
  'a3_200': 0xFFA0D0CB,
  'a3_400': 0xFF6A9A95,
  'n1_10': 0xFFFDFCF5,
  'n1_50': 0xFFF1F1EA,
  'n1_800': 0xFF2F312A,
  'n1_900': 0xFF1A1C16,
  'n2_200': 0xFFC5C8BA,
  'n2_300': 0xFFA9AC9F,
  'n2_700': 0xFF44483D,
};

/// Reads Brand without asking the theme, like most of the app.
class Probe extends StatelessWidget {
  const Probe({super.key});
  static Color? seen;
  static int builds = 0;

  @override
  Widget build(BuildContext context) {
    builds++;
    seen = Brand.pink;
    return const SizedBox();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    currentLook = lemonade;
    currentFont = handwritten;
    currentMode = ThemeMode.system;
  });

  final all = [...builtInLooks, phoneLook(pixel)!];

  test('every look can be read, in light and in dark', () {
    final poor = <String>[];
    for (final l in all) {
      void atLeast(double want, Color text, Color on, String what) {
        final c = contrast(text, on);
        if (c < want) {
          poor.add('${l.name}: $what is ${c.toStringAsFixed(2)}, not $want');
        }
      }

      atLeast(4.5, l.onHero, l.hero, 'text on the hero card');
      atLeast(4.5, l.onHero, l.accent, 'text on a button');
      atLeast(3, l.onHeroMuted, l.hero, 'small text on the hero card');
      for (final (page, card, ink, ink2, primary, onPrimary, mode) in [
        (l.page, l.card, l.ink, l.ink2, l.primary, l.onPrimary, 'light'),
        (
          l.pageDark,
          l.cardDark,
          l.inkDark,
          l.ink2Dark,
          l.primaryDark,
          l.onPrimaryDark,
          'dark'
        ),
      ]) {
        atLeast(7, ink, page, '$mode text on the page');
        atLeast(7, ink, card, '$mode text on a card');
        atLeast(4.5, ink2, page, '$mode small text on the page');
        atLeast(4.5, ink2, card, '$mode small text on a card');
        atLeast(4.5, primary, page, '$mode links and icons on the page');
        atLeast(4.5, onPrimary, primary, '$mode text on the main colour');
      }
      currentLook = l;
      // Used for icons and labels on cards; the pink look's own shade has
      // always been a little under 4.5 on the bare page.
      atLeast(3, Brand.heroOn(false), l.page, 'hero as an icon, light');
      atLeast(4.5, Brand.heroOn(false), l.card, 'hero as text on a card');
      atLeast(4.5, Brand.heroOn(true), l.pageDark, 'hero as text, dark');
      atLeast(4.5, Brand.heroOn(true), l.cardDark, 'hero as text, dark card');
      atLeast(3, Brand.accentOn(true), l.pageDark, 'accent on the dark page');
      atLeast(4.5, l.primaryDark, l.ink, 'the action on a snackbar');
    }
    expect(poor, isEmpty, reason: poor.join('\n'));
  });

  test('the starting look is what the app has always looked like', () {
    expect(currentLook.id, 'lemonade');
    expect(Brand.pink, const Color(0xFFEC6989));
    expect(Brand.lemon, const Color(0xFFFAE474));
    expect(Brand.onPink, const Color(0xFF1A1113));
    final light = appTheme(Brightness.light), dark = appTheme(Brightness.dark);
    expect(light.colorScheme.surface, const Color(0xFFFFD3E0));
    expect(light.colorScheme.primary, const Color(0xFF1A1113));
    expect(light.colorScheme.surfaceContainerLow, const Color(0xFFFFF5F8));
    expect(light.colorScheme.outlineVariant, const Color(0xFFF4B6C9));
    expect(dark.colorScheme.surface, const Color(0xFF1C0E14));
    expect(dark.colorScheme.primary, const Color(0xFFFAE474));
    expect(light.cardTheme.shape,
        isA<RoundedRectangleBorder>().having((s) => s.side.width, 'line', 2));
    final title = Brand.hand(30);
    expect(title.fontFamily, 'Schoolbell');
    expect(title.fontSize, 30);
    expect(title.fontWeight, FontWeight.w400);
    expect(light.textTheme.bodyMedium!.fontFamily, 'Geist');
  });

  test('a theme can be made from every look and font', () {
    for (final l in all) {
      for (final f in titleFonts) {
        currentLook = l;
        currentFont = f;
        for (final b in Brightness.values) {
          final t = appTheme(b);
          expect(t.colorScheme.surface,
              b == Brightness.dark ? l.pageDark : l.page);
          // No family of ours means the one the phone gives.
          const ours = ['Schoolbell', 'Geist', 'VarelaRound', 'DMSerifDisplay'];
          final title = t.textTheme.titleLarge!.fontFamily;
          final body = t.textTheme.bodyMedium!.fontFamily;
          f.family == null
              ? expect(ours, isNot(contains(title)))
              : expect(title, f.family);
          f.body == null
              ? expect(ours, isNot(contains(body)))
              : expect(body, f.body);
          expect(t.textTheme.titleLarge!.fontSize, 24 * f.scale);
        }
      }
    }
  });

  test('ids are unique and the pickers name every choice', () {
    expect(all.map((l) => l.id).toSet().length, all.length);
    expect(titleFonts.map((f) => f.id).toSet().length, titleFonts.length);
    expect(builtInLooks.first, lemonade);
    expect(titleFonts.first, handwritten);
    for (final l in all) {
      expect(l.name, isNotEmpty);
      expect(l.note, isNotEmpty);
    }
  });

  test('the phone look needs every colour it uses', () {
    expect(phoneLook(null), isNull);
    expect(phoneLook({}), isNull);
    for (final k in pixel.keys) {
      expect(phoneLook({...pixel}..remove(k)), isNull, reason: k);
    }
    // Android hands the colours over as signed 32-bit numbers.
    final signed = {
      for (final e in pixel.entries) e.key: e.value - 0x100000000
    };
    expect(phoneLook(signed)!.hero, const Color(0xFFB1D18A));
  });

  test('choices are kept, and a choice that is gone falls back', () async {
    final prefs = await SharedPreferences.getInstance();
    final before = lookChanged.value;
    await chooseLook(prefs, 'wine');
    await chooseFont(prefs, 'serif');
    await chooseMode(prefs, 'dark');
    expect(lookChanged.value, before + 3);
    expect(Brand.pink, const Color(0xFF7A1F35));
    expect(Brand.titleFont, 'DMSerifDisplay');
    expect(currentMode, ThemeMode.dark);
    expect(lookLine(), 'Calm wine · Classic');

    currentLook = lemonade;
    currentFont = handwritten;
    currentMode = ThemeMode.system;
    applyLooks(prefs);
    expect(currentLook.id, 'wine');
    expect(currentFont.id, 'serif');
    expect(currentMode, ThemeMode.dark);

    await prefs.setString('look', 'a look from a later version');
    await prefs.setString('title_font', 'comic');
    await prefs.setString('theme_mode', 'sepia');
    applyLooks(prefs);
    expect(currentLook, lemonade);
    expect(currentFont, handwritten);
    expect(currentMode, ThemeMode.system);
  });

  test('"Match my phone" is offered only where the phone has colours',
      () async {
    final prefs = await SharedPreferences.getInstance();
    expect(looksFor(prefs).map((l) => l.id), isNot(contains(phoneLookId)));
    await savePhoneColors(prefs, pixel);
    expect(looksFor(prefs).last.id, phoneLookId);
    await chooseLook(prefs, phoneLookId);
    expect(Brand.pink, const Color(0xFFB1D18A));

    // A new wallpaper: the look follows it without being picked again.
    final n = lookChanged.value;
    await savePhoneColors(prefs, {...pixel, 'a1_200': 0xFFFFB4A8});
    expect(Brand.pink, const Color(0xFFFFB4A8));
    expect(lookChanged.value, n + 1);

    // The colours are gone (the app moved to an older phone): pink again.
    await savePhoneColors(prefs, null);
    expect(currentLook, lemonade);
  });

  testWidgets('the raised card is a sticker in pink and a soft card in wine',
      (t) async {
    late BoxDecoration d;
    Future<void> draw() => t.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: Builder(builder: (c) {
          d = Brand.sticker(c);
          return const SizedBox();
        })));
    await draw();
    expect(d.color, const Color(0xFFEC6989));
    expect((d.border as Border).top.width, 2);
    expect(d.boxShadow!.single.blurRadius, 0);
    expect(d.boxShadow!.single.offset, const Offset(3, 4));
    currentLook = builtInLooks.firstWhere((l) => l.id == 'wine');
    await draw();
    expect(d.color, const Color(0xFF7A1F35));
    expect((d.border as Border).top.width, 1);
    expect(d.boxShadow!.single.blurRadius, greaterThan(0));
  });

  testWidgets('picking a look redraws widgets that never ask the theme',
      (t) async {
    final prefs = await SharedPreferences.getInstance();
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        theme: appTheme(Brightness.light),
        home: Column(children: [
          const Probe(),
          Expanded(child: LookScreen(prefs: prefs)),
        ])));
    expect(Probe.seen, const Color(0xFFEC6989));
    final builds = Probe.builds;

    // Without the redraw a const widget is never built again.
    currentLook = builtInLooks[1];
    await t.pump();
    expect(Probe.builds, builds);
    currentLook = lemonade;

    lookChanged.addListener(redrawEverything);
    addTearDown(() => lookChanged.removeListener(redrawEverything));
    await t.tap(find.text('Calm wine'));
    await t.pumpAndSettle();
    expect(prefs.getString('look'), 'wine');
    expect(Probe.seen, const Color(0xFF7A1F35));
    expect(Probe.builds, greaterThan(builds));

    await t.tap(find.text('Classic'));
    await t.pumpAndSettle();
    expect(prefs.getString('title_font'), 'serif');
    expect(Brand.hand(20).fontFamily, 'DMSerifDisplay');

    await t.tap(find.text('Dark'));
    await t.pumpAndSettle();
    expect(prefs.getString('theme_mode'), 'dark');
    expect(t.takeException(), isNull);
  });
}
