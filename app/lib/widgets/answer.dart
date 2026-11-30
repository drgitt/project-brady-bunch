import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../models/agent.dart';
import '../theme/looks.dart';
import 'primitives.dart';

/// A soft pulsing glow in the look's "waiting" colour around anything that
/// is blocked on you. Static when the system asks for reduced motion.
class Aura extends StatefulWidget {
  const Aura({super.key, required this.active, required this.child, this.radius});
  final bool active;
  final Widget child;
  final double? radius;

  @override
  State<Aura> createState() => _AuraState();
}

class _AuraState extends State<Aura> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Aura old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.active && _c.isAnimating) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    final color = context.pal.wait;
    final r = widget.radius ?? context.lk.look.radius;
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final hard = context.lk.look.surface == SurfaceStyle.hardShadow;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = reduce ? .6 : Curves.easeInOut.transform(_c.value);
        return Semantics(
          label: 'Waiting for your answer',
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r + 2),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: hard ? .9 : .45 + .4 * t),
                  blurRadius: hard ? 0 : 14 + 16 * t,
                  spreadRadius: hard ? 3 : 2 + 5 * t,
                ),
              ],
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r),
              border: Border.all(color: color.withValues(alpha: .55 + .45 * t), width: 1.5),
            ),
            child: child,
          ),
        );
      },
    );
  }
}

/// Opens the answer sheet for [alert]. Full screen on the phone, a dialog
/// elsewhere. [onDetails] opens the agent's detail view.
Future<void> showAnswerSheet(BuildContext context, AgentRepository repo, AgentAlert alert, {VoidCallback? onDetails}) {
  final phone = MediaQuery.sizeOf(context).width < 600;
  final sheet = AnswerSheet(repo: repo, alert: alert, onDetails: onDetails, fullScreen: phone);
  if (phone) {
    return Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => sheet));
  }
  return showDialog(context: context, barrierColor: const Color(0x73050810), builder: (_) => sheet);
}

class AnswerSheet extends StatefulWidget {
  const AnswerSheet({super.key, required this.repo, required this.alert, this.onDetails, this.fullScreen = false});
  final AgentRepository repo;
  final AgentAlert alert;
  final VoidCallback? onDetails;
  final bool fullScreen;

  @override
  State<AnswerSheet> createState() => _AnswerSheetState();
}

class _AnswerSheetState extends State<AnswerSheet> {
  late final List<String?> _picked = List.filled(widget.alert.questions.length, null);
  late final List<TextEditingController> _text = List.generate(
    widget.alert.questions.length,
    (_) => TextEditingController(),
  );
  bool _sending = false;

  @override
  void dispose() {
    for (final c in _text) {
      c.dispose();
    }
    super.dispose();
  }

  String? _answerFor(int i) {
    final typed = _text[i].text.trim();
    if (typed.isNotEmpty) return typed;
    return _picked[i];
  }

  bool get _complete => List.generate(_picked.length, _answerFor).every((a) => a != null);

  Future<void> _send() async {
    setState(() => _sending = true);
    await widget.repo.answer(widget.alert.id, [for (var i = 0; i < _picked.length; i++) _answerFor(i)!]);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = context.lk.look;
    final s = widget.repo.session(widget.alert.sessionId);
    final qs = widget.alert.questions;

    Widget option(int i, String o) {
      final on = _picked[i] == o && _text[i].text.trim().isEmpty;
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          onTap: () => setState(() {
            _picked[i] = o;
            _text[i].clear();
          }),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: on ? p.accent : p.panel,
              borderRadius: BorderRadius.circular(l.buttonRadius),
              border: Border.all(color: on ? p.accent : p.line2, width: l.surface == SurfaceStyle.hardShadow ? 2.5 : 1),
            ),
            child: Text(
              o,
              style: context.body(size: 14, w: FontWeight.w600, c: on ? p.accentInk : p.ink),
            ),
          ),
        ),
      );
    }

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (s != null) MonoTile(s, size: 34),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s?.agent.name ?? 'Agent', style: context.display(size: 18)),
                  Text(
                    qs.length > 1
                        ? '${qs.length} questions'
                        : (widget.alert.kind == AlertKind.approval ? 'Approval' : 'Question'),
                    style: context.body(size: 12, c: p.ink3),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(Icons.close, color: p.ink2),
            ),
          ],
        ),
        if (s != null && s.task.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(s.task, style: context.body(size: 12, c: p.ink2)),
        ],
        const SizedBox(height: 16),
        for (var i = 0; i < qs.length; i++) ...[
          if (qs[i].header != null)
            Text(
              qs[i].header!.toUpperCase(),
              style: context.body(size: 11, w: FontWeight.w600, c: p.ink3).copyWith(letterSpacing: .6),
            ),
          const SizedBox(height: 4),
          Text(qs[i].prompt, style: context.body(size: 15, w: FontWeight.w600)),
          const SizedBox(height: 10),
          if (qs[i].options.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 8, children: [for (final o in qs[i].options) option(i, o)]),
          if (qs[i].allowText) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _text[i],
              onChanged: (_) => setState(() {}),
              minLines: 1,
              maxLines: 4,
              style: context.body(size: 14),
              decoration: InputDecoration(
                hintText: qs[i].options.isEmpty ? 'Type your answer' : 'Or type your own answer',
                hintStyle: context.body(size: 14, c: p.ink3),
                filled: true,
                fillColor: p.panel,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(l.buttonRadius.clamp(0, 12)),
                  borderSide: BorderSide(color: p.line2),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(l.buttonRadius.clamp(0, 12)),
                  borderSide: BorderSide(color: p.line2),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
        ],
        if (!widget.alert.canReply)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              "${s?.agent.name ?? 'This agent'} can't take answers from here yet. Answer it in the agent itself.",
              style: context.body(size: 12, c: p.wait),
            ),
          ),
        Row(
          children: [
            if (widget.onDetails != null)
              LookButton(
                'Details',
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onDetails!();
                },
              ),
            const Spacer(),
            LookButton(
              _sending ? 'Sending…' : (qs.length > 1 ? 'Send answers' : 'Send answer'),
              primary: true,
              big: true,
              onPressed: _complete && !_sending && widget.alert.canReply ? _send : null,
            ),
          ],
        ),
      ],
    );

    if (widget.fullScreen) {
      return Scaffold(
        body: LookBackground(
          child: SafeArea(
            child: SingleChildScrollView(padding: const EdgeInsets.all(18), child: body),
          ),
        ),
      );
    }
    return Dialog(
      backgroundColor: Color.alphaBlend(p.panel2, p.ground),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.line2),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: body),
      ),
    );
  }
}
