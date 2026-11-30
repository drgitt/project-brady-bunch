import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/mock_repository.dart';
import 'data/repository.dart';
import 'data/supabase_repository.dart';
import 'screens/layouts.dart';
import 'screens/settings_sheet.dart';
import 'screens/sign_in.dart';
import 'state/settings.dart';
import 'theme/looks.dart';
import 'widgets/components.dart';

/// Backend settings come from build flags:
///   flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// Without them the app runs on simulated data.
const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load();
  // Web/demo overrides: ?look=neon&layout=foldOpen
  final q = Uri.base.queryParameters;
  final lookParam = LookId.values.asNameMap()[q['look']];
  if (lookParam != null) settings.look = lookParam;
  final layoutParam = LayoutKind.values.asNameMap()[q['layout']];
  if (supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseAnonKey);
  }
  runApp(AgentOsApp(settings: settings, forceLayout: layoutParam, openSettings: q['settings'] == '1'));
}

class AgentOsApp extends StatefulWidget {
  const AgentOsApp({super.key, required this.settings, this.repo, this.forceLayout, this.openSettings = false});
  final bool openSettings;
  final AppSettings settings;

  /// Injected in tests; otherwise chosen from the build flags.
  final AgentRepository? repo;
  final LayoutKind? forceLayout;

  @override
  State<AgentOsApp> createState() => _AgentOsAppState();
}

class _AgentOsAppState extends State<AgentOsApp> {
  AgentRepository? _repo;
  late bool _settingsOpen = widget.openSettings;

  bool get _needsSignIn =>
      widget.repo == null && supabaseUrl.isNotEmpty && Supabase.instance.client.auth.currentSession == null;

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_syncPrefs);
    if (widget.repo != null) {
      _repo = widget.repo;
      _repo!.start();
    } else if (supabaseUrl.isEmpty) {
      _repo = MockRepository()..start();
    } else if (!_needsSignIn) {
      _startLive();
    }
    _syncPrefs();
  }

  void _startLive() {
    _repo = SupabaseRepository(Supabase.instance.client)..start();
    _syncPrefs();
  }

  void _syncPrefs() {
    _repo?.interruptOnFinished = widget.settings.interruptFinished;
  }

  @override
  void dispose() {
    widget.settings.removeListener(_syncPrefs);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.settings, ?_repo]),
      builder: (context, _) {
        final look = Look.byId(widget.settings.look);
        return MaterialApp(
          title: 'Agent OS',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
          darkTheme: ThemeData(useMaterial3: true, brightness: Brightness.dark),
          builder: (context, child) {
            final pal = look.paletteFor(MediaQuery.platformBrightnessOf(context));
            return LookScope(
              look: look,
              palette: pal,
              child: Theme(
                data: ThemeData(
                  useMaterial3: true,
                  brightness: pal.brightness,
                  colorScheme: ColorScheme.fromSeed(seedColor: pal.accent, brightness: pal.brightness),
                  scaffoldBackgroundColor: pal.ground,
                ),
                child: child!,
              ),
            );
          },
          home: Builder(
            builder: (context) {
              if (_repo == null) {
                return SignInScreen(onSignedIn: () => setState(_startLive));
              }
              final phone = MediaQuery.sizeOf(context).width < 600;
              return AppScope(
                repo: _repo!,
                settings: widget.settings,
                onOpenSettings: () => setState(() => _settingsOpen = true),
                child: Scaffold(
                  body: Stack(
                    children: [
                      Positioned.fill(
                        child: Dashboard(forceLayout: widget.forceLayout, clock: widget.repo == null),
                      ),
                      if (_settingsOpen)
                        Positioned.fill(
                          child: SettingsPanel(fullScreen: phone, onClose: () => setState(() => _settingsOpen = false)),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
