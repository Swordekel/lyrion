// This is a basic Flutter widget test for LyrionMusic.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrion_music/widgets/cover_art.dart';

void main() {
  testWidgets('CoverArt displays music note icon when path is null', (WidgetTester tester) async {
    // Build the CoverArt widget.
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CoverArt(path: null, size: 100),
        ),
      ),
    );

    // Verify that the music note icon placeholder is displayed.
    expect(find.byIcon(Icons.music_note), findsOneWidget);
  });
}
