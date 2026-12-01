import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'db.dart';
import 'ui/home.dart';

const appTitle = 'HomeInventory';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Store? store;
  Object? error;
  try {
    store = await Store.open();
  } catch (e) {
    error = e;
  }
  runApp(App(store: store, error: error));
}

class App extends StatelessWidget {
  const App({super.key, this.store, this.error});
  final Store? store;
  final Object? error;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: appTitle,
      debugShowCheckedModeBanner: false,
      locale: const Locale('uk'),
      supportedLocales: const [Locale('uk'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(colorSchemeSeed: const Color(0xFF2B5D8A), useMaterial3: true),
      darkTheme: ThemeData(
          colorSchemeSeed: const Color(0xFF2B5D8A), brightness: Brightness.dark, useMaterial3: true),
      home: store != null
          ? Home(store: store!)
          : Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Не вдалося відкрити базу:\n$error', textAlign: TextAlign.center),
                ),
              ),
            ),
    );
  }
}
