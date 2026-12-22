import 'package:flutter/material.dart';

import 'core/st.dart';
import 'ui/home.dart';
import 'ui/kit.dart';

/// Uygulama genelinde tek durum nesnesi.
final st = St();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const App());
  st.init();
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: st.mode,
        builder: (_, m, __) => MaterialApp(
        title: 'ÇDTP Değerlendirici',
        debugShowCheckedModeBanner: false,
        theme: theme(Brightness.light),
        darkTheme: theme(Brightness.dark),
        themeMode: m,
        home: const Home(),
        ),
      );
}
