import 'package:material_ui/material_ui.dart';

import 'home_page.dart';
import 'login_page.dart';
import 'session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session();
  await session.load();
  runApp(TranscriptionApp(session: session));
}

class TranscriptionApp extends StatelessWidget {
  const TranscriptionApp({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Transcription',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      ),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) => session.isLoggedIn
            ? HomePage(session: session)
            : LoginPage(session: session),
      ),
    );
  }
}
