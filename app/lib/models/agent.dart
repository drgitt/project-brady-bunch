/// Core data model shared by every layout.
///
/// One [AgentSession] is the latest known state of one agent run on one
/// machine. The backend keeps a row per session; the app shows them sorted
/// so whatever needs Shaun comes first.
library;

enum AgentStatus { waiting, error, running, stale, paused, done, idle, ended }

extension AgentStatusX on AgentStatus {
  String get label => switch (this) {
    AgentStatus.running => 'Running',
    AgentStatus.waiting => 'Needs you',
    AgentStatus.error => 'Error',
    AgentStatus.done => 'Done',
    AgentStatus.idle => 'Idle',
    AgentStatus.paused => 'Paused',
    AgentStatus.stale => 'Quiet',
    AgentStatus.ended => 'Ended',
  };

  /// Sort order: things that need attention first.
  int get rank => index;

  bool get isActive => this == AgentStatus.running || this == AgentStatus.waiting || this == AgentStatus.error;

  static AgentStatus parse(String? s) => switch (s) {
    'working' || 'running' => AgentStatus.running,
    'waiting_on_user' || 'waiting' => AgentStatus.waiting,
    'error' => AgentStatus.error,
    'done' => AgentStatus.done,
    'paused' => AgentStatus.paused,
    'stale' => AgentStatus.stale,
    'ended' => AgentStatus.ended,
    _ => AgentStatus.idle,
  };
}

/// Static facts about each kind of agent (name, monogram, brand hue).
class AgentKind {
  const AgentKind(this.id, this.name, this.mono, this.hue);
  final String id;
  final String name;
  final String mono;
  final int hue;

  static const all = <AgentKind>[
    AgentKind('claude-code', 'Claude Code', 'CC', 0xFFD97757),
    AgentKind('codex', 'Codex', 'CX', 0xFF10A37F),
    AgentKind('cursor', 'Cursor', 'CU', 0xFF6B8CFF),
    AgentKind('gemini', 'Gemini', 'GE', 0xFF4C8DF6),
    AgentKind('perplexity', 'Perplexity', 'PX', 0xFF20B8CD),
    AgentKind('grok', 'Grok', 'GK', 0xFF8C8F99),
    AgentKind('antigravity', 'Antigravity', 'AG', 0xFFF2A93B),
    AgentKind('hermes', 'Hermes', 'HE', 0xFFB07CFF),
    AgentKind('openclaw', 'OpenClaw', 'OC', 0xFFE5484D),
    AgentKind('grok-bot', 'Grok Bot', 'GB', 0xFF5A5E68),
    AgentKind('muse', 'Muse', 'MU', 0xFF0866FF),
  ];

  static AgentKind byId(String id) => all.firstWhere(
    (k) => k.id == id,
    orElse: () => AgentKind(id, id, id.substring(0, id.length < 2 ? id.length : 2).toUpperCase(), 0xFF7D879C),
  );
}

class AgentSession {
  AgentSession({
    required this.id,
    required this.agent,
    required this.status,
    this.host = '',
    this.project = '',
    this.task = '',
    this.progress,
    this.tokens = 0,
    this.costUsd,
    DateTime? startedAt,
    DateTime? updatedAt,
    List<String>? steps,
    List<String>? lines,
    List<double>? tokenRate,
  }) : startedAt = startedAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now(),
       steps = steps ?? [],
       lines = lines ?? [],
       tokenRate = tokenRate ?? List.filled(28, 0);

  final String id;
  final AgentKind agent;
  AgentStatus status;
  String host;
  String project;
  String task;

  /// 0..100, or null when the agent doesn't report progress.
  int? progress;
  int tokens;

  /// Null means "this agent does not report cost", which the UI says plainly
  /// instead of showing $0.
  double? costUsd;
  DateTime startedAt;
  DateTime updatedAt;
  List<String> steps;

  /// Recent activity lines, newest first.
  List<String> lines;

  /// Tokens per minute for the last 28 minutes, oldest first.
  List<double> tokenRate;

  String get lastLine => lines.isEmpty ? '' : lines.first;

  Duration get elapsed => DateTime.now().difference(startedAt);

  factory AgentSession.fromRow(Map<String, dynamic> r) => AgentSession(
    id: r['id'] as String,
    agent: AgentKind.byId(r['agent'] as String),
    status: AgentStatusX.parse(r['status'] as String?),
    host: (r['host'] ?? '') as String,
    project: (r['project'] ?? '') as String,
    task: (r['task'] ?? '') as String,
    progress: (r['progress'] as num?)?.toInt(),
    tokens: ((r['tokens'] ?? 0) as num).toInt(),
    costUsd: (r['cost_usd'] as num?)?.toDouble(),
    startedAt: DateTime.tryParse('${r['started_at']}'),
    updatedAt: DateTime.tryParse('${r['updated_at']}'),
    steps: ((r['steps'] ?? const []) as List).map((e) => '$e').toList(),
    lines: ((r['recent_lines'] ?? const []) as List).map((e) => '$e').toList(),
    tokenRate: ((r['token_rate'] ?? const []) as List).map((e) => (e as num).toDouble()).toList(),
  );
}

enum AlertKind { approval, question, error, finished }

/// One question an agent is waiting on. Approvals are a question with two
/// options; open questions allow typed text; some agents ask several at once.
class AgentQuestion {
  const AgentQuestion({required this.prompt, this.options = const [], this.allowText = false, this.header});
  final String prompt;
  final List<String> options;
  final bool allowText;

  /// Short label shown above the question (for example the tool name).
  final String? header;

  factory AgentQuestion.fromJson(Map<String, dynamic> j) => AgentQuestion(
    prompt: '${j['prompt'] ?? ''}',
    options: ((j['options'] ?? const []) as List).map((e) => '$e').toList(),
    allowText: j['allow_text'] == true,
    header: j['header'] as String?,
  );
}

class AgentAlert {
  AgentAlert({
    required this.id,
    required this.sessionId,
    required this.kind,
    required this.text,
    List<AgentQuestion>? questions,
    this.canReply = true,
    DateTime? at,
  }) : questions =
           questions ??
           (kind == AlertKind.approval
               ? [
                   AgentQuestion(prompt: text, options: const ['Approve', 'Deny']),
                 ]
               : const []),
       at = at ?? DateTime.now();

  final String id;
  final String sessionId;
  final AlertKind kind;
  final String text;
  final List<AgentQuestion> questions;

  /// False when the agent's adapter cannot take an answer back yet; the app
  /// then shows the question and points you to the agent itself.
  final bool canReply;
  final DateTime at;

  bool get needsAnswer => kind == AlertKind.approval || kind == AlertKind.question;

  factory AgentAlert.fromRow(Map<String, dynamic> r) {
    final kind = switch (r['kind']) {
      'error' => AlertKind.error,
      'finished' => AlertKind.finished,
      'question' => AlertKind.question,
      _ => AlertKind.approval,
    };
    final qs = ((r['questions'] ?? const []) as List)
        .map((e) => AgentQuestion.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    return AgentAlert(
      id: '${r['id']}',
      sessionId: r['session_id'] as String,
      kind: kind,
      text: (r['text'] ?? '') as String,
      questions: qs.isEmpty ? null : qs,
      canReply: r['can_reply'] != false,
      at: DateTime.tryParse('${r['created_at']}'),
    );
  }
}

class FeedItem {
  FeedItem({required this.sessionId, required this.text, DateTime? at, this.isNew = false}) : at = at ?? DateTime.now();
  final String sessionId;
  final String text;
  final DateTime at;
  bool isNew;

  factory FeedItem.fromRow(Map<String, dynamic> r) => FeedItem(
    sessionId: r['session_id'] as String,
    text: (r['summary'] ?? r['type'] ?? '') as String,
    at: DateTime.tryParse('${r['ts']}'),
  );
}

class FinishedItem {
  const FinishedItem(this.agentName, this.task, this.when);
  final String agentName;
  final String task;
  final String when;
}

class UpcomingRun {
  const UpcomingRun(this.agentName, this.task, this.when);
  final String agentName;
  final String task;
  final String when;
}
