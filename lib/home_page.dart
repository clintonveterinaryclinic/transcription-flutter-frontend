import 'package:material_ui/material_ui.dart';

import 'session.dart';

/// Placeholder for what you see once you're logged in
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Transcription'),
        actions: [
          IconButton(
            onPressed: session.logout,
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(child: Text('Logged in to ${session.host}')),
    );
  }
}
