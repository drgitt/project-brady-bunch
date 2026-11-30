import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, KeyDownEvent, KeyEvent;

import '../data/repository.dart';
import '../models/agent.dart';
import 'answer.dart';
import 'components.dart';
import 'primitives.dart';

/// Opens the "Answer all" sheet: every question and approval that is waiting
/// on you, one at a time. Full screen on the phone, a dialog elsewhere.
Future<void> showAnswerAll(BuildContext context, AgentRepository repo, {void Function(String sessionId)? onDetails}) {
  final phone = MediaQuery.sizeOf(context).width < 600;
  final sheet = AnswerAllSheet(repo: repo, fullScreen: phone, onDetails: onDetails);
  if (phone) {
    return Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => sheet));
  }
  return showDialog(context: context, barrierColor: const Color(0x73050810), builder: (_) => sheet);
}

/// Alerts the sheet steps through, oldest first so nobody waits longest.
List<AgentAlert> answerable(AgentRepository repo) =>
    repo.alerts.where((a) => a.needsAnswer).toList()..sort((a, b) => a.at.compareTo(b.at));

class AnswerAllSheet extends StatefulWidget {
  const AnswerAllSheet({super.key, required this.repo, this.fullScreen = false, this.onDetails});
  final AgentRepository repo;
  final bool fullScreen;
  final void Function(String sessionId)? onDetails;

  @override
  State<AnswerAllSheet> createState() => AnswerAllSheetState();
}

class AnswerAllSheetState extends State<AnswerAllSheet> {
  /// The queue, fixed when the sheet opens; questions that arrive while it is
  /// open are added at the end.
  late List<String> _queue = [for (final a in answerable(widget.repo)) a.id];
  final Set<String> _answered = {};
  final Set<String> _skipped = {};
  int _i = 0;
  final FocusNode _focus = FocusNode(debugLabel: 'answer-all');

  @override
  void initState() {
    super.initState();
    widget.repo.addListener(_changed);
  }

  @override
  void dispose() {
    widget.repo.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  AgentAlert? _alert(String id) => widget.repo.alerts.where((a) => a.id == id && a.needsAnswer).firstOrNull;

  void _changed() {
    if (!mounted) return;
    setState(() {
      for (final a in answerable(widget.repo)) {
        if (!_queue.contains(a.id)) _queue.add(a.id);
      }
      _settle(forward: true);
    });
  }

  /// Moves off questions that were answered elsewhere (in the agent, or on
  /// another device) while the sheet was open.
  void _settle({required bool forward}) {
    while (_i >= 0 && _i < _queue.length && _alert(_queue[_i]) == null) {
      _i += forward ? 1 : -1;
    }
    if (_i < 0) {
      _i = 0;
      _settle(forward: true);
    }
  }

  /// The queue as the dots show it: still open, or answered here. Questions
  /// answered elsewhere drop out.
  List<String> get _shown => [
    for (final id in _queue)
      if (_alert(id) != null || _answered.contains(id)) id,
  ];
  bool get _hasEarlier => _queue.take(_i).any((id) => _alert(id) != null);
  AgentAlert? get current => _i < _queue.length ? _alert(_queue[_i]) : null;
  bool get done => current == null;
  int get answeredCount => _answered.length;
  int get skippedCount => _skipped.where((id) => _alert(id) != null).length;

  void next() => setState(() {
    if (current != null && !_answered.contains(current!.id)) _skipped.add(current!.id);
    _i++;
    _settle(forward: true);
  });

  void back() => setState(() {
    if (_i == 0) return;
    final was = _i;
    _i--;
    _settle(forward: false);
    if (current == null) _i = was;
  });

  /// Goes round again over the questions skipped so far.
  void revisitSkipped() => setState(() {
    _queue = [
      for (final id in _queue)
        if (_skipped.contains(id) && _alert(id) != null) id,
    ];
    _skipped.clear();
    _i = 0;
    _settle(forward: true);
  });

  Future<void> _submit(AgentAlert a, List<String> answers) async {
    await widget.repo.answer(a.id, answers);
    if (!mounted) return;
    setState(() {
      _answered.add(a.id);
      _skipped.remove(a.id);
      // The repository may already have dropped the alert (and moved us on).
      if (_i < _queue.length && _queue[_i] == a.id) _i++;
      _settle(forward: true);
    });
  }

  void _close() => Navigator.of(context).maybePop();

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.escape) {
      _close();
      return KeyEventResult.handled;
    }
    if (done) {
      if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
        skippedCount > 0 ? revisitSkipped() : _close();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.arrowLeft) {
        back();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    // Arrows inside a text box move the cursor, so they only page when the
    // box is empty or not focused.
    final typing = FocusManager.instance.primaryFocus?.context?.widget is EditableText;
    if (k == LogicalKeyboardKey.arrowRight && !typing) {
      next();
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft && !typing && _hasEarlier) {
      back();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final a = current;
    if (a == null && !_focus.hasPrimaryFocus) {
      // The last form took focus with it; keep Enter and Esc working.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
    final body = a == null ? _caughtUp(context) : _question(context, a);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: SheetFrame(fullScreen: widget.fullScreen, maxWidth: 600, child: body),
    );
  }

  Widget _question(BuildContext context, AgentAlert a) {
    final p = context.pal;
    final open = _shown;
    final pos = open.indexOf(a.id);
    final desktop = !widget.fullScreen && MediaQuery.sizeOf(context).width >= 900;
    final top = Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Answer all', style: context.display(size: 13, c: p.ink2)),
              const SizedBox(width: 10),
              Text('Question ${pos + 1} of ${open.length}', style: context.body(size: 12, c: p.ink3)),
              const SizedBox(width: 12),
              if (desktop)
                Expanded(
                  child: Text(
                    '1–9 pick · Enter send · → skip · Esc close',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: context.mono(size: 10, c: p.ink3),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _Dots(
            count: open.length,
            at: pos,
            skipped: {
              for (final id in open)
                if (_skipped.contains(id)) open.indexOf(id),
            },
            answered: {
              for (final id in open)
                if (_answered.contains(id)) open.indexOf(id),
            },
          ),
        ],
      ),
    );
    return QuestionForm(
      key: ValueKey(a.id),
      alert: a,
      session: widget.repo.session(a.sessionId),
      autofocus: true,
      topLine: top,
      onClose: _close,
      onSubmit: (answers) => _submit(a, answers),
      leading: [
        LookButton('Back', onPressed: _hasEarlier ? back : null),
        LookButton('Skip', onPressed: next),
        if (widget.onDetails != null && !widget.fullScreen)
          LookButton(
            'Details',
            onPressed: () {
              Navigator.of(context).pop();
              widget.onDetails!(a.sessionId);
            },
          ),
      ],
    );
  }

  Widget _caughtUp(BuildContext context) {
    final p = context.pal;
    final skipped = skippedCount;
    final parts = [if (answeredCount > 0) '$answeredCount answered', if (skipped > 0) '$skipped skipped'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text('Answer all', style: context.display(size: 13, c: p.ink2)),
            const Spacer(),
            IconButton(
              tooltip: 'Close',
              onPressed: _close,
              icon: Icon(Icons.close, color: p.ink2),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Icon(
          skipped > 0 ? Icons.pending_outlined : Icons.check_circle_outline,
          size: 40,
          color: skipped > 0 ? p.wait : p.run,
        ),
        const SizedBox(height: 10),
        Text(
          skipped > 0 ? 'End of the queue' : 'All caught up',
          textAlign: TextAlign.center,
          style: context.display(size: 22),
        ),
        const SizedBox(height: 6),
        Text(
          parts.isEmpty
              ? 'Nothing is waiting on you.'
              : '${parts.join(' · ')}${skipped > 0 ? '' : '. Your agents are back at work.'}',
          textAlign: TextAlign.center,
          style: context.body(size: 13, c: p.ink2),
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (skipped > 0) ...[
              LookButton('Done for now', onPressed: _close),
              const SizedBox(width: 10),
              LookButton('Go back to skipped', primary: true, big: true, onPressed: revisitSkipped),
            ] else
              LookButton('Close', primary: true, big: true, onPressed: _close),
          ],
        ),
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.count, required this.at, required this.skipped, required this.answered});
  final int count, at;
  final Set<int> skipped, answered;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (count > 24) return ProgressBar(value: (at + 1) / count, color: p.wait);
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: i == at ? 18 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == at
                  ? p.wait
                  : (answered.contains(i) ? p.run : (skipped.contains(i) ? p.wait.withValues(alpha: .35) : p.line2)),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }
}

/// The "Needs you" section heading, with an "Answer all" button when
/// anything is waiting on an answer.
class NeedsYouHead extends StatelessWidget {
  const NeedsYouHead({super.key, required this.onAnswerAll});
  final VoidCallback onAnswerAll;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final n = r.alerts.where((a) => a.needsAnswer).length;
    // Wraps the button under the heading when the column is narrow.
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 8,
      children: [
        SectionHead('Needs you', count: r.alerts.length),
        if (n > 0) LookButton('Answer all · $n', primary: true, onPressed: onAnswerAll),
      ],
    );
  }
}
