import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'domain/scheduler/background_runner.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initBackgroundRunner();
  runApp(const ProviderScope(child: SeekHunterApp()));
}
