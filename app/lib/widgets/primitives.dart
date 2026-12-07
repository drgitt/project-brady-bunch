import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../models/agent.dart';
import '../theme/looks.dart';

/// Text helpers bound to the current look.
extension LookText on BuildContext {
  LookScope get lk => LookScope.of(this);
  LookPalette get pal => LookScope.of(this).palette;

  TextStyle body({double size = 13, FontWeight w = FontWeight.w400, Color? c}) =>
      lk.look.body(TextStyle(fontSize: size, fontWeight: w, color: c ?? pal.ink, height: 1.35));
  TextStyle display({double size = 16, FontWeight w = FontWeight.w700, Color? c}) =>
      lk.look.display(TextStyle(fontSize: size, fontWeight: w, color: c ?? pal.ink, height: 1.2));
  TextStyle mono({double size = 12, FontWeight w = FontWeight.w400, Color? c}) =>
      lk.look.mono(TextStyle(fontSize: size, fontWeight: w, color: c ?? pal.ink2));
}

String money(double? v, {String none = 'no cost data'}) => v == null ? none : '\$${v.toStringAsFixed(2)}';

String ago(DateTime t) {
  final s = DateTime.now().difference(t).inSeconds;
  if (s < 60) return '${math.max(0, s)}s ago';
  final m = (s / 60).round();
  return m < 60 ? '${m}m ago' : '${(m / 60).round()}h ago';
}

String hhmm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
String hhmmss(DateTime t) => '${hhmm(t)}:${t.second.toString().padLeft(2, '0')}';

String elapsed(AgentSession s) => s.status == AgentStatus.idle ? '—' : '${s.elapsed.inMinutes}m';

enum PanelKind { card, tile, alert, topic, task, stat }

/// A surface drawn in the current look's style: raised (Calm), hard shadow
/// (Bold blocks), glow (Neon), frosted (Glass), corner brackets (Cockpit)...
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.kind = PanelKind.card,
    this.tone,
    this.fill,
    this.selected = false,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final PanelKind kind;

  /// A status colour that tints the border (waiting, error) or alert body.
  final Color? tone;
  final Color? fill;
  final bool selected;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    final r = BorderRadius.circular(l.radius);
    Color bg = fill ?? p.panel;
    if (kind == PanelKind.alert && tone != null) {
      bg = Color.alphaBlend(tone!.withValues(alpha: l.surface == SurfaceStyle.raised ? .07 : .09), p.panel);
    }
    Color border = tone != null ? Color.lerp(p.line, tone, kind == PanelKind.alert ? .4 : .6)! : p.line;
    if (selected) border = p.accent;
    double bw = selected ? 1.5 : 1;
    List<BoxShadow> shadows = [];

    switch (l.surface) {
      case SurfaceStyle.raised:
        border = selected ? p.accent : Colors.transparent;
        shadows = [
          BoxShadow(color: l.shadowDark!, offset: const Offset(7, 7), blurRadius: 16),
          BoxShadow(color: l.shadowLight!, offset: const Offset(-7, -7), blurRadius: 16),
        ];
      case SurfaceStyle.hardShadow:
        border = Colors.black;
        bw = 2.5;
        shadows = [BoxShadow(color: selected ? p.accent : Colors.black, offset: const Offset(4, 4))];
        if (kind == PanelKind.alert) bg = Colors.white;
      case SurfaceStyle.glow:
        shadows = [
          BoxShadow(
            color: (selected ? p.accent : const Color(0xFFFF3DB4)).withValues(alpha: selected ? .7 : .35),
            blurRadius: 24,
            spreadRadius: -10,
          ),
        ];
      case SurfaceStyle.tonal:
        border = selected ? p.accent : Colors.transparent;
        bw = 2;
      case SurfaceStyle.fluent:
        shadows = [const BoxShadow(color: Color(0x0A000000), offset: Offset(0, 2), blurRadius: 4)];
      case SurfaceStyle.rule:
        // Swiss: no box, a heavy top rule instead.
        return _tap(
          Container(
            padding: padding,
            decoration: BoxDecoration(
              color: kind == PanelKind.alert ? Colors.transparent : bg,
              border: kind == PanelKind.alert
                  ? Border(left: BorderSide(color: tone ?? p.ink, width: 6))
                  : Border(top: BorderSide(color: tone ?? (selected ? p.accent : p.ink), width: 3)),
            ),
            child: child,
          ),
        );
      case SurfaceStyle.glass:
        return _tap(
          ClipRRect(
            borderRadius: r,
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                padding: padding,
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: r,
                  border: Border.all(color: border, width: bw),
                ),
                child: child,
              ),
            ),
          ),
        );
      case SurfaceStyle.brackets:
        return _tap(
          CustomPaint(
            foregroundPainter: _BracketPainter(selected ? p.ink : p.accent),
            child: Container(
              padding: padding,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: r,
                border: tone != null || selected ? Border.all(color: border, width: bw) : null,
              ),
              child: child,
            ),
          ),
        );
      case SurfaceStyle.dashed:
        return _tap(
          CustomPaint(
            painter: _DashedBorderPainter(border, bg),
            child: Padding(padding: padding, child: child),
          ),
        );
      case SurfaceStyle.flat:
        break;
    }

    return _tap(
      Container(
        padding: padding,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: r,
          border: Border.all(color: border, width: bw),
          boxShadow: shadows,
        ),
        child: child,
      ),
    );
  }

  Widget _tap(Widget w) {
    if (onTap == null) return w;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: w),
      ),
    );
  }
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    const k = 12.0;
    canvas.drawPath(
      Path()
        ..moveTo(0, k)
        ..lineTo(0, 0)
        ..lineTo(k, 0),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - k, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width, size.height - k),
      p,
    );
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.color != color;
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter(this.color, this.fill);
  final Color color, fill;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = fill);
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    void dash(Offset a, Offset b) {
      final len = (b - a).distance;
      final dir = (b - a) / len;
      for (double d = 0; d < len; d += 6) {
        canvas.drawLine(a + dir * d, a + dir * math.min(d + 3, len), p);
      }
    }

    final w = size.width - .5, h = size.height - .5;
    dash(const Offset(.5, .5), Offset(w, .5));
    dash(Offset(w, .5), Offset(w, h));
    dash(Offset(w, h), Offset(.5, h));
    dash(Offset(.5, h), const Offset(.5, .5));
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color || old.fill != fill;
}

/// Agent monogram tile with a status dot.
class MonoTile extends StatelessWidget {
  const MonoTile(this.session, {super.key, this.size = 34});
  final AgentSession session;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final hue = Color(session.agent.hue);
    final outlined = l.id == LookId.terminal || l.id == LookId.cockpit;
    final round = l.id == LookId.glass || l.id == LookId.tonal;
    final radius = l.radius == 0
        ? 0.0
        : round
        ? size / 2
        : l.id == LookId.calm
        ? 16.0
        : math.min(9.0, l.radius);
    final c = context.lk.status(session.status);
    return SizedBox(
      width: size + 3,
      height: size + 3,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: outlined ? Colors.transparent : hue,
              borderRadius: BorderRadius.circular(radius),
              border: outlined
                  ? Border.all(color: l.id == LookId.cockpit ? context.pal.accent : context.pal.ink2, width: 1.5)
                  : l.surface == SurfaceStyle.hardShadow
                  ? Border.all(color: Colors.black, width: 2)
                  : null,
            ),
            child: Text(
              session.agent.mono,
              style: context.display(
                size: size * .36,
                c: outlined
                    ? (l.id == LookId.cockpit ? context.pal.accent : context.pal.ink)
                    : l.surface == SurfaceStyle.hardShadow
                    ? Colors.black
                    : Colors.white,
              ),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                color: c,
                shape: l.radius == 0 ? BoxShape.rectangle : BoxShape.circle,
                border: Border.all(color: context.pal.panel.withValues(alpha: 1), width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, required this.color});

  StatusPill.of(AgentStatus s, BuildContext context, {Key? key})
    : this(key: key, label: s.label, color: context.lk.status(s));

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final bare = l.id == LookId.terminal || l.id == LookId.swiss;
    final text = l.id == LookId.terminal ? '[${label.toUpperCase()}]' : (bare ? label.toUpperCase() : label);
    final style = context.body(
      size: 11,
      w: FontWeight.w700,
      c: l.surface == SurfaceStyle.hardShadow ? Colors.black : color,
    );
    if (bare) return Text(text, style: style.copyWith(letterSpacing: .5));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: l.surface == SurfaceStyle.hardShadow
            ? Colors.white
            : l.id == LookId.cockpit
            ? Colors.transparent
            : color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(l.id == LookId.cockpit ? 2 : 999),
        border: l.surface == SurfaceStyle.hardShadow
            ? Border.all(color: Colors.black, width: 2)
            : l.id == LookId.cockpit
            ? Border.all(color: color)
            : null,
        boxShadow: l.surface == SurfaceStyle.glow
            ? [BoxShadow(color: color.withValues(alpha: .5), blurRadius: 10, spreadRadius: -3)]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(text, style: style),
        ],
      ),
    );
  }
}

class ProgressBar extends StatelessWidget {
  const ProgressBar({super.key, required this.value, required this.color});
  final double value; // 0..1
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    final h = switch (l.surface) {
      SurfaceStyle.raised => 8.0,
      SurfaceStyle.hardShadow => 10.0,
      SurfaceStyle.fluent => 3.0,
      _ => l.id == LookId.cockpit ? 6.0 : 5.0,
    };
    final segmented = l.id == LookId.terminal || l.id == LookId.cockpit;
    final r = BorderRadius.circular(l.radius == 0 || segmented ? 0 : h);
    return Semantics(
      value: '${(value * 100).round()}%',
      child: Container(
        height: h,
        decoration: BoxDecoration(
          color: l.surface == SurfaceStyle.hardShadow ? Colors.white : (segmented ? null : p.line),
          borderRadius: r,
          border: l.surface == SurfaceStyle.hardShadow ? Border.all(color: Colors.black, width: 2) : null,
          boxShadow: l.surface == SurfaceStyle.raised
              ? [BoxShadow(color: l.shadowDark!, offset: const Offset(1, 1), blurRadius: 2)]
              : null,
        ),
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth * value.clamp(0, 1);
            if (segmented) {
              return CustomPaint(size: Size(c.maxWidth, h), painter: _SegPainter(value, color, p.line));
            }
            return Align(
              alignment: Alignment.centerLeft,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOut,
                width: w,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: r,
                  boxShadow: l.surface == SurfaceStyle.glow || l.surface == SurfaceStyle.glass
                      ? [BoxShadow(color: color, blurRadius: 8)]
                      : null,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _SegPainter extends CustomPainter {
  _SegPainter(this.v, this.on, this.off);
  final double v;
  final Color on, off;
  @override
  void paint(Canvas canvas, Size s) {
    const seg = 6.0, gap = 2.0;
    for (double x = 0; x < s.width; x += seg + gap) {
      final filled = x < s.width * v;
      canvas.drawRect(Rect.fromLTWH(x, 0, math.min(seg, s.width - x), s.height), Paint()..color = filled ? on : off);
    }
  }

  @override
  bool shouldRepaint(_SegPainter o) => o.v != v || o.on != on;
}

class SectionHead extends StatelessWidget {
  const SectionHead(this.text, {super.key, this.count});
  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    final upper = l.upperHeads;
    Widget t = Text(
      (l.id == LookId.terminal ? '// ' : '') + (upper ? text.toUpperCase() : text),
      style: context
          .display(
            size: upper ? (l.id == LookId.neon ? 10 : 12) : 14,
            w: upper ? FontWeight.w600 : FontWeight.w800,
            c: l.id == LookId.neon ? p.accent : (upper ? p.ink3 : p.ink2),
          )
          .copyWith(letterSpacing: upper ? (l.id == LookId.neon ? 2 : 1) : 0),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        t,
        if (count != null) ...[const SizedBox(width: 8), Text('$count', style: context.mono(size: 12))],
      ],
    );
    if (l.surface == SurfaceStyle.hardShadow) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: const Color(0xFFFFE14D), border: Border.all(width: 2)),
          child: row,
        ),
      );
    }
    if (l.surface == SurfaceStyle.rule) {
      return Container(
        padding: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.ink)),
        ),
        child: row,
      );
    }
    return Semantics(header: true, child: row);
  }
}

class Brand extends StatelessWidget {
  const Brand({super.key, this.size = 17, this.markOnly = false});
  final double size;
  final bool markOnly;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    final mark = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: l.id == LookId.cockpit ? Colors.transparent : p.accent,
        shape: l.id == LookId.calm || l.id == LookId.tonal || l.id == LookId.cockpit || l.id == LookId.brutal
            ? BoxShape.circle
            : BoxShape.rectangle,
        borderRadius: l.id == LookId.calm || l.id == LookId.tonal || l.id == LookId.cockpit || l.id == LookId.brutal
            ? null
            : BorderRadius.circular(l.radius == 0 ? 0 : 3),
        border: l.id == LookId.cockpit
            ? Border.all(color: p.accent, width: 2)
            : l.id == LookId.brutal
            ? Border.all(width: 2)
            : null,
        boxShadow: [
          if (l.id != LookId.swiss && l.id != LookId.brutal)
            BoxShadow(color: p.accent.withValues(alpha: .3), spreadRadius: 3),
        ],
      ),
    );
    if (markOnly) return mark;
    var name = 'Agent OS';
    if (l.id == LookId.swiss) name = name.toLowerCase();
    if (l.id == LookId.cockpit) name = name.toUpperCase();
    Widget text = Text(
      name,
      style: context
          .display(size: size, w: l.id == LookId.swiss ? FontWeight.w800 : FontWeight.w700)
          .copyWith(letterSpacing: l.id == LookId.cockpit ? 3 : (l.id == LookId.neon ? 1.5 : -.2)),
    );
    if (l.id == LookId.neon) {
      text = ShaderMask(
        shaderCallback: (r) => const LinearGradient(colors: [Color(0xFFFF3DB4), Color(0xFF3DF2FF)]).createShader(r),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Colors.white),
          child: text,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (l.id == LookId.terminal)
          Text(
            '>_ ',
            style: context.display(size: size, c: p.ink3),
          )
        else ...[
          mark,
          const SizedBox(width: 8),
        ],
        text,
      ],
    );
  }
}

class LiveDot extends StatefulWidget {
  const LiveDot({super.key, required this.label, this.live = true});
  final String label;
  final bool live;
  @override
  State<LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final dot = Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: widget.live ? context.pal.done : context.pal.wait, shape: BoxShape.circle),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        reduce ? dot : FadeTransition(opacity: Tween(begin: 1.0, end: .3).animate(_c), child: dot),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.body(size: 11, c: context.pal.ink2),
          ),
        ),
      ],
    );
  }
}

class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, required this.color});
  final List<double> values;
  final Color color;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Token rate, last ${values.length} minutes',
    child: SizedBox(
      height: 46,
      width: double.infinity,
      child: CustomPaint(painter: _SparkPainter(values, color, context.pal.line)),
    ),
  );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter(this.v, this.c, this.grid);
  final List<double> v;
  final Color c, grid;
  @override
  void paint(Canvas canvas, Size s) {
    if (v.length < 2) return;
    const p = 3.0;
    final mx = math.max(16.0, v.reduce(math.max));
    final pts = [
      for (var i = 0; i < v.length; i++)
        Offset(p + i * (s.width - 2 * p) / (v.length - 1), s.height - p - (v[i] / mx) * (s.height - 2 * p)),
    ];
    final g = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 7) {
      canvas.drawLine(Offset(x, s.height / 2), Offset(x + 3, s.height / 2), g);
    }
    final line = Path()..addPolygon(pts, false);
    final area = Path.from(line)
      ..lineTo(s.width - p, s.height)
      ..lineTo(p, s.height)
      ..close();
    canvas.drawPath(area, Paint()..color = c.withValues(alpha: .14));
    canvas.drawPath(
      line,
      Paint()
        ..color = c
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke,
    );
    canvas.drawCircle(pts.last, 3, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_SparkPainter o) => true;
}

/// Buttons styled per look.
class LookButton extends StatelessWidget {
  const LookButton(
    this.label, {
    super.key,
    this.onPressed,
    this.primary = false,
    this.danger = false,
    this.big = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool primary, danger, big;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    Color bg = primary ? p.accent : p.panel2;
    Color fg = primary ? p.accentInk : (danger ? p.err : p.ink);
    Color border = primary ? p.accent : p.line2;
    List<BoxShadow>? sh;
    switch (l.surface) {
      case SurfaceStyle.raised:
        border = Colors.transparent;
        bg = primary ? p.accent : p.panel;
        sh = primary
            ? [BoxShadow(color: p.accent.withValues(alpha: .45), offset: const Offset(3, 3), blurRadius: 8)]
            : [
                BoxShadow(color: l.shadowDark!, offset: const Offset(3, 3), blurRadius: 7),
                BoxShadow(color: l.shadowLight!, offset: const Offset(-3, -3), blurRadius: 7),
              ];
      case SurfaceStyle.hardShadow:
        border = Colors.black;
        sh = [const BoxShadow(color: Colors.black, offset: Offset(2, 2))];
        if (!primary) bg = Colors.white;
      case SurfaceStyle.tonal:
        border = Colors.transparent;
        if (!primary) bg = const Color(0xFFCFE0D7);
      case SurfaceStyle.glow:
        if (!primary) bg = Colors.transparent;
        if (primary) sh = [BoxShadow(color: p.accent, blurRadius: 16, spreadRadius: -2)];
      case SurfaceStyle.brackets:
        bg = primary ? p.accent.withValues(alpha: .12) : Colors.transparent;
        fg = primary ? p.accent : fg;
      case SurfaceStyle.glass:
        if (!primary) bg = const Color(0x14FFFFFF);
      default:
        break;
    }
    var text = label;
    if (l.id == LookId.cockpit) text = text.toUpperCase();
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: Opacity(
        opacity: onPressed == null ? .45 : 1,
        child: MouseRegion(
          cursor: onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onPressed,
            child: Container(
              constraints: BoxConstraints(minHeight: big ? 44 : 30),
              padding: EdgeInsets.symmetric(horizontal: big ? 16 : 11, vertical: big ? 10 : 6),
              alignment: big ? Alignment.center : null,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(l.buttonRadius),
                border: Border.all(color: border, width: l.surface == SurfaceStyle.hardShadow ? 2.5 : 1),
                boxShadow: sh,
              ),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: context
                    .body(size: big ? 14 : 12, w: FontWeight.w700, c: fg)
                    .copyWith(letterSpacing: l.id == LookId.cockpit ? 1.2 : 0),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Background for the whole screen: plain ground, gradient (Glass, Windows
/// native), grid (Neon) and an optional scanline overlay (Terminal).
class LookBackground extends StatelessWidget {
  const LookBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    Widget w = Container(
      decoration: BoxDecoration(color: p.ground, gradient: l.groundGradient),
      child: l.id == LookId.neon ? CustomPaint(painter: _GridPainter(), child: child) : child,
    );
    if (l.scanlines) {
      w = Stack(
        children: [
          Positioned.fill(child: w),
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _ScanPainter())),
          ),
        ],
      );
    }
    return w;
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final h = Paint()..color = const Color(0x12FF3DB4);
    final v = Paint()..color = const Color(0x0D3DF2FF);
    for (double y = 39; y < s.height; y += 40) {
      canvas.drawLine(Offset(0, y), Offset(s.width, y), h);
    }
    for (double x = 39; x < s.width; x += 40) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), v);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

class _ScanPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = const Color(0x2E000000);
    for (double y = 0; y < s.height; y += 3) {
      canvas.drawRect(Rect.fromLTWH(0, y, s.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

/// A button that asks for a second tap before doing something that can't be
/// undone. The first tap changes its label to [confirmLabel]; it resets after
/// a few seconds.
class ConfirmButton extends StatefulWidget {
  const ConfirmButton(this.label, {super.key, required this.confirmLabel, required this.onConfirmed});
  final String label, confirmLabel;
  final Future<void> Function() onConfirmed;

  @override
  State<ConfirmButton> createState() => _ConfirmButtonState();
}

class _ConfirmButtonState extends State<ConfirmButton> {
  bool _armed = false;
  bool _busy = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _tap() async {
    if (_busy) return;
    if (!_armed) {
      setState(() => _armed = true);
      _reset?.cancel();
      _reset = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _armed = false);
      });
      return;
    }
    _reset?.cancel();
    setState(() => _busy = true);
    try {
      await widget.onConfirmed();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _armed = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      LookButton(_armed ? widget.confirmLabel : widget.label, danger: true, onPressed: _busy ? null : _tap);
}
