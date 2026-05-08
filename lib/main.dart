import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'app.dart';
import 'core/constants.dart';

/// App entry point.
/// Loads environment variables, initialises Firebase, then launches [PotluckApp].
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(
    fileName: '.env',
  ); // Load API keys from .env (see .env.example)
  ApiKeys.assertKeysPresent(); // Warn early in debug if any keys are missing
  await Firebase.initializeApp();
  runApp(const PotluckApp());
}
