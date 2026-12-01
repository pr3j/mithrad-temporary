import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mithrad/main.dart';
import 'package:mithrad/panic/panic_controller.dart';
import 'package:mithrad/providers/auth/auth_provider.dart';
import 'package:mithrad/providers/config_provider.dart';
import 'package:mithrad/providers/security_provider.dart';
import 'package:mithrad/providers/theme_provider.dart';
import 'package:mithrad/vault/providers/vault_provider.dart';

void main() {
  testWidgets('App renders splash screen', (WidgetTester tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ThemeProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => VaultProvider()),
          ChangeNotifierProvider(create: (_) => PanicHideController()),
          ChangeNotifierProvider(create: (_) => SecurityProvider()),
          ChangeNotifierProvider(create: (_) => AppConfig()),
        ],
        child: const MithradApp(),
      ),
    );
    expect(find.text('Mithrad'), findsOneWidget);
  });
}
