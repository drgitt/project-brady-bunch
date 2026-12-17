import 'dart:async';
import 'dart:math';

import '../models/agent.dart';
import 'repository.dart';

/// In-app simulation that mirrors the clickable prototype. Used when no
/// Supabase URL is configured, for demos and for screenshots.
class MockRepository extends AgentRepository {
  MockRepository({this.tick = const Duration(milliseconds: 1500), int? seed}) : _rnd = Random(seed);

  final Duration tick;
  final Random _rnd;
  Timer? _timer;
  int _alertSeq = 3;

  final List<AgentSession> _sessions = [];
  final List<AgentAlert> _alerts = [];
  final List<FeedItem> _feed = [];
  final List<FinishedItem> _finished = [
    const FinishedItem('Grok', 'Daily digest of posts from followed AI researchers', '04:12'),
    const FinishedItem('Claude Code', 'Fix flaky auth tests', '02:47'),
    const FinishedItem('Cursor', 'Upgrade React Native to 0.79', '01:30'),
    const FinishedItem('Perplexity', 'Summarise new fold-device UX research', '00:58'),
  ];

  @override
  List<AgentSession> get sessions => _sessions;
  @override
  List<AgentAlert> get alerts => _alerts;
  @override
  List<FeedItem> get feed => _feed;
  @override
  List<FinishedItem> get finishedToday => _finished;
  @override
  List<UpcomingRun> get upcomingRuns => const [
    UpcomingRun('Hermes', 'Check backups and rotate logs', '06:00'),
    UpcomingRun('Grok', 'Daily researcher digest', '07:30'),
    UpcomingRun('Perplexity', 'Weekly market scan', 'Mon 09:00'),
  ];
  @override
  bool get isLive => false;

  double _r(double a, double b) => a + _rnd.nextDouble() * (b - a);

  AgentSession _mk(
    String kind,
    AgentStatus st,
    String project,
    String task,
    int? progress,
    int tokens,
    double? cost,
    int startedMin,
    List<String> steps,
    List<String> lines,
  ) {
    final quiet = st == AgentStatus.idle || st == AgentStatus.done;
    return AgentSession(
      id: kind,
      agent: AgentKind.byId(kind),
      status: st,
      host: 'windows-pc',
      project: project,
      task: task,
      progress: progress,
      tokens: tokens,
      costUsd: cost,
      startedAt: DateTime.now().subtract(Duration(minutes: startedMin)),
      steps: steps,
      lines: lines,
      tokenRate: List.generate(28, (i) => quiet ? _r(0, 2) : _r(4, 14) + sin(i / 3) * 3),
    );
  }

  void seed() {
    _sessions
      ..clear()
      ..addAll([
        _mk(
          'claude-code',
          AgentStatus.running,
          'agent-os / api',
          'Write the websocket event bus that streams agent status to every client',
          62,
          412800,
          3.18,
          38,
          ['Read existing schema', 'Draft event types', 'Implement bus', 'Write tests', 'Open pull request'],
          [
            'ran 14 tests, 14 passed',
            'edited src/bus/stream.ts',
            'added reconnect backoff',
            'reading src/types/events.ts',
          ],
        ),
        _mk(
          'codex',
          AgentStatus.waiting,
          'billing-svc',
          'Migrate invoices table to new currency column',
          48,
          188200,
          1.42,
          22,
          ['Inspect schema', 'Write migration', 'Run on staging', 'Run on production'],
          ['migration passed on staging', 'wants to run migration on production', 'generated 0042_currency.sql'],
        ),
        _mk(
          'cursor',
          AgentStatus.running,
          'mobile-app',
          'Refactor fold-aware layout hooks into a shared package',
          81,
          96400,
          0.74,
          51,
          ['Find hook usages', 'Extract package', 'Update imports', 'Fix type errors', 'Run app build'],
          ['fixed 6 type errors', 'updated 23 imports', 'moved useHinge to @ui/fold'],
        ),
        _mk(
          'gemini',
          AgentStatus.error,
          'research-notes',
          'Summarise 40 PDFs on on-device inference into a brief',
          33,
          251000,
          0.96,
          17,
          ['Fetch documents', 'Extract text', 'Summarise each', 'Write brief'],
          ['failed: 3 PDFs are scanned images, OCR not enabled', 'summarised 13 of 40', 'extracted text from 37 files'],
        ),
        _mk(
          'perplexity',
          AgentStatus.running,
          'market scan',
          'Compare pricing of five hosted agent platforms',
          44,
          58200,
          0.31,
          9,
          ['Search sources', 'Read pricing pages', 'Build comparison', 'Cite sources'],
          ['read 7 pricing pages', 'found 18 sources'],
        ),
        _mk(
          'grok',
          AgentStatus.done,
          'x-digest',
          'Daily digest of posts from followed AI researchers',
          100,
          73900,
          0.22,
          64,
          ['Fetch posts', 'Cluster topics', 'Write digest'],
          ['digest ready: 9 topics, 41 posts', 'clustered into 9 topics'],
        ),
        _mk(
          'antigravity',
          AgentStatus.waiting,
          'landing-site',
          'Build and verify the pricing page in the browser',
          27,
          142300,
          0.88,
          12,
          ['Scaffold page', 'Implement sections', 'Browser check', 'Fix visual issues'],
          ['took 3 screenshots', 'implemented hero and plans grid'],
        ),
        _mk(
          'hermes',
          AgentStatus.idle,
          'home-lab',
          'Waiting for next scheduled run at 06:00',
          0,
          0,
          null,
          0,
          ['Check backups', 'Rotate logs', 'Report'],
          ['last run finished cleanly'],
        ),
        _mk(
          'openclaw',
          AgentStatus.paused,
          'inbox',
          'Sort and draft replies for unread email',
          55,
          33100,
          null,
          30,
          ['Read inbox', 'Label threads', 'Draft replies'],
          ['paused by you', 'drafted 4 replies', 'labelled 31 threads'],
        ),
      ]);
    _alerts
      ..clear()
      ..addAll([
        AgentAlert(
          id: '1',
          sessionId: 'codex',
          kind: AlertKind.approval,
          text: 'Run migration 0042 on production database billing-prod?',
          at: DateTime.now().subtract(const Duration(minutes: 4)),
        ),
        AgentAlert(
          id: '2',
          sessionId: 'gemini',
          kind: AlertKind.error,
          text: '3 PDFs are scanned images. Enable OCR and retry?',
          at: DateTime.now().subtract(const Duration(seconds: 90)),
        ),
        AgentAlert(
          id: '3',
          sessionId: 'antigravity',
          kind: AlertKind.question,
          text: 'Antigravity has 2 questions about the pricing page',
          questions: const [
            AgentQuestion(
              header: 'Plans',
              prompt: 'Which plans should the pricing page show?',
              options: ['Free, Pro, Team', 'Free, Pro, Team, Enterprise'],
            ),
            AgentQuestion(
              header: 'Hero',
              prompt: 'What headline should the hero use?',
              allowText: true,
              options: ['Ship agents, not tickets'],
            ),
          ],
          at: DateTime.now().subtract(const Duration(seconds: 40)),
        ),
      ]);
    _feed.clear();
    for (final s in _sessions) {
      for (final l in s.lines.reversed) {
        _feed.add(
          FeedItem(
            sessionId: s.id,
            text: l,
            at: DateTime.now().subtract(Duration(seconds: _r(30, 900).round())),
          ),
        );
      }
    }
    _feed.sort((a, b) => b.at.compareTo(a.at));
  }

  @override
  Future<void> start() async {
    seed();
    notifyListeners();
    _timer?.cancel();
    if (tick > Duration.zero) _timer = Timer.periodic(tick, (_) => step());
  }

  static const _chatter = {
    'claude-code': [
      'edited src/bus/client.ts',
      'ran 18 tests, 18 passed',
      'added heartbeat every 15s',
      'refactored retry logic',
    ],
    'codex': ['checked row counts', 'verified foreign keys', 'wrote rollback script'],
    'cursor': ['fixed lint in 4 files', 'ran app build, passed', 'removed dead code'],
    'gemini': ['ran OCR on scanned PDFs', 'summarised 5 more papers', 'drafted brief outline'],
    'perplexity': ['read 3 more pricing pages', 'found per-seat vs usage split', 'added 4 citations'],
    'antigravity': ['screenshot at 1280px', 'fixed button contrast', 'implemented FAQ section'],
    'hermes': ['backups verified', 'rotated 12 log files'],
    'openclaw': ['drafted 2 replies', 'labelled 6 threads'],
  };
  final Map<String, String> _asks = {
    'claude-code': 'Push branch feat/event-bus and open a pull request?',
    'cursor': 'Delete 3 unused files in packages/ui?',
    'antigravity': 'Install @playwright/test as a dev dependency?',
    'perplexity': 'Use a paid source to read the full report?',
    'openclaw': 'Send 4 drafted replies from your Gmail?',
  };

  void _log(AgentSession s, String text) {
    _feed.insert(0, FeedItem(sessionId: s.id, text: text, isNew: true));
    s.lines.insert(0, text);
    s.updatedAt = DateTime.now();
    if (_feed.length > 120) _feed.removeLast();
  }

  void _finish(AgentSession s) {
    s.status = AgentStatus.done;
    _log(s, 'finished task');
    _finished.insert(0, FinishedItem(s.agent.name, s.task, 'just now'));
    if (interruptOnFinished) {
      _alerts.add(
        AgentAlert(id: '${_alertSeq++}', sessionId: s.id, kind: AlertKind.finished, text: 'Finished: ${s.task}'),
      );
    }
  }

  /// Advances the simulation one tick. Public for tests.
  void step() {
    for (final f in _feed) {
      f.isNew = false;
    }
    for (final s in _sessions) {
      s.tokenRate.removeAt(0);
      if (s.status == AgentStatus.running) {
        s.tokenRate.add(_r(5, 16));
        s.progress = min(100, (s.progress ?? 0) + _r(0, 3).round());
        final tk = _r(800, 3200).round();
        s.tokens += tk;
        if (s.costUsd != null) s.costUsd = s.costUsd! + tk * 0.0000075;
        if (_rnd.nextDouble() < .18) {
          final c = _chatter[s.agent.id] ?? const ['working'];
          _log(s, c[_rnd.nextInt(c.length)]);
        }
        if ((s.progress ?? 0) >= 100) {
          _finish(s);
        } else if (_asks.containsKey(s.agent.id) &&
            (s.progress ?? 0) > 70 &&
            _rnd.nextDouble() < .04 &&
            !_alerts.any((a) => a.sessionId == s.id)) {
          s.status = AgentStatus.waiting;
          _log(s, 'waiting for your approval');
          _alerts.insert(
            0,
            AgentAlert(
              id: '${_alertSeq++}',
              sessionId: s.id,
              kind: AlertKind.approval,
              text: _asks.remove(s.agent.id)!,
            ),
          );
        }
      } else {
        s.tokenRate.add(_r(0, 1.5));
      }
    }
    notifyListeners();
  }

  /// Finishes the running agent closest to done (Settings "try it" button).
  void finishClosest() {
    final running = _sessions.where((s) => s.status == AgentStatus.running).toList()
      ..sort((a, b) => (b.progress ?? 0).compareTo(a.progress ?? 0));
    if (running.isEmpty) return;
    running.first.progress = 100;
    _finish(running.first);
    notifyListeners();
  }

  @override
  Future<void> resolveAlert(String alertId, String resolution) async {
    final i = _alerts.indexWhere((a) => a.id == alertId);
    if (i < 0) return;
    final al = _alerts.removeAt(i);
    final s = session(al.sessionId);
    if (s != null) {
      switch (resolution) {
        case 'approve':
          s.status = AgentStatus.running;
          _log(s, 'approved by you, continuing');
        case 'deny':
          s.status = AgentStatus.paused;
          _log(s, 'denied by you, paused');
        case 'retry':
          s.status = AgentStatus.running;
          _log(s, 'retrying');
        default:
          if (s.status == AgentStatus.error) {
            s.status = AgentStatus.paused;
            _log(s, 'error dismissed, paused');
          }
      }
    }
    notifyListeners();
  }

  @override
  Future<void> answer(String alertId, List<String> answers) async {
    final i = _alerts.indexWhere((a) => a.id == alertId);
    if (i < 0) return;
    final al = _alerts.removeAt(i);
    final s = session(al.sessionId);
    if (s != null) {
      final denied = al.kind == AlertKind.approval && answers.firstOrNull == 'Deny';
      s.status = denied ? AgentStatus.paused : AgentStatus.running;
      _log(s, denied ? 'denied by you, paused' : 'answered by you: ${answers.join(' · ')}');
    }
    notifyListeners();
  }

  @override
  Future<void> setPaused(String sessionId, bool paused) async {
    final s = session(sessionId);
    if (s == null) return;
    s.status = paused ? AgentStatus.paused : AgentStatus.running;
    _log(s, paused ? 'paused by you' : 'resumed by you');
    notifyListeners();
  }

  @override
  Future<void> removeSession(String sessionId) async {
    _sessions.removeWhere((s) => s.id == sessionId);
    _alerts.removeWhere((a) => a.sessionId == sessionId);
    _feed.removeWhere((f) => f.sessionId == sessionId);
    notifyListeners();
  }

  @override
  Future<void> clearBoard() async {
    _timer?.cancel();
    _sessions.clear();
    _alerts.clear();
    _feed.clear();
    _finished.clear();
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
