import 'package:material_ui/material_ui.dart';

import '../data/repository.dart';
import '../models/agent.dart';
import '../state/settings.dart';
import '../theme/looks.dart';
import 'answer.dart';
import 'primitives.dart';

/// Repository + settings for the subtree. Screens rebuild through the
/// ListenableBuilder at the app root whenever either changes.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.repo,
    required this.settings,
    required this.onOpenSettings,
    required super.child,
  });
  final AgentRepository repo;
  final AppSettings settings;
  final VoidCallback onOpenSettings;
  static AppScope of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!;
  @override
  bool updateShouldNotify(AppScope old) => true;
}

extension AppCtx on BuildContext {
  AgentRepository get repo => AppScope.of(this).repo;
  AppSettings get settings => AppScope.of(this).settings;
}

enum TileKey { running, need, err, done, spend }

class StatTiles extends StatelessWidget {
  const StatTiles(this.keys, {super.key, this.gap = 10, this.compact = false, this.onNeedsYou});
  final List<TileKey> keys;
  final double gap;
  final bool compact;

  /// Tapping the "Needs you" tile (opens Answer all).
  final VoidCallback? onNeedsYou;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final l = context.lk.look;
    final p = context.pal;
    Widget tile(int i, TileKey k) {
      final (label, value, hot, bad) = switch (k) {
        TileKey.running => ('Running', '${r.runningCount}', false, false),
        TileKey.need => ('Needs you', '${r.alerts.length}', r.alerts.isNotEmpty, false),
        TileKey.err => ('Errors', '${r.errorCount}', false, r.errorCount > 0),
        TileKey.done => ('Done today', '${r.doneCount}', false, false),
        TileKey.spend => ('Spend today', money(r.spendToday, none: '\$0.00'), false, false),
      };
      Color vc = hot ? p.wait : (bad ? p.err : p.ink);
      if (l.id == LookId.cockpit || l.id == LookId.neon) {
        vc = hot ? p.wait : (bad ? p.err : (l.id == LookId.neon ? p.run : p.accent));
      }
      if (l.surface == SurfaceStyle.hardShadow) vc = Colors.black;
      Color? fill = l.tileFills?[i % l.tileFills!.length];
      if (l.id == LookId.tonal) {
        fill = hot ? const Color(0xFFFFDEA6) : (bad ? const Color(0xFFFFDAD6) : const Color(0xFFCFE9DC));
      }
      if (l.id == LookId.swiss && hot) fill = p.accent;
      if (l.id == LookId.swiss && hot) vc = Colors.white;
      final bigSize = compact
          ? 18.0
          : (l.id == LookId.swiss
                ? 30.0
                : (l.id == LookId.tonal || l.surface == SurfaceStyle.hardShadow ? 26.0 : 22.0));
      final tap = k == TileKey.need && onNeedsYou != null && r.alerts.any((a) => a.needsAnswer) ? onNeedsYou : null;
      return Expanded(
        child: _TileTap(
          onTap: tap,
          child: Panel(
            kind: PanelKind.tile,
            fill: fill,
            tone: hot && l.surface == SurfaceStyle.flat ? p.wait : null,
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12, vertical: compact ? 8 : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.surface == SurfaceStyle.hardShadow || l.id == LookId.swiss || l.id == LookId.cockpit
                      ? label.toUpperCase()
                      : label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: context.body(
                    size: compact ? 10 : 11,
                    w: l.surface == SurfaceStyle.hardShadow ? FontWeight.w700 : FontWeight.w500,
                    c: l.surface == SurfaceStyle.hardShadow || (l.id == LookId.swiss)
                        ? (hot ? Colors.white : p.ink)
                        : p.ink3,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style:
                        (l.id == LookId.cockpit
                                ? context.mono(size: bigSize, c: vc)
                                : context.display(
                                    size: bigSize,
                                    w: l.id == LookId.calm || l.id == LookId.swiss ? FontWeight.w800 : FontWeight.w600,
                                    c: vc,
                                  ))
                            .copyWith(
                              shadows: l.id == LookId.neon || l.id == LookId.cockpit
                                  ? [Shadow(color: vc.withValues(alpha: .6), blurRadius: 10)]
                                  : null,
                              letterSpacing: l.id == LookId.swiss ? -1 : 0,
                            ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final children = <Widget>[];
    for (var i = 0; i < keys.length; i++) {
      if (i > 0 && l.id != LookId.swiss) children.add(SizedBox(width: gap));
      children.add(tile(i, keys[i]));
    }
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class _TileTap extends StatelessWidget {
  const _TileTap({required this.onTap, required this.child});
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return Semantics(
      button: true,
      hint: 'Answer all',
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: child),
      ),
    );
  }
}

String _costLabel(AgentSession s, {String none = 'no cost'}) => money(s.costUsd, none: none);

class AgentCard extends StatelessWidget {
  const AgentCard(this.s, {super.key, this.selected = false, this.onTap});
  final AgentSession s;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final c = context.lk.status(s.status);
    final toned = s.status == AgentStatus.waiting || s.status == AgentStatus.error;
    return Aura(
      active: s.status == AgentStatus.waiting,
      child: Panel(
        selected: selected,
        tone: toned ? c : null,
        onTap: onTap,
        semanticLabel: '${s.agent.name}, ${s.status.label}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                MonoTile(s),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.agent.name, style: context.body(size: 14, w: FontWeight.w600)),
                      Text(
                        s.project,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.mono(size: 11, c: p.ink3),
                      ),
                    ],
                  ),
                ),
                StatusPill.of(s.status, context),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 36,
              child: Text(
                s.task,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.body(c: p.ink2),
              ),
            ),
            const SizedBox(height: 8),
            LastAction(s),
            const SizedBox(height: 10),
            ProgressBar(value: (s.progress ?? 0) / 100, color: c),
            const SizedBox(height: 10),
            Row(
              children: [
                Text('${s.progress ?? 0}% · ', style: context.mono(size: 11, c: p.ink3)),
                Text(
                  _costLabel(s, none: 'no cost data'),
                  style: context
                      .mono(size: 11, c: s.costUsd == null ? p.ink3 : p.ink2)
                      .copyWith(fontStyle: s.costUsd == null ? FontStyle.italic : null),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class AgentRow extends StatelessWidget {
  const AgentRow(this.s, {super.key, this.selected = false, this.onTap, this.boxed = false});
  final AgentSession s;
  final bool selected, boxed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.lk.look;
    final p = context.pal;
    final c = context.lk.status(s.status);
    BoxDecoration deco;
    if (selected && l.surface == SurfaceStyle.raised) {
      deco = BoxDecoration(color: p.panel2, borderRadius: BorderRadius.circular(14));
    } else {
      deco = BoxDecoration(
        color: selected
            ? (l.id == LookId.tonal ? const Color(0xFFCFE9DC) : p.panel2)
            : (boxed ? p.panel : Colors.transparent),
        borderRadius: BorderRadius.circular(l.radius == 0 ? 0 : (l.id == LookId.tonal ? 22 : 10)),
        border: Border.all(
          color: selected && l.id != LookId.tonal && l.surface != SurfaceStyle.fluent
              ? p.line2
              : (boxed ? p.line : Colors.transparent),
        ),
      );
    }
    return Aura(
      active: s.status == AgentStatus.waiting,
      radius: l.id == LookId.tonal ? 22 : 10,
      child: Semantics(
        button: true,
        selected: selected,
        label: '${s.agent.name}, ${s.status.label}, ${_costLabel(s)}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: deco,
              foregroundDecoration: selected && l.surface == SurfaceStyle.fluent
                  ? BoxDecoration(
                      border: Border(left: BorderSide(color: p.accent, width: 3)),
                    )
                  : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  MonoTile(s),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                s.agent.name,
                                overflow: TextOverflow.ellipsis,
                                style: context.body(w: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 8),
                            StatusPill.of(s.status, context),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          s.task,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.body(size: 12, c: p.ink3),
                        ),
                        const SizedBox(height: 3),
                        LastAction(s, showProject: true),
                        if (s.status != AgentStatus.idle) ...[
                          const SizedBox(height: 4),
                          ProgressBar(value: (s.progress ?? 0) / 100, color: c),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 62,
                    child: Text(
                      _costLabel(s),
                      maxLines: 1,
                      textAlign: TextAlign.right,
                      style: context
                          .mono(size: 12, c: s.costUsd == null ? p.ink3 : p.ink2)
                          .copyWith(fontStyle: s.costUsd == null ? FontStyle.italic : null),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AlertCard extends StatelessWidget {
  const AlertCard(this.al, {super.key, this.big = false, this.inDetail = false, this.onOpen});
  final AgentAlert al;
  final bool big, inDetail;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final p = context.pal;
    final s = repo.session(al.sessionId);
    final c = switch (al.kind) {
      AlertKind.error => p.err,
      AlertKind.finished => p.done,
      _ => p.wait,
    };
    final label = switch (al.kind) {
      AlertKind.error => 'Error',
      AlertKind.finished => 'Finished',
      AlertKind.question => al.questions.length > 1 ? '${al.questions.length} questions' : 'Question',
      _ => 'Approval',
    };
    void res(String r) => repo.resolveAlert(al.id, r);
    void openSheet() => showAnswerSheet(context, repo, al, onDetails: onOpen);
    final quickApproval = al.kind == AlertKind.approval && al.canReply && al.questions.length == 1;
    final acts = <Widget>[
      ...switch (al.kind) {
        AlertKind.approval when quickApproval => [
          LookButton('Approve', primary: true, big: big, onPressed: () => repo.answer(al.id, const ['Approve'])),
          LookButton('Deny', danger: true, big: big, onPressed: () => repo.answer(al.id, const ['Deny'])),
        ],
        AlertKind.approval ||
        AlertKind.question => [LookButton('Answer', primary: true, big: big, onPressed: openSheet)],
        AlertKind.error => [
          LookButton('Retry', primary: true, big: big, onPressed: () => res('retry')),
          LookButton('Dismiss', big: big, onPressed: () => res('dismiss')),
        ],
        AlertKind.finished => [LookButton('Got it', big: big, onPressed: () => res('dismiss'))],
      },
      if (!inDetail && onOpen != null) LookButton('Open', big: big, onPressed: onOpen),
    ];
    return Panel(
      kind: PanelKind.alert,
      tone: c,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (s != null) MonoTile(s, size: 22),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  s?.agent.name ?? 'Agent',
                  overflow: TextOverflow.ellipsis,
                  style: context.body(size: 12, w: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(label: label, color: c),
              const Spacer(),
              Text(ago(al.at), style: context.mono(size: 11, c: p.ink3)),
            ],
          ),
          const SizedBox(height: 8),
          Text(al.text, style: context.body(size: big ? 14 : 13)),
          const SizedBox(height: 8),
          if (big)
            Row(
              children: [
                for (var i = 0; i < acts.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(child: acts[i]),
                ],
              ],
            )
          else
            Wrap(spacing: 6, runSpacing: 6, children: acts),
        ],
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(context.lk.look.radius == 0 ? 0 : 10),
      border: Border.all(color: context.pal.line2),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: context.body(size: 12, c: context.pal.ink3),
    ),
  );
}

/// Alerts list with an empty state.
List<Widget> alertQueue(BuildContext context, {bool big = false, int? limit, void Function(String sessionId)? onOpen}) {
  final alerts = context.repo.alerts;
  if (alerts.isEmpty) return [const EmptyNote('Nothing needs you right now.')];
  final shown = limit == null ? alerts : alerts.take(limit);
  return [
    for (final a in shown) ...[
      AlertCard(a, big: big, onOpen: onOpen == null ? null : () => onOpen(a.sessionId)),
      const SizedBox(height: 8),
    ],
  ];
}

class FeedList extends StatefulWidget {
  const FeedList({super.key, this.limit = 40, this.onlySession});
  final int limit;
  final String? onlySession;

  @override
  State<FeedList> createState() => _FeedListState();
}

class _FeedListState extends State<FeedList> {
  /// Project shown, or null for all of them.
  String? _project;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final p = context.pal;
    final all = widget.onlySession == null;
    String projectOf(FeedItem f) => repo.session(f.sessionId)?.project ?? '';
    final projects = all
        ? ({for (final f in repo.feed) projectOf(f)}..remove('')).toList()
        : <String>[];
    projects.sort();
    if (_project != null && !projects.contains(_project)) _project = null;
    final items = repo.feed
        .where((f) => all || f.sessionId == widget.onlySession)
        .where((f) => _project == null || projectOf(f) == _project)
        .take(widget.limit)
        .toList();
    final hideRule = context.lk.look.id == LookId.calm;

    Widget chip(String label, String? value) {
      final on = _project == value;
      return Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 6),
        child: Semantics(
          button: true,
          selected: on,
          label: value == null ? 'All projects' : 'Project $label',
          child: GestureDetector(
            onTap: () => setState(() => _project = value),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: on ? p.accent : p.panel2,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: on ? p.accent : p.line2),
              ),
              child: Text(label, style: context.body(size: 12, w: FontWeight.w600, c: on ? p.accentInk : p.ink2)),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (projects.length > 1)
          Wrap(children: [chip('All projects', null), for (final pr in projects) chip(pr, pr)]),
        if (items.isEmpty) const EmptyNote('No activity yet.'),
        for (final f in items)
          AnimatedContainer(
            duration: const Duration(milliseconds: 1200),
            color: f.isNew ? p.accent.withValues(alpha: .18) : Colors.transparent,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            decoration: null,
            foregroundDecoration: hideRule
                ? null
                : BoxDecoration(
                    border: Border(bottom: BorderSide(color: p.line)),
                  ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(hhmmss(f.at.toLocal()), style: context.mono(size: 11, c: p.ink3)),
                const SizedBox(width: 8),
                if (all) ...[
                  Text(
                    repo.session(f.sessionId)?.agent.name ?? '',
                    style: context.body(
                      size: 12,
                      w: FontWeight.w600,
                      c: Color(repo.session(f.sessionId)?.agent.hue ?? 0xFF888888),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: f.text, style: context.body(size: 12, c: p.ink2)),
                        if (all && _project == null && projectOf(f).isNotEmpty)
                          TextSpan(text: '  ${projectOf(f)}', style: context.mono(size: 11, c: p.ink3)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class AgentDetail extends StatelessWidget {
  const AgentDetail(this.s, {super.key, this.onClose, this.onRemoved, this.showFeed = false, this.big = false, this.statCols = 4});
  final AgentSession s;
  final VoidCallback? onClose;

  /// Called after this card is removed; defaults to [onClose].
  final VoidCallback? onRemoved;
  final bool showFeed, big;
  final int statCols;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final p = context.pal;
    final c = context.lk.status(s.status);
    final doneN = ((s.progress ?? 0) / 100 * s.steps.length).floor();
    final mine = repo.alerts.where((a) => a.sessionId == s.id);
    final acts = <Widget>[
      if (s.status == AgentStatus.running) LookButton('Pause', onPressed: () => repo.setPaused(s.id, true)),
      if (s.status == AgentStatus.paused)
        LookButton('Resume', primary: true, onPressed: () => repo.setPaused(s.id, false)),
      LookButton('Open in ${s.agent.name}', onPressed: null),
      ConfirmButton(
        'Remove card',
        confirmLabel: 'Tap again to remove',
        onConfirmed: () async {
          await repo.removeSession(s.id);
          (onRemoved ?? onClose)?.call();
        },
      ),
    ];
    Widget stat(String k, String v) => Panel(
      kind: PanelKind.stat,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(k.toUpperCase(), style: context.body(size: 10, c: p.ink3).copyWith(letterSpacing: .6)),
          const SizedBox(height: 2),
          Text(
            v,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.mono(size: 14, c: p.ink),
          ),
        ],
      ),
    );
    final stats = [
      stat('Progress', s.progress == null ? '—' : '${s.progress}%'),
      stat('Elapsed', elapsed(s)),
      stat('Tokens', '${(s.tokens / 1000).toStringAsFixed(1)}k'),
      stat('Cost', money(s.costUsd, none: 'Not reported')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            MonoTile(s, size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.agent.name, style: context.display(size: context.lk.look.id == LookId.swiss ? 28 : 20)),
                  Text(
                    '${s.project} · started ${elapsed(s)} ago${s.host.isEmpty ? '' : ' · ${s.host}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.mono(size: 12, c: p.ink3),
                  ),
                ],
              ),
            ),
            StatusPill.of(s.status, context),
            if (onClose != null) ...[
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Close',
                child: GestureDetector(
                  onTap: onClose,
                  child: Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.panel,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: p.line2),
                    ),
                    child: Text('×', style: context.body(size: 16)),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),
        for (final a in mine) ...[AlertCard(a, big: big, inDetail: true), const SizedBox(height: 14)],
        Panel(
          kind: PanelKind.task,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CURRENT TASK', style: context.body(size: 11, c: p.ink3).copyWith(letterSpacing: .6)),
              const SizedBox(height: 10),
              Text(s.task, style: context.body(size: 14)),
              const SizedBox(height: 10),
              ProgressBar(value: (s.progress ?? 0) / 100, color: c),
              const SizedBox(height: 10),
              for (var i = 0; i < s.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < doneN ? p.done : null,
                          border: Border.all(
                            color: i < doneN ? p.done : (i == doneN && s.status != AgentStatus.idle ? c : p.line2),
                            width: i == doneN && s.status != AgentStatus.idle ? 4 : 1.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          s.steps[i],
                          style: context
                              .body(c: i < doneN ? p.ink3 : (i == doneN ? p.ink : p.ink2))
                              .copyWith(
                                decoration: i < doneN ? TextDecoration.lineThrough : null,
                                decorationColor: p.line2,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, cons) {
            final cols = statCols;
            final w = (cons.maxWidth - 8 * (cols - 1)) / cols;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final st in stats) SizedBox(width: w, child: st)],
            );
          },
        ),
        const SizedBox(height: 14),
        Panel(
          kind: PanelKind.task,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('TOKEN RATE · LAST 28 MIN', style: context.body(size: 11, c: p.ink3).copyWith(letterSpacing: .6)),
              const SizedBox(height: 8),
              Sparkline(values: s.tokenRate, color: c),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: acts),
        if (showFeed) ...[
          const SizedBox(height: 14),
          const SectionHead('Activity'),
          const SizedBox(height: 6),
          FeedList(limit: 8, onlySession: s.id),
        ],
      ],
    );
  }
}

class AgentTable extends StatelessWidget {
  const AgentTable({super.key, required this.onOpen, this.selectedId});
  final void Function(String id) onOpen;
  final String? selectedId;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final l = context.lk.look;
    TextStyle head = context.body(size: 11, w: FontWeight.w600, c: p.ink3).copyWith(letterSpacing: .6);
    Widget cell(Widget w, {int flex = 1, bool right = false}) => Expanded(
      flex: flex,
      child: Align(alignment: right ? Alignment.centerRight : Alignment.centerLeft, child: w),
    );
    final rows = context.repo.sorted;
    return Container(
      decoration: BoxDecoration(
        color: l.surface == SurfaceStyle.raised ? p.panel : p.panel,
        borderRadius: BorderRadius.circular(l.radius == 0 ? 0 : 12),
        border: Border.all(color: p.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: p.panel2,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                cell(Text('AGENT', style: head), flex: 3),
                cell(Text('STATUS', style: head), flex: 2),
                cell(Text('CURRENT TASK', style: head), flex: 5),
                cell(Text('PROGRESS', style: head), flex: 3),
                cell(Text('ELAPSED', style: head), flex: 2, right: true),
                cell(Text('COST', style: head), flex: 2, right: true),
                const SizedBox(width: 12),
                cell(Text('LAST ACTIVITY', style: head), flex: 4),
              ],
            ),
          ),
          for (final s in rows)
            Semantics(
              button: true,
              label: '${s.agent.name}, ${s.status.label}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onOpen(s.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: selectedId == s.id ? Color.alphaBlend(p.accent.withValues(alpha: .1), p.panel) : null,
                    border: Border(
                      top: BorderSide(color: p.line),
                      left: BorderSide(
                        color: s.status == AgentStatus.waiting
                            ? p.wait
                            : s.status == AgentStatus.error
                            ? p.err
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      cell(
                        Row(
                          children: [
                            MonoTile(s, size: 24),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                s.agent.name,
                                overflow: TextOverflow.ellipsis,
                                style: context.body(w: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        flex: 3,
                      ),
                      cell(StatusPill.of(s.status, context), flex: 2),
                      cell(
                        Text(
                          s.task,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.body(c: p.ink2),
                        ),
                        flex: 5,
                      ),
                      cell(
                        Row(
                          children: [
                            Expanded(
                              child: ProgressBar(value: (s.progress ?? 0) / 100, color: context.lk.status(s.status)),
                            ),
                            SizedBox(
                              width: 38,
                              child: Text(
                                '${s.progress ?? 0}%',
                                textAlign: TextAlign.right,
                                style: context.mono(size: 11),
                              ),
                            ),
                          ],
                        ),
                        flex: 3,
                      ),
                      cell(Text(elapsed(s), style: context.mono()), flex: 2, right: true),
                      cell(
                        Text(
                          money(s.costUsd, none: 'n/a'),
                          style: context
                              .mono(c: s.costUsd == null ? p.ink3 : p.ink2)
                              .copyWith(fontStyle: s.costUsd == null ? FontStyle.italic : null),
                        ),
                        flex: 2,
                        right: true,
                      ),
                      const SizedBox(width: 12),
                      cell(LastAction(s, showProject: true), flex: 4),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tap-to-open topic section used on the folded phone.
class TopicSection extends StatelessWidget {
  const TopicSection({
    super.key,
    required this.title,
    required this.summary,
    required this.open,
    required this.onToggle,
    required this.body,
  });
  final String title, summary;
  final bool open;
  final VoidCallback onToggle;
  final Widget Function() body;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Panel(
      kind: PanelKind.topic,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                child: Row(
                  children: [
                    AnimatedRotation(
                      turns: open ? .25 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Text('›', style: context.body(size: 18, c: open ? p.accent : p.ink3)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(title, style: context.body(size: 14, w: FontWeight.w600)),
                    ),
                    Text(summary, style: context.mono(size: 12, c: p.ink3)),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: p.line)),
              ),
              child: body(),
            ),
        ],
      ),
    );
  }
}

/// Small horizontal bar with a label and value (spend and progress topics).
class LabeledBar extends StatelessWidget {
  const LabeledBar({super.key, required this.label, required this.value, required this.color, required this.trailing});
  final String label, trailing;
  final double value;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      children: [
        SizedBox(
          width: 86,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.body(size: 12, c: context.pal.ink2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ProgressBar(value: value, color: color),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 70,
          child: Text(trailing, textAlign: TextAlign.right, style: context.mono(size: 11)),
        ),
      ],
    ),
  );
}

class GearButton extends StatelessWidget {
  const GearButton({super.key});
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Settings',
    child: IconButton(
      onPressed: AppScope.of(context).onOpenSettings,
      icon: Icon(Icons.settings_outlined, color: context.pal.ink2, size: 20),
      tooltip: 'Settings',
    ),
  );
}

/// Pc view toggle convenience.
bool useTable(BuildContext c) => c.settings.pcView == PcView.table;


/// The last thing an agent did, when, and in which project. Updates live as
/// each hook event arrives.
class LastAction extends StatelessWidget {
  const LastAction(this.s, {super.key, this.showProject = false});
  final AgentSession s;
  final bool showProject;

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (s.lastLine.isEmpty) {
      return Text('No actions yet', style: context.body(size: 12, c: p.ink3));
    }
    return Row(
      children: [
        Text('▸ ', style: context.body(size: 12, c: p.accent)),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: s.lastLine, style: context.body(size: 12, c: p.ink)),
                TextSpan(text: '  ${ago(s.updatedAt)}', style: context.mono(size: 11, c: p.ink3)),
                if (showProject && s.project.isNotEmpty)
                  TextSpan(text: ' · ${s.project}', style: context.mono(size: 11, c: p.ink3)),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: 'Last action: ${s.lastLine}, ${ago(s.updatedAt)}'
                '${showProject && s.project.isNotEmpty ? ', in ${s.project}' : ''}',
          ),
        ),
      ],
    );
  }
}
