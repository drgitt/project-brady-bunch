import 'package:material_ui/material_ui.dart';

import '../models/agent.dart';

/// Source of live agent state. The UI only talks to this interface, so the
/// same screens run against the in-app simulation (no backend configured)
/// or against Supabase Realtime.
abstract class AgentRepository extends ChangeNotifier {
  List<AgentSession> get sessions;
  List<AgentAlert> get alerts;
  List<FeedItem> get feed;
  List<FinishedItem> get finishedToday;
  List<UpcomingRun> get upcomingRuns;

  /// True when connected to the live backend, false for the simulation.
  bool get isLive;

  /// Whether finished work should create a "Needs you" alert.
  bool interruptOnFinished = false;

  Future<void> start();

  /// Resolves an alert. In live mode this records the answer on the backend;
  /// the agent itself is only told once its adapter supports replies.
  Future<void> resolveAlert(String alertId, String resolution);

  /// Sends answers to an agent's questions (one per question, in order)
  /// and closes the alert.
  Future<void> answer(String alertId, List<String> answers);

  Future<void> setPaused(String sessionId, bool paused);

  /// Removes one agent's card, with its alerts and feed lines.
  Future<void> removeSession(String sessionId);

  /// Removes every card. An agent that reports again gets a new card.
  Future<void> clearBoard();

  AgentSession? session(String id) {
    for (final s in sessions) {
      if (s.id == id) return s;
    }
    return null;
  }

  List<AgentSession> get sorted => sessions.toList()..sort((a, b) => a.status.rank.compareTo(b.status.rank));

  int get runningCount => sessions.where((s) => s.status == AgentStatus.running).length;
  int get errorCount => sessions.where((s) => s.status == AgentStatus.error).length;
  int get doneCount => finishedToday.length;
  double get spendToday => sessions.fold(0, (t, s) => t + (s.costUsd ?? 0));
  int get tokensToday => sessions.fold(0, (t, s) => t + s.tokens);
}
