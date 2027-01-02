import 'package:flutter/material.dart';

/// A page whose code the web app downloads when it is opened, so that the first
/// visit does not wait for it. On phones everything is already there.
///
/// [load] is the `loadLibrary` of a deferred import, [builder] uses it.
class LazyPage extends StatefulWidget {
  const LazyPage({required this.load, required this.builder, super.key});

  final Future<void> Function() load;
  final WidgetBuilder builder;

  @override
  State<LazyPage> createState() => _LazyPageState();
}

class _LazyPageState extends State<LazyPage> {
  late Future<void> _loaded = widget.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loaded,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      if (!snapshot.hasError) return widget.builder(context);
      // Offline, or a newer version of the site replaced the file.
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'This page could not be loaded. Check your connection, or '
                  'reload the site if it was just updated.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => setState(() {
                    _loaded = widget.load();
                  }),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
