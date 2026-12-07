import 'dart:async';
import 'dart:ui' show DisplayFeature, DisplayFeatureType;

import 'package:material_ui/material_ui.dart';

import '../models/agent.dart';
import '../widgets/answer.dart';
import '../widgets/answer_all.dart';
import '../widgets/components.dart';
import '../widgets/primitives.dart';

/// Which layout the current window gets.
enum LayoutKind { pc, ipadLandscape, ipadPortrait, foldClosed, foldOpen }

/// Picks a layout from the window size and the display's fold.
///
/// The Pixel Fold reports its crease through `MediaQuery.displayFeatures`
/// when unfolded; we split on it. Without a reported fold, a near-square
/// 600–1000 px window (an unfolded phone or a small tablet window) also gets
/// the two-pane fold layout.
LayoutKind pickLayout(Size size, List<DisplayFeature> features, {bool desktop = false}) {
  final w = size.width, h = size.height;
  final fold = verticalFold(features, size);
  if (fold != null) return LayoutKind.foldOpen;
  if (w < 600) return LayoutKind.foldClosed;
  final aspect = w / h;
  if (w < 1000 && aspect > .8 && aspect < 1.25) return LayoutKind.foldOpen;
  if (desktop || w >= 1440) return w >= 1100 ? LayoutKind.pc : LayoutKind.ipadPortrait;
  return w > h ? LayoutKind.ipadLandscape : LayoutKind.ipadPortrait;
}

/// The vertical fold or hinge splitting the window into left and right, if
/// any.
Rect? verticalFold(List<DisplayFeature> features, Size size) {
  for (final f in features) {
    if (f.type == DisplayFeatureType.cutout) continue;
    final b = f.bounds;
    if (b.height >= size.height * .9 && b.left > 0 && b.right < size.width) return b;
  }
  return null;
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, this.forceLayout, this.clock = true});

  /// Override for tests and screenshots.
  final LayoutKind? forceLayout;
  final bool clock;

  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  String? _sel;
  bool _detailOpen = false;
  final Map<String, bool> _topics = {};
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    if (widget.clock) _clock = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  /// Tapping an agent: if it is waiting on a question, answer it first;
  /// otherwise show its detail.
  void _open(String id) {
    final repo = context.repo;
    final waiting = repo.alerts.where((a) => a.sessionId == id && a.needsAnswer).firstOrNull;
    if (waiting != null) {
      showAnswerSheet(context, repo, waiting, onDetails: () => _showDetail(id));
      return;
    }
    _showDetail(id);
  }

  void _answerAll() => showAnswerAll(context, context.repo, onDetails: _showDetail);

  void _showDetail(String id) => setState(() {
    _sel = id;
    _detailOpen = true;
  });
  void _close() => setState(() => _detailOpen = false);

  AgentSession? _selected(BuildContext context) {
    final r = context.repo;
    return (_sel == null ? null : r.session(_sel!)) ?? (r.sorted.isEmpty ? null : r.sorted.first);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final platform = Theme.of(context).platform;
    final desktop =
        platform == TargetPlatform.windows || platform == TargetPlatform.macOS || platform == TargetPlatform.linux;
    final kind = widget.forceLayout ?? pickLayout(mq.size, mq.displayFeatures, desktop: desktop);
    return LookBackground(
      child: switch (kind) {
        LayoutKind.pc => _pc(context),
        LayoutKind.ipadLandscape => _ipad(context),
        LayoutKind.ipadPortrait => _ipadPortrait(context),
        LayoutKind.foldClosed => _cover(context),
        LayoutKind.foldOpen => _inner(context, verticalFold(mq.displayFeatures, mq.size)),
      },
    );
  }

  // ---------------------------------------------------------------- PC
  Widget _pc(BuildContext context) {
    final p = context.pal;
    final r = context.repo;
    final sel = _selected(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 60,
          decoration: BoxDecoration(
            color: context.lk.look.id.name == 'calm' ? Colors.transparent : p.panel,
            border: Border(right: BorderSide(color: p.line)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Column(
            children: [
              const Padding(padding: EdgeInsets.only(bottom: 16, top: 6), child: Brand(markOnly: true)),
              Icon(Icons.grid_view_rounded, color: p.ink, size: 20),
              const SizedBox(height: 22),
              Icon(Icons.notifications_none_rounded, color: p.ink3, size: 20),
              const SizedBox(height: 22),
              Icon(Icons.format_list_bulleted_rounded, color: p.ink3, size: 20),
              const SizedBox(height: 10),
              const GearButton(),
            ],
          ),
        ),
        Expanded(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Brand(),
                      const SizedBox(width: 14),
                      LiveDot(label: r.isLive ? 'Live' : 'Demo data', live: r.isLive),
                      const Spacer(),
                      Text(hhmmss(DateTime.now()), style: context.mono(size: 12)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  StatTiles(const [
                    TileKey.running,
                    TileKey.need,
                    TileKey.err,
                    TileKey.done,
                    TileKey.spend,
                  ], onNeedsYou: _answerAll),
                  const SizedBox(height: 16),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: 20, right: 4),
                      child: useTable(context)
                          ? AgentTable(onOpen: _open, selectedId: _detailOpen ? _sel : null)
                          : _cardGrid(context, 3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Container(
          width: 360,
          decoration: BoxDecoration(
            color: p.panel2,
            border: Border(left: BorderSide(color: p.line)),
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          NeedsYouHead(onAnswerAll: _answerAll),
                          const SizedBox(height: 10),
                          ...alertQueue(context, onOpen: _showDetail),
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: p.line),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SectionHead('Live feed'),
                          const SizedBox(height: 10),
                          const FeedList(limit: 40),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (_detailOpen && sel != null)
                Positioned.fill(
                  child: Container(
                    color: Color.alphaBlend(p.panel2, p.ground),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: AgentDetail(sel, onClose: _close, showFeed: true, statCols: 2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cardGrid(BuildContext context, int cols, {double gap = 12}) {
    final list = context.repo.sorted;
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final s in list)
              SizedBox(
                width: w,
                child: AgentCard(s, selected: _detailOpen && _sel == s.id, onTap: () => _open(s.id)),
              ),
          ],
        );
      },
    );
  }

  Widget _chips(BuildContext context, {bool errors = true}) {
    final r = context.repo;
    final p = context.pal;
    Widget chip(String n, String label, {bool hot = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: p.panel2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: hot ? p.wait : p.line),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: n,
              style: context.mono(size: 13, w: FontWeight.w600, c: hot ? p.wait : p.ink),
            ),
            TextSpan(
              text: ' $label',
              style: context.body(size: 13, c: hot ? p.wait : p.ink),
            ),
          ],
        ),
      ),
    );
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        chip('${r.runningCount}', 'running'),
        chip('${r.alerts.length}', 'need you', hot: r.alerts.isNotEmpty),
        if (errors) chip('${r.errorCount}', 'errors'),
        chip(money(r.spendToday, none: '\$0.00'), 'today'),
      ],
    );
  }

  Widget _ipadHeader(BuildContext context, {bool errors = true}) {
    final p = context.pal;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
      decoration: BoxDecoration(
        color: p.panel,
        border: Border(bottom: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            const Brand(size: 18),
            const SizedBox(width: 16),
            LiveDot(
              label: '${context.repo.isLive ? 'Live' : 'Demo'} · ${hhmm(DateTime.now())}',
              live: context.repo.isLive,
            ),
            const GearButton(),
            const Spacer(),
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: _chips(context, errors: errors),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------ iPad landscape
  Widget _ipad(BuildContext context) {
    final r = context.repo;
    final p = context.pal;
    final sel = _selected(context);
    return Column(
      children: [
        _ipadHeader(context),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 420,
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: p.line)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (r.alerts.isNotEmpty) ...[
                        NeedsYouHead(onAnswerAll: _answerAll),
                        const SizedBox(height: 10),
                        ...alertQueue(context, onOpen: _showDetail),
                        const SizedBox(height: 6),
                      ],
                      SectionHead('Agents', count: r.sessions.length),
                      const SizedBox(height: 10),
                      for (final s in r.sorted) ...[
                        AgentRow(s, selected: sel?.id == s.id, onTap: () => _open(s.id)),
                        const SizedBox(height: 4),
                      ],
                    ],
                  ),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(26, 22, 26, 22),
                  child: sel == null
                      ? const EmptyNote('No agents yet.')
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 14, child: AgentDetail(sel)),
                            const SizedBox(width: 20),
                            Expanded(
                              flex: 10,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SectionHead('Activity · ${sel.agent.name}'),
                                  const SizedBox(height: 8),
                                  FeedList(limit: 10, onlySession: sel.id),
                                  const SizedBox(height: 16),
                                  const SectionHead('All agents'),
                                  const SizedBox(height: 8),
                                  const FeedList(limit: 10),
                                ],
                              ),
                            ),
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

  // ------------------------------------------------------- iPad portrait
  Widget _ipadPortrait(BuildContext context) {
    final r = context.repo;
    final p = context.pal;
    final sel = _selected(context);
    final width = MediaQuery.sizeOf(context).width;
    return Stack(
      children: [
        Column(
          children: [
            _ipadHeader(context, errors: false),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (r.alerts.isNotEmpty) ...[
                      NeedsYouHead(onAnswerAll: _answerAll),
                      const SizedBox(height: 10),
                      LayoutBuilder(
                        builder: (context, c) {
                          final w = (c.maxWidth - 10) / 2;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              for (final a in r.alerts)
                                SizedBox(
                                  width: w,
                                  child: AlertCard(a, onOpen: () => _showDetail(a.sessionId)),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],
                    SectionHead('Agents', count: r.sessions.length),
                    const SizedBox(height: 10),
                    _cardGrid(context, 2),
                    const SizedBox(height: 16),
                    const SectionHead('Live feed'),
                    const SizedBox(height: 8),
                    const FeedList(limit: 12),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (_detailOpen && sel != null) ...[
          Positioned.fill(
            child: GestureDetector(
              onTap: _close,
              child: Container(color: const Color(0x59050810)),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            bottom: 0,
            width: width < 700 ? width : 620,
            child: Container(
              decoration: BoxDecoration(
                color: Color.alphaBlend(p.panel2, p.ground),
                border: Border(left: BorderSide(color: p.line)),
                boxShadow: const [
                  BoxShadow(color: Color(0x73000000), blurRadius: 60, offset: Offset(-30, 0), spreadRadius: -20),
                ],
              ),
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(22),
                  child: AgentDetail(sel, onClose: _close, showFeed: true),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  // -------------------------------------------------- Fold closed (phone)
  Widget _cover(BuildContext context) {
    final r = context.repo;
    final p = context.pal;
    final sel = _selected(context);
    final active = r.sorted.where((s) => s.status.isActive).toList();
    final rest = r.sorted.where((s) => !s.status.isActive).toList();
    final showAll = _topics['queue'] ?? false;
    bool open(String k) => _topics[k] ?? false;
    void toggle(String k) => setState(() => _topics[k] = !open(k));
    final paid = r.sessions.where((s) => s.costUsd != null).toList()..sort((a, b) => b.costUsd!.compareTo(a.costUsd!));
    final maxC = paid.isEmpty ? 1.0 : paid.first.costUsd!.clamp(0.01, double.infinity);
    final unpaid = r.sessions.where((s) => s.costUsd == null).map((s) => s.agent.name).toList();

    Widget plainList(List<(String, String, String)> items) => Column(
      children: [
        for (final (n, t, w) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n, style: context.body(size: 12, w: FontWeight.w600)),
                      Text(
                        t,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.body(size: 12, c: p.ink3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(w, style: context.mono(size: 11, c: p.ink3)),
              ],
            ),
          ),
      ],
    );

    final main = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Brand(size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: LiveDot(
                          label: '${r.isLive ? 'Live' : 'Demo'} · ${hhmm(DateTime.now())}',
                          live: r.isLive,
                        ),
                      ),
                    ),
                    const GearButton(),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: StatTiles(
                    const [TileKey.running, TileKey.need, TileKey.err, TileKey.spend],
                    gap: 6,
                    compact: true,
                    onNeedsYou: _answerAll,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  NeedsYouHead(onAnswerAll: _answerAll),
                  const SizedBox(height: 8),
                  ...alertQueue(context, big: true, limit: showAll ? null : 2, onOpen: _showDetail),
                  if (r.alerts.length > 2)
                    LookButton(
                      showAll ? 'Show fewer' : 'Show ${r.alerts.length - 2} more',
                      onPressed: () => toggle('queue'),
                    ),
                  const SizedBox(height: 16),
                  SectionHead('Working now', count: active.length),
                  const SizedBox(height: 8),
                  if (active.isEmpty) const EmptyNote('No agents are working.'),
                  for (final s in active) ...[
                    AgentRow(s, boxed: true, onTap: () => _open(s.id)),
                    const SizedBox(height: 6),
                  ],
                  const SizedBox(height: 10),
                  const SectionHead('More'),
                  const SizedBox(height: 8),
                  for (final t in [
                    TopicSection(
                      title: 'Spend and tokens',
                      summary: money(r.spendToday, none: '\$0.00'),
                      open: open('spend'),
                      onToggle: () => toggle('spend'),
                      body: () => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _kv(context, 'Today', money(r.spendToday, none: '\$0.00')),
                          _kv(context, 'Tokens today', '${(r.tokensToday / 1e6).toStringAsFixed(2)}M'),
                          const SizedBox(height: 10),
                          for (final s in paid)
                            LabeledBar(
                              label: s.agent.name,
                              value: s.costUsd! / maxC,
                              color: Color(s.agent.hue),
                              trailing: money(s.costUsd),
                            ),
                          if (unpaid.isNotEmpty)
                            Text(
                              'No cost data from ${unpaid.join(' and ')}.',
                              style: context.body(size: 11, c: p.ink3),
                            ),
                        ],
                      ),
                    ),
                    TopicSection(
                      title: 'Progress by agent',
                      summary: '${active.length} active',
                      open: open('progress'),
                      onToggle: () => toggle('progress'),
                      body: () => Column(
                        children: [
                          for (final s in [...active, ...r.sessions.where((s) => s.status == AgentStatus.paused)])
                            LabeledBar(
                              label: s.agent.name,
                              value: (s.progress ?? 0) / 100,
                              color: context.lk.status(s.status),
                              trailing: '${s.progress ?? 0}% · ${elapsed(s)}',
                            ),
                        ],
                      ),
                    ),
                    TopicSection(
                      title: 'Paused and idle agents',
                      summary: '${rest.length}',
                      open: open('others'),
                      onToggle: () => toggle('others'),
                      body: () => Column(children: [for (final s in rest) AgentRow(s, onTap: () => _open(s.id))]),
                    ),
                    TopicSection(
                      title: 'Live feed',
                      summary: '${r.feed.length} events',
                      open: open('feed'),
                      onToggle: () => toggle('feed'),
                      body: () => const FeedList(limit: 15),
                    ),
                    TopicSection(
                      title: 'Finished today',
                      summary: '${r.finishedToday.length}',
                      open: open('finished'),
                      onToggle: () => toggle('finished'),
                      body: () => r.finishedToday.isEmpty
                          ? const EmptyNote('Nothing finished yet today.')
                          : plainList([for (final f in r.finishedToday) (f.agentName, f.task, f.when)]),
                    ),
                    TopicSection(
                      title: 'Upcoming runs',
                      summary: r.upcomingRuns.isEmpty ? 'none' : 'next ${r.upcomingRuns.first.when}',
                      open: open('runs'),
                      onToggle: () => toggle('runs'),
                      body: () => r.upcomingRuns.isEmpty
                          ? const EmptyNote('No scheduled runs.')
                          : plainList([for (final u in r.upcomingRuns) (u.agentName, u.task, u.when)]),
                    ),
                  ]) ...[t, const SizedBox(height: 6)],
                ],
              ),
            ),
          ),
        ],
      ),
    );

    return Stack(
      children: [
        Positioned.fill(child: main),
        if (_detailOpen && sel != null)
          Positioned.fill(
            child: LookBackground(
              child: SafeArea(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _close,
                        child: Text(
                          '‹ Back',
                          style: context.body(size: 15, w: FontWeight.w600, c: p.accent),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 30),
                        child: AgentDetail(sel, onRemoved: _close, showFeed: true, big: true, statCols: 2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: context.body(c: context.pal.ink2)),
        ),
        Text(
          v,
          style: context.mono(size: 13, w: FontWeight.w500, c: context.pal.ink),
        ),
      ],
    ),
  );

  // ---------------------------------------------------- Fold open (inner)
  Widget _inner(BuildContext context, Rect? fold) {
    final r = context.repo;
    final sel = _selected(context);
    return LayoutBuilder(
      builder: (context, c) {
        // Split exactly on the crease when the device reports it, else halfway.
        final leftW = fold?.left ?? c.maxWidth / 2;
        final rightX = fold?.right ?? c.maxWidth / 2;
        return SafeArea(
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: leftW,
                child: Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 14, 4, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Brand(),
                                const Spacer(),
                                LiveDot(
                                  label: '${r.isLive ? 'Live' : 'Demo'} · ${hhmm(DateTime.now())}',
                                  live: r.isLive,
                                ),
                                const GearButton(),
                              ],
                            ),
                            const SizedBox(height: 12),
                            StatTiles(
                              const [TileKey.running, TileKey.need, TileKey.spend],
                              gap: 8,
                              compact: true,
                              onNeedsYou: _answerAll,
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(18, 0, 4, 22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (r.alerts.isNotEmpty) ...[
                                NeedsYouHead(onAnswerAll: _answerAll),
                                const SizedBox(height: 8),
                                ...alertQueue(context, limit: 2, onOpen: _showDetail),
                                if (r.alerts.length > 2) EmptyNote('+${r.alerts.length - 2} more in the queue'),
                                const SizedBox(height: 8),
                              ],
                              SectionHead('Agents', count: r.sessions.length),
                              const SizedBox(height: 8),
                              for (final s in r.sorted)
                                AgentRow(s, selected: sel?.id == s.id, onTap: () => _open(s.id)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: rightX,
                right: 0,
                top: 0,
                bottom: 0,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 20, 18, 22),
                  child: sel == null
                      ? const EmptyNote('No agents yet.')
                      : AgentDetail(sel, showFeed: true, statCols: 2),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
