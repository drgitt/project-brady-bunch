import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, KeyDownEvent, KeyEvent;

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

class AnswerSheet extends StatelessWidget {
  const AnswerSheet({super.key, required this.repo, required this.alert, this.onDetails, this.fullScreen = false});
  final AgentRepository repo;
  final AgentAlert alert;
  final VoidCallback? onDetails;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final form = QuestionForm(
      alert: alert,
      session: repo.session(alert.sessionId),
      autofocus: true,
      onClose: () => Navigator.of(context).pop(),
      onSubmit: (answers) async {
        await repo.answer(alert.id, answers);
        if (context.mounted) Navigator.of(context).pop();
      },
      leading: [
        if (onDetails != null)
          LookButton(
            'Details',
            onPressed: () {
              Navigator.of(context).pop();
              onDetails!();
            },
          ),
      ],
    );
    return SheetFrame(fullScreen: fullScreen, child: form);
  }
}

/// Dialog on large screens, full screen page on the phone.
class SheetFrame extends StatelessWidget {
  const SheetFrame({super.key, required this.child, this.fullScreen = false, this.maxWidth = 520});
  final Widget child;
  final bool fullScreen;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (fullScreen) {
      return Scaffold(
        body: LookBackground(
          child: SafeArea(
            child: SingleChildScrollView(padding: const EdgeInsets.all(18), child: child),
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
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: child),
      ),
    );
  }
}

/// The questions of one alert with options and/or a text box, and a send
/// button. Keyboard: 1–9 picks an option for the first unanswered question,
/// Enter sends once every question has an answer.
class QuestionForm extends StatefulWidget {
  const QuestionForm({
    super.key,
    required this.alert,
    required this.session,
    required this.onSubmit,
    this.onClose,
    this.leading = const [],
    this.topLine,
    this.autofocus = false,
  });

  final AgentAlert alert;
  final AgentSession? session;
  final Future<void> Function(List<String> answers) onSubmit;
  final VoidCallback? onClose;

  /// Buttons left of the send button (Details, Back, Skip...).
  final List<Widget> leading;

  /// Optional line above the agent header, e.g. "Question 2 of 5".
  final Widget? topLine;
  final bool autofocus;

  @override
  State<QuestionForm> createState() => QuestionFormState();
}

class QuestionFormState extends State<QuestionForm> {
  late final List<String?> _picked = List.filled(widget.alert.questions.length, null);
  late final List<TextEditingController> _text = List.generate(
    widget.alert.questions.length,
    (_) => TextEditingController(),
  );
  final FocusNode _focus = FocusNode(debugLabel: 'question-form');
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    // Autofocus alone does not move focus when one form replaces another
    // (Answer all), so ask for it after the first frame.
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    for (final c in _text) {
      c.dispose();
    }
    _focus.dispose();
    super.dispose();
  }

  String? _answerFor(int i) {
    final typed = _text[i].text.trim();
    if (typed.isNotEmpty) return typed;
    return _picked[i];
  }

  bool get complete => List.generate(_picked.length, _answerFor).every((a) => a != null);
  bool get canSend => complete && !_sending && widget.alert.canReply;

  Future<void> send() async {
    if (!canSend) return;
    setState(() => _sending = true);
    await widget.onSubmit([for (var i = 0; i < _picked.length; i++) _answerFor(i)!]);
    if (mounted) setState(() => _sending = false);
  }

  /// Picks option [n] (0-based) on the first unanswered question.
  bool pickByNumber(int n) {
    final qs = widget.alert.questions;
    if (qs.isEmpty) return false;
    var qi = List.generate(qs.length, _answerFor).indexWhere((a) => a == null);
    if (qi < 0) qi = qs.length - 1;
    if (n >= qs[qi].options.length) return false;
    setState(() {
      _picked[qi] = qs[qi].options[n];
      _text[qi].clear();
    });
    return true;
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final digit = const [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ].indexOf(k);
    if (digit >= 0 && pickByNumber(digit)) return KeyEventResult.handled;
    if ((k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) && canSend) {
      send();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = context.lk.look;
    final s = widget.session;
    final qs = widget.alert.questions;

    Widget option(int i, int j, String o) {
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (j < 9) ...[
                  Text('${j + 1}', style: context.mono(size: 11, c: on ? p.accentInk : p.ink3)),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    o,
                    style: context.body(size: 14, w: FontWeight.w600, c: on ? p.accentInk : p.ink),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Focus(
      focusNode: _focus,
      autofocus: widget.autofocus,
      onKeyEvent: _onKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ?widget.topLine,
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
                      [
                        qs.length > 1
                            ? '${qs.length} questions'
                            : (widget.alert.kind == AlertKind.approval ? 'Approval' : 'Question'),
                        if (s != null && s.project.isNotEmpty) s.project,
                        ago(widget.alert.at),
                      ].join(' · '),
                      style: context.body(size: 12, c: p.ink3),
                    ),
                  ],
                ),
              ),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close',
                  onPressed: widget.onClose,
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (var j = 0; j < qs[i].options.length; j++) option(i, j, qs[i].options[j])],
              ),
            if (qs[i].allowText) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _text[i],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => send(),
                textInputAction: TextInputAction.send,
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
              for (final w in widget.leading) ...[w, const SizedBox(width: 8)],
              const Spacer(),
              LookButton(
                _sending ? 'Sending…' : (qs.length > 1 ? 'Send answers' : 'Send answer'),
                primary: true,
                big: true,
                onPressed: canSend ? send : null,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
