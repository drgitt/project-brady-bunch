import 'package:material_ui/material_ui.dart';

import '../data/mock_repository.dart';
import '../state/settings.dart';
import '../theme/looks.dart';
import '../widgets/components.dart';
import '../widgets/primitives.dart';

/// Settings: look picker, interruptions, PC list style.
/// Shown as a centred dialog on large screens and full screen on the phone.
/// The release number (build-N), set by the GitHub build.
const appBuild = String.fromEnvironment('APP_BUILD');

class SettingsPanel extends StatelessWidget {
  const SettingsPanel({super.key, required this.onClose, this.fullScreen = false});
  final VoidCallback onClose;
  final bool fullScreen;

  @override
  Widget build(BuildContext context) {
    final s = context.settings;
    final repo = context.repo;
    final p = context.pal;

    Widget sw(String title, String sub, bool value, ValueChanged<bool> on) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Panel(
        kind: PanelKind.stat,
        onTap: () => on(!value),
        semanticLabel: title,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: context.body(size: 14, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub, style: context.body(size: 12, c: p.ink3)),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: on,
              activeThumbColor: Colors.white,
              activeTrackColor: p.accent,
              inactiveTrackColor: p.line2,
              inactiveThumbColor: Colors.white,
              trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
            ),
          ],
        ),
      ),
    );

    Widget seg(PcView v, String title, String sub) {
      final on = s.pcView == v;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          child: GestureDetector(
            onTap: () => s.pcView = v,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
              decoration: BoxDecoration(
                color: on ? p.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(context.lk.look.radius == 0 ? 0 : 6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.body(size: 14, w: FontWeight.w700, c: on ? p.accentInk : p.ink2),
                  ),
                  Text(sub, style: context.body(size: 11, c: on ? p.accentInk : p.ink3)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final current = Look.byId(s.look);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Text('Settings', style: context.display(size: 20))),
            Semantics(
              button: true,
              label: 'Close settings',
              child: IconButton(
                onPressed: onClose,
                icon: Icon(Icons.close, color: p.ink2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const SectionHead('Look'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final l in Look.all) _LookChip(look: l, selected: l.id == s.look, onTap: () => s.look = l.id),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${current.name} · ${current.id == LookId.base ? 'baseline' : 'look ${current.number}'}${current.id == LookId.calm ? ' · default' : ''}',
          style: context.body(size: 13, w: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(current.description, style: context.body(size: 12, c: p.ink3)),
        const SizedBox(height: 16),
        const SectionHead('Interrupt me when'),
        const SizedBox(height: 8),
        sw(
          'An agent needs approval',
          'Goes to the top of Needs you',
          s.interruptApprovals,
          (v) => s.interruptApprovals = v,
        ),
        sw('An agent hits an error', 'Goes to the top of Needs you', s.interruptErrors, (v) => s.interruptErrors = v),
        sw(
          'An agent finishes its work',
          s.interruptFinished
              ? 'Shows in Needs you until you dismiss it'
              : 'Only logged in the feed and Finished today',
          s.interruptFinished,
          (v) => s.interruptFinished = v,
        ),
        const SizedBox(height: 10),
        const SectionHead('Agent list on PC'),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: p.panel,
            border: Border.all(color: p.line),
            borderRadius: BorderRadius.circular(context.lk.look.radius == 0 ? 0 : 9),
          ),
          child: Row(
            children: [
              seg(PcView.cards, 'Cards', 'More detail per agent, about 9 on screen'),
              const SizedBox(width: 4),
              seg(PcView.table, 'Table', 'One line per agent, 20+ on screen'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const SectionHead('Other'),
        const SizedBox(height: 8),
        sw('Play a sound with interruptions', 'Uses the system notification sound', s.sound, (v) => s.sound = v),
        const SizedBox(height: 6),
        Row(
          children: [
            LiveDot(
              label: repo.isLive ? 'Connected to your agents' : 'Demo data: no backend configured',
              live: repo.isLive,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          appBuild.isEmpty ? 'Local build' : 'App build $appBuild',
          style: context.mono(size: 12, c: p.ink3),
        ),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: ConfirmButton(
            'Clear all agent cards',
            confirmLabel: 'Tap again to clear ${repo.sessions.length} cards',
            onConfirmed: repo.clearBoard,
          ),
        ),
        if (repo is MockRepository && repo.sessions.isNotEmpty) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: LookButton(
              'Try it: finish the closest agent now',
              onPressed: () {
                repo.finishClosest();
                onClose();
              },
            ),
          ),
        ],
      ],
    );

    if (fullScreen) {
      return LookBackground(
        child: SafeArea(
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 12, 18, 24), child: body),
        ),
      );
    }
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onClose,
            child: Container(color: const Color(0x73050810)),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Container(
              margin: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Color.alphaBlend(p.panel2, p.ground),
                border: Border.all(color: p.line2),
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(color: Color(0x80000000), blurRadius: 60, offset: Offset(0, 30), spreadRadius: -20),
                ],
              ),
              child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: body),
            ),
          ),
        ),
      ],
    );
  }
}

class _LookChip extends StatelessWidget {
  const _LookChip({required this.look, required this.selected, required this.onTap});
  final Look look;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Look ${look.numberLabel}: ${look.name}',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(7, 6, 11, 6),
          decoration: BoxDecoration(
            color: p.panel,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? p.accent : p.line, width: selected ? 2 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: Row(children: [for (final c in look.swatches) Container(width: 9, height: 16, color: c)]),
              ),
              const SizedBox(width: 7),
              Text(look.name, style: context.body(size: 12, w: FontWeight.w600)),
              const SizedBox(width: 5),
              Text(look.numberLabel, style: context.mono(size: 10, c: p.ink3)),
            ],
          ),
        ),
      ),
    );
  }
}
