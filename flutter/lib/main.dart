import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/routing/app_router.dart';
import 'panic/panic_controller.dart';
import 'panic/panic_overlay.dart';
import 'providers/auth/auth_provider.dart';
import 'providers/config_provider.dart';
import 'providers/security_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/analytics/analytics_screen.dart';
import 'screens/breach_check/breach_check_screen.dart';
import 'screens/emergency/emergency_access_screen.dart';
import 'screens/entry_type_picker/entry_type_picker_screen.dart';
import 'screens/family_vaults/family_vaults_screen.dart';
import 'screens/forgot_password/forgot_password_screen.dart';
import 'screens/generator/generator_screen.dart';
import 'screens/import_export/import_export_screen.dart';
import 'screens/panic/panic_screen.dart';
import 'screens/recovery/recovery_screen.dart';
import 'screens/search/search_screen.dart';
import 'screens/security/security_screen.dart';
import 'screens/security_chain/security_chain_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/setup/setup_screen.dart';
import 'screens/setup/splash_screen.dart';
import 'screens/shell/app_shell.dart';
import 'screens/theme_editor/theme_editor_screen.dart';
import 'screens/tier_access/tier_access_screen.dart';
import 'screens/trash/trash_screen.dart';
import 'screens/unlock/auth_chain_screen.dart';
import 'screens/unlock/unlock_screen.dart';
import 'screens/vault/entry_detail_screen.dart';
import 'screens/vault/entry_form_screen.dart';
import 'screens/vault/vault_screen.dart';
import 'screens/entry_history/entry_history_screen.dart';
import 'services/backup_service.dart';
import 'vault/models/entry.dart';
import 'vault/providers/vault_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig();
  await config.load();
  await BackupService.instance.loadConfig();
  final auth = AuthProvider();
  final vault = VaultProvider();
  final vaultLoaded = await vault.vaultFileExists();
  await auth.initialize(
    authChain: config.authChain,
    hasVault: vaultLoaded,
  );
  final theme = ThemeProvider();
  theme.bindConfig(config);
  await theme.loadPersistedTheme();
  final panicHide = PanicHideController();
  await panicHide.loadConfig();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: theme),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: vault),
        ChangeNotifierProvider.value(value: panicHide),
        ChangeNotifierProvider(create: (_) => SecurityProvider()),
        ChangeNotifierProvider.value(value: config),
      ],
      child: const MithradApp(),
    ),
  );
}

class MithradApp extends StatefulWidget {
  const MithradApp({super.key});

  @override
  State<MithradApp> createState() => _MithradAppState();
}

class _MithradAppState extends State<MithradApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final auth = context.read<AuthProvider>();
    if (state == AppLifecycleState.paused) {
      final config = context.read<AppConfig>();
      if (auth.isUnlocked && config.lockOnHide) {
        if (auth.ignoreNextPause) {
          auth.setIgnoreNextPause(false);
          return;
        }
        auth.lock();
        // Also clear VaultProvider's own state -- auth.lock() only flips
        // AuthStatus. Without this, the derived master key (and, if a
        // decoy is showing, that state too) stays resident in memory for
        // as long as the OS keeps this backgrounded process alive, even
        // though the UI and AuthProvider both report "locked". Found
        // while wiring Travel Mode's exit path, which needed the exact
        // same real lock+navigate combo.
        context.read<VaultProvider>().lock();
        _navigatorKey.currentState?.pushNamedAndRemoveUntil(
          AppRoute.unlock.path,
          (route) => false,
        );
      }
    } else if (state == AppLifecycleState.resumed) {
      // Ensure the flag is cleared when we return
      auth.setIgnoreNextPause(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>();

    final vault = context.read<VaultProvider>();
    BackupService.instance.setVaultSnapshotProvider(() {
      if (!vault.hasRealVault) return null;
      return (json: vault.vault!.toJsonString(), seedB: vault.vault!.seedB);
    });

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Mithrad',
      debugShowCheckedModeBanner: false,
      theme: theme.buildTheme(false),
      darkTheme: theme.buildTheme(true),
      themeMode: theme.mode,
      initialRoute: AppRoute.splash.path,
      builder: (context, child) => PanicHideOverlay(child: child ?? const SizedBox()),
      onGenerateRoute: (settings) {
        final route = settings.name ?? AppRoute.splash.path;
        final screen = _screenForNamedRoute(route, settings.arguments);

        return MaterialPageRoute(
          builder: (_) => _needsShell(route) ? AppShell(child: screen) : screen,
          settings: settings,
        );
      },
    );
  }

  bool _needsShell(String route) {
    return ![
      AppRoute.splash.path,
      AppRoute.setup.path,
      AppRoute.unlock.path,
      AppRoute.authChain.path,
      AppRoute.recovery.path,
      '/vault/detail',
      '/vault/add',
      '/vault/edit',
    ].contains(route);
  }

  Widget _screenForRoute(String route) {
    switch (route) {
      case '/':
        return const SplashScreen();
      case '/setup':
        return const SetupScreen();
      case '/unlock':
        return const UnlockScreen();
      case '/auth-chain':
        return const AuthChainScreen();
      case '/recovery':
        return const RecoveryScreen();
      case '/vault':
        return const VaultScreen();
      case '/search':
        return const SearchScreen();
      case '/generator':
        return const GeneratorScreen();
      case '/security':
        return const SecurityScreen();
      case '/settings':
        return const SettingsScreen();
      case '/trash':
        return const TrashScreen();
      case '/import-export':
        return const ImportExportScreen();
      case '/panic':
        return const PanicScreen();
      case '/emergency':
        return const EmergencyAccessScreen();
      case '/tier-access':
        return const TierAccessScreen();
      case '/security-chain':
        return const SecurityChainScreen();
      case '/theme-editor':
        return ThemeEditorScreen();
      case '/entry-type-picker':
        return const EntryTypePickerScreen();
      case '/breach-check':
        return const BreachCheckScreen();
      case '/analytics':
        return const AnalyticsScreen();
      case '/family-vaults':
        return const FamilyVaultsScreen();
      case '/forgot-password':
        return const ForgotPasswordScreen();
      // NOTE: '/pattern-input', '/attachments', '/pin-gate', '/totp-live',
      // and '/markdown-notes' are deliberately NOT here — those five all
      // need specific data (an entry id, a TOTP config, notes content, a
      // completion callback) that a bare route name can't carry. Found
      // during item #4 (TODO.md) that four of them had ZERO call sites
      // anywhere in the app — fully built, fully unreachable. That's
      // separate integration work, flagged there rather than guessed at
      // here with a fake/empty argument.
      default:
        return const SplashScreen();
    }
  }

  Widget _screenForNamedRoute(String route, Object? args) {
    if (route == '/vault/detail' && args is String) {
      return EntryDetailScreen(entryId: args);
    }
    if (route == '/vault/add') {
      return EntryFormScreen(initialKind: args is EntryKind ? args : null);
    }
    if (route == '/vault/edit' && args is String) {
      return EntryFormScreen(editId: args);
    }
    if (route == '/entry-history' && args is String) {
      return EntryHistoryScreen(entryId: args);
    }
    return _screenForRoute(route);
  }
}
