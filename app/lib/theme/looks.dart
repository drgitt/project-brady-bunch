import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import '../models/agent.dart';

/// The ten selectable looks from the prototype. Calm (look 6) is the default.
enum LookId { base, terminal, swiss, glass, brutal, cockpit, calm, tonal, fluent, neon }

/// How panels are drawn. Each look picks one; [Panel] does the drawing.
enum SurfaceStyle { flat, dashed, rule, glass, hardShadow, brackets, raised, tonal, fluent, glow }

class LookPalette {
  const LookPalette({
    required this.ground,
    required this.panel,
    required this.panel2,
    required this.line,
    required this.line2,
    required this.ink,
    required this.ink2,
    required this.ink3,
    required this.accent,
    required this.accentInk,
    required this.run,
    required this.wait,
    required this.err,
    required this.done,
    required this.idle,
    required this.brightness,
  });

  final Color ground, panel, panel2, line, line2, ink, ink2, ink3, accent, accentInk;
  final Color run, wait, err, done, idle;
  final Brightness brightness;
}

class Look {
  const Look({
    required this.id,
    required this.name,
    required this.description,
    required this.swatches,
    required this.palette,
    this.lightPalette,
    required this.displayFont,
    required this.bodyFont,
    this.monoFont = 'JetBrains Mono',
    this.radius = 12,
    this.buttonRadius = 8,
    this.surface = SurfaceStyle.flat,
    this.upperHeads = true,
    this.scanlines = false,
    this.groundGradient,
    this.shadowDark,
    this.shadowLight,
    this.tileFills,
  });

  final LookId id;
  final String name;
  final String description;
  final List<Color> swatches;
  final LookPalette palette;

  /// Only the base look follows the system light/dark setting.
  final LookPalette? lightPalette;
  final String? displayFont, bodyFont;
  final String monoFont;
  final double radius, buttonRadius;
  final SurfaceStyle surface;
  final bool upperHeads;
  final bool scanlines;
  final Gradient? groundGradient;
  final Color? shadowDark, shadowLight;

  /// Per-tile background colours (Bold blocks).
  final List<Color>? tileFills;

  int get number => id.index;
  String get numberLabel => id == LookId.base ? 'base' : '$number';

  LookPalette paletteFor(Brightness platform) =>
      platform == Brightness.light && lightPalette != null ? lightPalette! : palette;

  /// When false, fonts come from the platform. Tests turn this off so they
  /// don't try to download fonts.
  static bool useGoogleFonts = true;

  TextStyle _font(String? family, TextStyle base) {
    if (family == null || !useGoogleFonts) return base;
    try {
      return GoogleFonts.getFont(family, textStyle: base);
    } catch (_) {
      return base;
    }
  }

  TextStyle display(TextStyle base) => _font(displayFont, base);
  TextStyle body(TextStyle base) => _font(bodyFont, base);
  TextStyle mono(TextStyle base) => _font(monoFont, base.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));

  static Look byId(LookId id) => all[id.index];

  static const _controlDark = LookPalette(
    ground: Color(0xFF0B0E14),
    panel: Color(0xFF121722),
    panel2: Color(0xFF171D2A),
    line: Color(0xFF232B3B),
    line2: Color(0xFF2E3850),
    ink: Color(0xFFE7ECF5),
    ink2: Color(0xFF9AA6BD),
    ink3: Color(0xFF6A7590),
    accent: Color(0xFF8FB8FF),
    accentInk: Color(0xFF0B1220),
    run: Color(0xFF5CC8FF),
    wait: Color(0xFFFFB547),
    err: Color(0xFFFF6B6B),
    done: Color(0xFF4FD18B),
    idle: Color(0xFF7D879C),
    brightness: Brightness.dark,
  );
  static const _controlLight = LookPalette(
    ground: Color(0xFFF3F5F9),
    panel: Color(0xFFFFFFFF),
    panel2: Color(0xFFF7F8FB),
    line: Color(0xFFE1E5EE),
    line2: Color(0xFFCFD6E3),
    ink: Color(0xFF141A26),
    ink2: Color(0xFF4D5870),
    ink3: Color(0xFF7C869B),
    accent: Color(0xFF2F6FDF),
    accentInk: Color(0xFFFFFFFF),
    run: Color(0xFF0B8FD1),
    wait: Color(0xFFC77A00),
    err: Color(0xFFD63B3B),
    done: Color(0xFF1D9A5A),
    idle: Color(0xFF7A8396),
    brightness: Brightness.light,
  );

  static const all = <Look>[
    Look(
      id: LookId.base,
      name: 'Control room',
      description: 'Dark slate with one ice-blue accent. Follows your system light or dark setting.',
      swatches: [Color(0xFF0B0E14), Color(0xFF8FB8FF), Color(0xFFFFB547)],
      palette: _controlDark,
      lightPalette: _controlLight,
      displayFont: 'Sora',
      bodyFont: 'Inter',
    ),
    Look(
      id: LookId.terminal,
      name: 'Terminal',
      description: 'Amber phosphor monospace with scanlines and square edges. Dark only.',
      swatches: [Color(0xFF0C0A07), Color(0xFFFFC266), Color(0xFFFF9A3D)],
      palette: LookPalette(
        ground: Color(0xFF0C0A07),
        panel: Color(0xFF100D08),
        panel2: Color(0xFF15110B),
        line: Color(0xFF3A2E18),
        line2: Color(0xFF5E4822),
        ink: Color(0xFFFFC266),
        ink2: Color(0xFFD39C4A),
        ink3: Color(0xFF8F6C36),
        accent: Color(0xFFFFC266),
        accentInk: Color(0xFF0C0A07),
        run: Color(0xFFFFD98A),
        wait: Color(0xFFFF9A3D),
        err: Color(0xFFFF5F4F),
        done: Color(0xFFD4E38A),
        idle: Color(0xFF7D6A4A),
        brightness: Brightness.dark,
      ),
      displayFont: 'IBM Plex Mono',
      bodyFont: 'IBM Plex Mono',
      monoFont: 'IBM Plex Mono',
      radius: 0,
      buttonRadius: 0,
      surface: SurfaceStyle.dashed,
      scanlines: true,
    ),
    Look(
      id: LookId.swiss,
      name: 'Swiss',
      description: 'White, black rules and one red accent, with big bold numbers.',
      swatches: [Color(0xFFFFFFFF), Color(0xFF0A0A0A), Color(0xFFE30613)],
      palette: LookPalette(
        ground: Color(0xFFFFFFFF),
        panel: Color(0xFFFFFFFF),
        panel2: Color(0xFFF3F3F1),
        line: Color(0xFF111111),
        line2: Color(0xFF111111),
        ink: Color(0xFF0A0A0A),
        ink2: Color(0xFF2B2B2B),
        ink3: Color(0xFF767676),
        accent: Color(0xFFE30613),
        accentInk: Color(0xFFFFFFFF),
        run: Color(0xFF1739FF),
        wait: Color(0xFFFF6A00),
        err: Color(0xFFE30613),
        done: Color(0xFF00894F),
        idle: Color(0xFF9A9A9A),
        brightness: Brightness.light,
      ),
      displayFont: 'Archivo',
      bodyFont: 'Archivo',
      radius: 0,
      buttonRadius: 0,
      surface: SurfaceStyle.rule,
    ),
    Look(
      id: LookId.glass,
      name: 'Glass',
      description: 'Frosted panels floating over a colour field.',
      swatches: [Color(0xFF2B4BD1), Color(0xFF0FA3A3), Color(0xFF9FE7FF)],
      palette: LookPalette(
        ground: Color(0xFF0A1020),
        panel: Color(0x12FFFFFF),
        panel2: Color(0xB8121A30),
        line: Color(0x21FFFFFF),
        line2: Color(0x3DFFFFFF),
        ink: Color(0xFFF3F7FF),
        ink2: Color(0xBDE4ECFF),
        ink3: Color(0x80D6E2FF),
        accent: Color(0xFF9FE7FF),
        accentInk: Color(0xFF04202B),
        run: Color(0xFF7FD8FF),
        wait: Color(0xFFFFCF70),
        err: Color(0xFFFF8C9A),
        done: Color(0xFF7FF0C0),
        idle: Color(0xFFA6B0C8),
        brightness: Brightness.dark,
      ),
      displayFont: 'Outfit',
      bodyFont: 'Outfit',
      radius: 20,
      buttonRadius: 999,
      surface: SurfaceStyle.glass,
      groundGradient: RadialGradient(
        center: Alignment(-0.7, -0.8),
        radius: 1.4,
        colors: [Color(0xFF2B4BD1), Color(0xFF14246A), Color(0xFF0A1020), Color(0xFF3A1460)],
        stops: [0, .35, .7, 1],
      ),
    ),
    Look(
      id: LookId.brutal,
      name: 'Bold blocks',
      description: 'Thick black outlines, hard shadows and candy-coloured stat blocks.',
      swatches: [Color(0xFFFFE14D), Color(0xFFFF4FA3), Color(0xFF000000)],
      palette: LookPalette(
        ground: Color(0xFFF4F1FF),
        panel: Color(0xFFFFFFFF),
        panel2: Color(0xFFFFF7C2),
        line: Color(0xFF000000),
        line2: Color(0xFF000000),
        ink: Color(0xFF000000),
        ink2: Color(0xFF1D1D1D),
        ink3: Color(0xFF555555),
        accent: Color(0xFFFF4FA3),
        accentInk: Color(0xFF000000),
        run: Color(0xFF0057FF),
        wait: Color(0xFFFF8A00),
        err: Color(0xFFFF2E2E),
        done: Color(0xFF00A651),
        idle: Color(0xFF777777),
        brightness: Brightness.light,
      ),
      displayFont: 'Space Grotesk',
      bodyFont: 'Space Grotesk',
      radius: 6,
      buttonRadius: 6,
      surface: SurfaceStyle.hardShadow,
      tileFills: [Color(0xFFC7F0FF), Color(0xFFFFE14D), Color(0xFFFFC2DC), Color(0xFFC8F7B0), Color(0xFFE3D4FF)],
    ),
    Look(
      id: LookId.cockpit,
      name: 'Cockpit',
      description: 'Avionics HUD: condensed type, corner brackets and segmented gauges.',
      swatches: [Color(0xFF0A1012), Color(0xFF38EAFF), Color(0xFFFFC93D)],
      palette: LookPalette(
        ground: Color(0xFF0A1012),
        panel: Color(0xFF0E171A),
        panel2: Color(0xFF0C1417),
        line: Color(0xFF1D3638),
        line2: Color(0xFF2D5658),
        ink: Color(0xFFD8FBFF),
        ink2: Color(0xFF8CCBD1),
        ink3: Color(0xFF57878D),
        accent: Color(0xFF38EAFF),
        accentInk: Color(0xFF00181B),
        run: Color(0xFF38EAFF),
        wait: Color(0xFFFFC93D),
        err: Color(0xFFFF4D6D),
        done: Color(0xFF66E0A0),
        idle: Color(0xFF5A777C),
        brightness: Brightness.dark,
      ),
      displayFont: 'Rajdhani',
      bodyFont: 'Rajdhani',
      radius: 2,
      buttonRadius: 2,
      surface: SurfaceStyle.brackets,
    ),
    Look(
      id: LookId.calm,
      name: 'Calm',
      description: 'Soft raised surfaces, rounded shapes and pastel status colours.',
      swatches: [Color(0xFFE9EBF2), Color(0xFF7A86FF), Color(0xFF4FBF98)],
      palette: LookPalette(
        ground: Color(0xFFE9EBF2),
        panel: Color(0xFFE9EBF2),
        panel2: Color(0xFFE3E6EE),
        line: Color(0xFFD9DCE6),
        line2: Color(0xFFCDD1DD),
        ink: Color(0xFF373C55),
        ink2: Color(0xFF676D8D),
        ink3: Color(0xFF999FBA),
        accent: Color(0xFF7A86FF),
        accentInk: Color(0xFFFFFFFF),
        run: Color(0xFF5F9DFF),
        wait: Color(0xFFEE9C55),
        err: Color(0xFFEC6A7B),
        done: Color(0xFF4FBF98),
        idle: Color(0xFFA2A7BE),
        brightness: Brightness.light,
      ),
      displayFont: 'Nunito',
      bodyFont: 'Nunito',
      radius: 22,
      buttonRadius: 14,
      surface: SurfaceStyle.raised,
      upperHeads: false,
      shadowDark: Color(0xFFC8CBD6),
      shadowLight: Color(0xFFFFFFFF),
    ),
    Look(
      id: LookId.tonal,
      name: 'Pixel tonal',
      description: 'Tonal greens, pill buttons and very round cards, Android style.',
      swatches: [Color(0xFFF3FBF6), Color(0xFF1B6B52), Color(0xFFCFE9DC)],
      palette: LookPalette(
        ground: Color(0xFFF3FBF6),
        panel: Color(0xFFE2EFE8),
        panel2: Color(0xFFD6E8DE),
        line: Color(0xFFC3D6CC),
        line2: Color(0xFFA9C1B5),
        ink: Color(0xFF151F1A),
        ink2: Color(0xFF3D4A44),
        ink3: Color(0xFF6C7A73),
        accent: Color(0xFF1B6B52),
        accentInk: Color(0xFFFFFFFF),
        run: Color(0xFF00658F),
        wait: Color(0xFF875A00),
        err: Color(0xFFBA1A1A),
        done: Color(0xFF1B6B52),
        idle: Color(0xFF6C7A73),
        brightness: Brightness.light,
      ),
      displayFont: 'Figtree',
      bodyFont: 'Figtree',
      radius: 26,
      buttonRadius: 999,
      surface: SurfaceStyle.tonal,
      upperHeads: false,
    ),
    Look(
      id: LookId.fluent,
      name: 'Windows native',
      description: 'Mica-style background, Segoe type and small radii, at home on Windows 11.',
      swatches: [Color(0xFFF3F3F3), Color(0xFF005FB8), Color(0xFFFFFFFF)],
      palette: LookPalette(
        ground: Color(0xFFF3F3F3),
        panel: Color(0xC7FFFFFF),
        panel2: Color(0xFFFAFAFA),
        line: Color(0xFFE5E5E5),
        line2: Color(0xFFD1D1D1),
        ink: Color(0xFF1B1B1B),
        ink2: Color(0xFF5C5C5C),
        ink3: Color(0xFF8A8A8A),
        accent: Color(0xFF005FB8),
        accentInk: Color(0xFFFFFFFF),
        run: Color(0xFF005FB8),
        wait: Color(0xFF9D5D00),
        err: Color(0xFFC42B1C),
        done: Color(0xFF0F7B0F),
        idle: Color(0xFF8A8A8A),
        brightness: Brightness.light,
      ),
      // Null = the platform font, which is Segoe UI Variable on Windows.
      displayFont: null,
      bodyFont: null,
      monoFont: 'JetBrains Mono',
      radius: 8,
      buttonRadius: 4,
      surface: SurfaceStyle.fluent,
      upperHeads: false,
      groundGradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFEEF1F7), Color(0xFFF6F3F1), Color(0xFFEEF3F2)],
      ),
    ),
    Look(
      id: LookId.neon,
      name: 'Neon',
      description: 'Synthwave grid, glowing numbers and a pink-to-cyan wordmark.',
      swatches: [Color(0xFF0C0517), Color(0xFFFF3DB4), Color(0xFF3DF2FF)],
      palette: LookPalette(
        ground: Color(0xFF0C0517),
        panel: Color(0xFF150A26),
        panel2: Color(0xFF1B0E32),
        line: Color(0xFF3A1D5E),
        line2: Color(0xFF5E2F91),
        ink: Color(0xFFF7ECFF),
        ink2: Color(0xFFCDAAF2),
        ink3: Color(0xFF8C6BB8),
        accent: Color(0xFFFF3DB4),
        accentInk: Color(0xFF1A0010),
        run: Color(0xFF3DF2FF),
        wait: Color(0xFFFFD43D),
        err: Color(0xFFFF3D6E),
        done: Color(0xFF5CF5B0),
        idle: Color(0xFF7B6A9C),
        brightness: Brightness.dark,
      ),
      displayFont: 'Orbitron',
      bodyFont: 'Outfit',
      radius: 10,
      buttonRadius: 8,
      surface: SurfaceStyle.glow,
    ),
  ];
}

/// The resolved look for the current subtree: look + palette for the
/// current platform brightness.
class LookScope extends InheritedWidget {
  const LookScope({super.key, required this.look, required this.palette, required super.child});

  final Look look;
  final LookPalette palette;

  static LookScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<LookScope>()!;

  Color status(AgentStatus s) => switch (s) {
    AgentStatus.running => palette.run,
    AgentStatus.waiting => palette.wait,
    AgentStatus.error => palette.err,
    AgentStatus.done => palette.done,
    _ => palette.idle,
  };

  @override
  bool updateShouldNotify(LookScope old) => old.look != look || old.palette != palette;
}
