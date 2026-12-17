import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:agent_os/data/mock_repository.dart';
import 'package:agent_os/main.dart';
import 'package:agent_os/models/agent.dart';
import 'package:agent_os/screens/layouts.dart';
import 'package:agent_os/state/settings.dart';
import 'package:agent_os/theme/looks.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUpAll(() => Look.useGoogleFonts = false);

  group('settings defaults', () {
    test('Calm look, finished-work interruptions off, cards on PC', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await AppSettings.load();
      expect(s.look, LookId.calm);
      expect(Look.byId(s.look).number, 6);
      expect(s.interruptFinished, isFalse);
      expect(s.interruptApprovals, isTrue);
      expect(s.pcView, PcView.cards);
    });

    test('choices are saved', () async {
      SharedPreferences.setMockInitialValues({});
      final s = await AppSettings.load();
      s.look = LookId.neon;
      s.pcView = PcView.table;
      s.interruptFinished = true;
      final again = await AppSettings.load();
      expect(again.look, LookId.neon);
      expect(again.pcView, PcView.table);
      expect(again.interruptFinished, isTrue);
    });

    test('there are ten looks', () {
      expect(Look.all, hasLength(10));
      for (var i = 0; i < Look.all.length; i++) {
        expect(Look.all[i].id.index, i);
      }
    });
  });

  group('layout picking', () {
    test('folded phone, unfolded phone, iPad, PC', () {
      expect(pickLayout(const Size(412, 900), const []), LayoutKind.foldClosed);
      expect(pickLayout(const Size(884, 916), const []), LayoutKind.foldOpen);
      expect(pickLayout(const Size(1366, 1024), const []), LayoutKind.ipadLandscape);
      expect(pickLayout(const Size(1024, 1366), const []), LayoutKind.ipadPortrait);
      expect(pickLayout(const Size(1440, 900), const [], desktop: true), LayoutKind.pc);
    });

    test('a reported vertical fold always gives the split layout', () {
      const fold = DisplayFeature(
        bounds: Rect.fromLTWH(440, 0, 4, 916),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureFlat,
      );
      expect(pickLayout(const Size(1100, 916), const [fold]), LayoutKind.foldOpen);
      expect(verticalFold(const [fold], const Size(1100, 916))!.left, 440);
    });
  });

  group('simulation', () {
    test('finished work only interrupts when the setting is on', () async {
      final repo = MockRepository(tick: Duration.zero, seed: 1);
      await repo.start();
      final before = repo.alerts.length;
      repo.finishClosest();
      expect(repo.alerts.length, before);
      repo.interruptOnFinished = true;
      repo.finishClosest();
      expect(repo.alerts.where((a) => a.kind == AlertKind.finished), hasLength(1));
      repo.dispose();
    });

    test('agents without cost report null, not zero', () async {
      final repo = MockRepository(tick: Duration.zero, seed: 1);
      await repo.start();
      expect(repo.session('hermes')!.costUsd, isNull);
      expect(repo.session('claude-code')!.costUsd, greaterThan(0));
      repo.dispose();
    });

    test('approving resolves the alert and resumes the agent', () async {
      final repo = MockRepository(tick: Duration.zero, seed: 1);
      await repo.start();
      final al = repo.alerts.firstWhere((a) => a.kind == AlertKind.approval);
      await repo.resolveAlert(al.id, 'approve');
      expect(repo.alerts.any((a) => a.id == al.id), isFalse);
      expect(repo.session(al.sessionId)!.status, AgentStatus.running);
      repo.dispose();
    });
  });

  group('every look renders every layout', () {
    const sizes = {
      LayoutKind.pc: Size(1440, 900),
      LayoutKind.ipadLandscape: Size(1366, 1024),
      LayoutKind.ipadPortrait: Size(1024, 1366),
      LayoutKind.foldClosed: Size(412, 900),
      LayoutKind.foldOpen: Size(884, 916),
    };
    for (final look in LookId.values) {
      for (final e in sizes.entries) {
        testWidgets('${look.name} · ${e.key.name}', (tester) async {
          tester.view.physicalSize = e.value;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final repo = MockRepository(tick: Duration.zero, seed: 2);
          await tester.pumpWidget(
            AgentOsApp(
              settings: AppSettings.memory(look: look),
              repo: repo,
              forceLayout: e.key,
            ),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(
            find.byWidgetPredicate((w) => w is Text && (w.data ?? '').toLowerCase().contains('needs you')),
            findsWidgets,
          );
          repo.dispose();
        });
      }
    }
  });

  testWidgets('settings opens and switches the look', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final settings = AppSettings.memory();
    final repo = MockRepository(tick: Duration.zero, seed: 3);
    await tester.pumpWidget(AgentOsApp(settings: settings, repo: repo, forceLayout: LayoutKind.pc));
    await tester.pump();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Interrupt me when'.toUpperCase()), findsNothing); // Calm uses sentence case
    expect(find.text('Interrupt me when'), findsOneWidget);
    await tester.tap(find.text('Terminal'));
    await tester.pump();
    expect(settings.look, LookId.terminal);
    await tester.tap(find.text('Table'));
    await tester.pump();
    expect(settings.pcView, PcView.table);
    repo.dispose();
  });

  testWidgets('settings clears every card after a second tap', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockRepository(tick: Duration.zero, seed: 3);
    await tester.pumpWidget(AgentOsApp(settings: AppSettings.memory(), repo: repo, forceLayout: LayoutKind.pc));
    await tester.pump();
    expect(repo.sessions, isNotEmpty);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump(const Duration(milliseconds: 300));
    final clear = find.text('Clear all agent cards');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pump();
    expect(repo.sessions, isNotEmpty);
    await tester.tap(find.textContaining('Tap again to clear'));
    await tester.pump();
    expect(repo.sessions, isEmpty);
    expect(repo.alerts, isEmpty);
    expect(repo.feed, isEmpty);
    repo.dispose();
  });

  testWidgets('an agent\'s card can be removed from its detail', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockRepository(tick: Duration.zero, seed: 4);
    await tester.pumpWidget(AgentOsApp(settings: AppSettings.memory(), repo: repo, forceLayout: LayoutKind.foldClosed));
    await tester.pump();
    final before = repo.sessions.length;
    await tester.ensureVisible(find.text('Claude Code').first);
    await tester.tap(find.text('Claude Code').first);
    await tester.pump();
    final remove = find.text('Remove card');
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pump();
    await tester.tap(find.text('Tap again to remove'));
    await tester.pump();
    expect(repo.sessions.length, before - 1);
    expect(find.text('‹ Back'), findsNothing);
    repo.dispose();
  });

  testWidgets('cards show each agent\'s last action, and the feed filters by project', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockRepository(tick: Duration.zero, seed: 7);
    await tester.pumpWidget(AgentOsApp(settings: AppSettings.memory(), repo: repo, forceLayout: LayoutKind.pc));
    await tester.pump();
    final s = repo.sorted.first;
    expect(find.textContaining(s.lastLine, findRichText: true), findsWidgets);
    final projects = {for (final x in repo.sessions) x.project}..remove('');
    expect(projects.length, greaterThan(1));
    final pick = projects.first;
    final chip = find.text(pick);
    await tester.ensureVisible(chip.first);
    await tester.tap(chip.first);
    await tester.pump();
    final other = repo.sessions.firstWhere((x) => x.project != pick && x.lines.isNotEmpty);
    // Lines from other projects leave the feed; cards still show them.
    expect(find.text('All projects'), findsOneWidget);
    expect(repo.feed.any((f) => f.sessionId == other.id), isTrue);
    repo.dispose();
  });

  testWidgets('tapping an agent on the folded phone opens its detail', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockRepository(tick: Duration.zero, seed: 4);
    await tester.pumpWidget(AgentOsApp(settings: AppSettings.memory(), repo: repo, forceLayout: LayoutKind.foldClosed));
    await tester.pump();
    await tester.ensureVisible(find.text('Claude Code').first);
    await tester.tap(find.text('Claude Code').first);
    await tester.pump();
    expect(find.text('‹ Back'), findsOneWidget);
    expect(find.text('CURRENT TASK'), findsOneWidget);
    repo.dispose();
  });

  testWidgets('tapping a waiting card opens its questions and sends the answers', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = MockRepository(tick: Duration.zero, seed: 5);
    await tester.pumpWidget(AgentOsApp(settings: AppSettings.memory(), repo: repo, forceLayout: LayoutKind.pc));
    await tester.pump();
    await tester.tap(find.text('Antigravity').first);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Which plans should the pricing page show?'), findsOneWidget);
    await tester.tap(find.text('Free, Pro, Team, Enterprise'));
    await tester.enterText(find.byType(TextField), 'Agents that ship');
    await tester.pump();
    await tester.tap(find.text('Send answers'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.alerts.any((a) => a.sessionId == 'antigravity'), isFalse);
    expect(repo.session('antigravity')!.status, AgentStatus.running);
    expect(repo.session('antigravity')!.lastLine, contains('Agents that ship'));
    repo.dispose();
  });

  group('Answer all', () {
    Future<MockRepository> open(WidgetTester tester, Size size, LayoutKind kind) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repo = MockRepository(tick: Duration.zero, seed: 6);
      await tester.pumpWidget(AgentOsApp(settings: AppSettings.memory(), repo: repo, forceLayout: kind));
      await tester.pump();
      return repo;
    }

    testWidgets('steps through every question, with skip and go back to skipped', (tester) async {
      final repo = await open(tester, const Size(1440, 900), LayoutKind.pc);
      await tester.tap(find.text('Answer all · 2'));
      await tester.pump(const Duration(milliseconds: 400));
      // Oldest first: the Codex approval, answered from the keyboard.
      expect(find.text('Question 1 of 2'), findsOneWidget);
      expect(find.textContaining('Run migration 0042'), findsWidgets);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(const Duration(milliseconds: 400));
      expect(repo.alerts.any((a) => a.id == '1'), isFalse);
      expect(repo.session('codex')!.status, AgentStatus.running);

      expect(find.text('Question 2 of 2'), findsOneWidget);
      expect(find.text('Which plans should the pricing page show?'), findsOneWidget);
      await tester.tap(find.text('Skip'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('End of the queue'), findsOneWidget);
      expect(find.text('1 answered · 1 skipped'), findsOneWidget);

      await tester.tap(find.text('Go back to skipped'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Free, Pro, Team'));
      await tester.tap(find.text('Ship agents, not tickets'));
      await tester.pump();
      await tester.tap(find.text('Send answers'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('All caught up'), findsOneWidget);
      expect(repo.alerts.where((a) => a.needsAnswer), isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('All caught up'), findsNothing);
      repo.dispose();
    });

    testWidgets('arrow keys skip and go back', (tester) async {
      final repo = await open(tester, const Size(1440, 900), LayoutKind.pc);
      await tester.tap(find.text('Answer all · 2'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.text('Question 2 of 2'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(find.text('Question 1 of 2'), findsOneWidget);
      repo.dispose();
    });

    testWidgets('the Needs you tile opens it full screen on the folded phone', (tester) async {
      final repo = await open(tester, const Size(412, 900), LayoutKind.foldClosed);
      await tester.tap(find.textContaining(RegExp('needs you', caseSensitive: false)).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Question 1 of 2'), findsOneWidget);
      repo.dispose();
    });

    testWidgets('a question answered elsewhere drops out of the queue', (tester) async {
      final repo = await open(tester, const Size(1366, 1024), LayoutKind.ipadLandscape);
      await tester.tap(find.text('Answer all · 2'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Question 1 of 2'), findsOneWidget);
      await repo.answer('1', const ['Approve']);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Question 1 of 1'), findsOneWidget);
      repo.dispose();
    });
  });
}
