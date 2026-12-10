// Settings > Look: pick the colours, light or dark, and the font of titles.
// Every choice shows on the spot, on this screen and the ones behind it.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crony_ui.dart';
import 'log.dart';
import 'looks.dart';
import 'motion.dart';
import 'theme.dart';
import 'usage.dart';

/// "Pink lemonade · Handwritten", for the row in Settings.
String lookLine() => '${currentLook.name} · ${currentFont.name}';

class LookScreen extends StatefulWidget {
  const LookScreen({super.key, required this.prefs});
  final SharedPreferences prefs;

  @override
  State<LookScreen> createState() => _LookScreenState();
}

class _LookScreenState extends State<LookScreen> {
  SharedPreferences get prefs => widget.prefs;

  @override
  void initState() {
    super.initState();
    countScreen(prefs, 'look');
  }

  Future<void> _look(Look l) async {
    if (l.id == currentLook.id) return;
    await chooseLook(prefs, l.id);
    logEvent(prefs, 'look', l.id);
  }

  Future<void> _font(TitleFont f) async {
    if (f.id == currentFont.id) return;
    await chooseFont(prefs, f.id);
    logEvent(prefs, 'title_font', f.id);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final looks = looksFor(prefs);
    final mode = themeModes.entries
        .firstWhere((e) => e.value == currentMode,
            orElse: () => themeModes.entries.first)
        .key;
    return Scaffold(
      appBar: screenBar('Look', subtitle: 'Colours and the font of titles'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 28),
        children: [
          const SectionTitle('Colours'),
          LayoutBuilder(builder: (_, box) {
            const gap = 10.0;
            final w = (box.maxWidth - gap) / 2;
            return Wrap(spacing: gap, runSpacing: gap, children: [
              for (final l in looks)
                SizedBox(
                    width: w,
                    child: LookTile(
                        look: l,
                        on: l.id == currentLook.id,
                        onTap: () => _look(l))),
            ]);
          }),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'system', label: Text('As my phone')),
                ButtonSegment(value: 'light', label: Text('Light')),
                ButtonSegment(value: 'dark', label: Text('Dark')),
              ],
              selected: {mode},
              onSelectionChanged: (s) async {
                await chooseMode(prefs, s.first);
                logEvent(prefs, 'theme_mode', s.first);
              },
            ),
          ),
          const SectionTitle('Titles'),
          TiltCard(
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              for (final (i, f) in titleFonts.indexed) ...[
                if (i > 0) const Divider(indent: 18),
                _FontRow(
                    font: f, on: f.id == currentFont.id, onTap: () => _font(f)),
              ],
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 14, 6, 0),
            child: Text(
                'Text you read in sentences stays in a plain font. The widget '
                'on your home screen stays pink.',
                style: t.textTheme.bodySmall
                    ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}

/// A look shown as a small piece of the app: its page, a raised card with a
/// number on it and a button.
class LookTile extends StatelessWidget {
  const LookTile(
      {super.key, required this.look, required this.on, required this.onTap});
  final Look look;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final l = look;
    final page = dark ? l.pageDark : l.page;
    final ink = dark ? l.inkDark : l.ink;
    final ink2 = dark ? l.ink2Dark : l.ink2;
    final rule = dark ? l.ruleDark : l.rule;
    final mark = dark ? l.primaryDark : l.primary;
    final onMark = dark ? l.onPrimaryDark : l.onPrimary;
    final around = l.hard && dark ? Colors.black : l.edge;
    return Semantics(
      button: true,
      selected: on,
      label: '${l.name}. ${l.note}',
      excludeSemantics: true,
      child: Material(
        color: page,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side:
                BorderSide(color: on ? mark : rule, width: on ? 3 : l.stroke)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                height: 58,
                padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
                decoration: BoxDecoration(
                    color: l.hero,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: around, width: l.stroke),
                    boxShadow: l.hard
                        ? [BoxShadow(color: around, offset: const Offset(2, 3))]
                        : null),
                child: Row(children: [
                  Text('82%', style: Brand.hand(26, color: l.onHero)),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                        color: l.accent,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: around, width: l.stroke)),
                    child: Text('Now', style: Brand.hand(15, color: l.onHero)),
                  ),
                ]),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: Text(l.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                          color: ink)),
                ),
                if (on)
                  Container(
                    width: 20,
                    height: 20,
                    decoration:
                        BoxDecoration(color: mark, shape: BoxShape.circle),
                    child: Icon(Icons.check, size: 14, color: onMark),
                  ),
              ]),
              const SizedBox(height: 2),
              Text(l.note,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, height: 1.3, color: ink2)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _FontRow extends StatelessWidget {
  const _FontRow({required this.font, required this.on, required this.onTap});
  final TitleFont font;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final f = font;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
          child: Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.name,
                        style: TextStyle(
                            fontFamily: f.family,
                            fontSize: 26 * f.scale,
                            fontWeight: f.weight,
                            letterSpacing: f.spacing,
                            height: 1.15,
                            color: t.colorScheme.onSurface)),
                    const SizedBox(height: 2),
                    Text(f.note,
                        style: t.textTheme.bodySmall
                            ?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                  ]),
            ),
            Icon(on ? Icons.check_circle : Icons.circle_outlined,
                color: on ? t.colorScheme.primary : t.colorScheme.outline),
          ]),
        ),
      ),
    );
  }
}
