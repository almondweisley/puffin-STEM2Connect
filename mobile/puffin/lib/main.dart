//lib/main.dart
//
//
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/storage/local_db.dart';

 Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  //Open the offline storage before the first screen reads from it
  await LocalDb.instance.open();

  runApp(
    const ProviderScope(
      child: PuffinApp(),
    ),
  );
 }
