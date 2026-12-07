import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/agent.dart';
import 'repository.dart';

/// Live data from Supabase. Tables and policies are in
/// `supabase/migrations`. Each table is followed with a Realtime stream, so
/// any row the ingest function writes reaches every open client within a
/// second.
class SupabaseRepository extends AgentRepository {
  SupabaseRepository(this.client);

  final SupabaseClient client;
  final List<StreamSubscription> _subs = [];

  List<AgentSession> _sessions = [];
  List<AgentAlert> _alerts = [];
  List<FeedItem> _feed = [];
  List<FinishedItem> _finished = [];
  List<UpcomingRun> _runs = [];

  @override
  List<AgentSession> get sessions => _sessions;
  @override
  List<AgentAlert> get alerts =>
      interruptOnFinished ? _alerts : _alerts.where((a) => a.kind != AlertKind.finished).toList();
  @override
  List<FeedItem> get feed => _feed;
  @override
  List<FinishedItem> get finishedToday => _finished;
  @override
  List<UpcomingRun> get upcomingRuns => _runs;
  @override
  bool get isLive => true;

  String _hhmm(DateTime t) {
    final l = t.toLocal();
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  }

  @override
  Future<void> start() async {
    final dayStart = DateTime.now().copyWith(hour: 0, minute: 0, second: 0).toUtc();

    _subs.add(
      client.from('sessions').stream(primaryKey: ['id']).order('updated_at').listen((rows) {
        final all = rows.map(AgentSession.fromRow).toList();
        // Hide sessions that ended before today so the board stays current.
        _sessions = all.where((s) => s.status != AgentStatus.ended || s.updatedAt.toUtc().isAfter(dayStart)).toList();
        _finished = all
            .where((s) => s.status == AgentStatus.done && s.updatedAt.toUtc().isAfter(dayStart))
            .map((s) => FinishedItem(s.agent.name, s.task, _hhmm(s.updatedAt)))
            .toList();
        notifyListeners();
      }),
    );

    _subs.add(
      client.from('alerts').stream(primaryKey: ['id']).order('created_at', ascending: false).listen((rows) {
        _alerts = rows.where((r) => r['resolved_at'] == null).map(AgentAlert.fromRow).toList();
        notifyListeners();
      }),
    );

    _subs.add(
      client.from('events').stream(primaryKey: ['id']).order('ts', ascending: false).limit(120).listen((rows) {
        final seen = _feed.isEmpty ? null : _feed.first.at;
        _feed = rows.where((r) => r['summary'] != null).map((r) {
          final f = FeedItem.fromRow(r);
          f.isNew = seen != null && f.at.isAfter(seen);
          return f;
        }).toList();
        notifyListeners();
      }),
    );

    _subs.add(
      client.from('scheduled_runs').stream(primaryKey: ['id']).order('next_run_at').listen((rows) {
        _runs = rows
            .map(
              (r) => UpcomingRun(
                AgentKind.byId('${r['agent']}').name,
                '${r['task']}',
                _hhmm(DateTime.parse('${r['next_run_at']}')),
              ),
            )
            .toList();
        notifyListeners();
      }),
    );
  }

  @override
  Future<void> resolveAlert(String alertId, String resolution) async {
    await client
        .from('alerts')
        .update({'resolved_at': DateTime.now().toUtc().toIso8601String(), 'resolution': resolution})
        .eq('id', alertId);
  }

  @override
  Future<void> answer(String alertId, List<String> answers) async {
    final alert = _alerts.where((a) => a.id == alertId).firstOrNull;
    // The relay waiting on this alert picks the command up and replies to
    // the agent; the alert closes once the answer is recorded.
    await client.from('commands').insert({
      'session_id': alert?.sessionId,
      'alert_id': int.tryParse(alertId),
      'command': 'answer',
      'payload': {'answers': answers},
    });
    await client
        .from('alerts')
        .update({'resolved_at': DateTime.now().toUtc().toIso8601String(), 'resolution': answers.join(' · ')})
        .eq('id', alertId);
  }

  @override
  Future<void> setPaused(String sessionId, bool paused) async {
    // Recorded as a command; adapters that can act on it pick it up.
    await client.from('commands').insert({'session_id': sessionId, 'command': paused ? 'pause' : 'resume'});
  }

  void _dropLocal(bool Function(String sessionId) gone) {
    _sessions = _sessions.where((s) => !gone(s.id)).toList();
    _alerts = _alerts.where((a) => !gone(a.sessionId)).toList();
    _feed = _feed.where((f) => !gone(f.sessionId)).toList();
    notifyListeners();
  }

  @override
  Future<void> removeSession(String sessionId) async {
    await client.from('sessions').delete().eq('id', sessionId);
    _dropLocal((id) => id == sessionId);
  }

  @override
  Future<void> clearBoard() async {
    await client.from('sessions').delete().neq('id', '');
    _finished = [];
    _dropLocal((_) => true);
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
