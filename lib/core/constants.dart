import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Central place for API keys, IDs, and design tokens used by the app.
///
/// Keys are loaded at runtime from the `.env` file (see project root).
/// To set up: copy `.env.example` → `.env` and fill in your real credentials.
/// The `.env` file is gitignored and MUST NEVER be committed.
class ApiKeys {
  /// Gemini API key. Set GEMINI_API_KEY in your .env file.
  static String get geminiApiKey =>
      dotenv.env['GEMINI_API_KEY'] ?? '';

  /// Edamam Recipe API credentials. Set EDAMAM_APP_ID and EDAMAM_APP_KEY in .env.
  static String get edamamAppId =>
      dotenv.env['EDAMAM_APP_ID'] ?? '';
  static String get edamamAppKey =>
      dotenv.env['EDAMAM_APP_KEY'] ?? '';

  /// Call once at startup (in main()) to catch missing keys during development.
  static void assertKeysPresent() {
    assert(geminiApiKey.isNotEmpty, 'GEMINI_API_KEY is missing from .env');
    assert(edamamAppId.isNotEmpty, 'EDAMAM_APP_ID is missing from .env');
    assert(edamamAppKey.isNotEmpty, 'EDAMAM_APP_KEY is missing from .env');
  }
}

/// Gemini API configuration for recipe generation and ingredient detection.
class GeminiConfig {
  /// Centralized Gemini API key (see ApiKeys above).
  static String get apiKey => ApiKeys.geminiApiKey;

  static const String recipeModel = 'gemini-2.5-flash';
  static const String detectionModel = 'gemini-2.5-flash';

  static String get endpoint =>
      'https://generativelanguage.googleapis.com/v1beta/models/$recipeModel:generateContent?key=$apiKey';

  static String get recipeEndpoint =>
      'https://generativelanguage.googleapis.com/v1beta/models/$recipeModel:generateContent?key=$apiKey';

  static String get detectionEndpoint =>
      'https://generativelanguage.googleapis.com/v1beta/models/$detectionModel:generateContent?key=$apiKey';
}

/// Design system colors
const Color kBoneCreame = Color.fromARGB(255, 239, 229, 203);
const Color kDarkerCreame = Color.fromARGB(255, 233, 228, 207);
const Color kDeepForestGreen = Color.fromARGB(255, 51, 93, 80);
const Color kMutedGold = Color.fromARGB(255, 203, 179, 98);
const Color kSageGreen = Color.fromARGB(255, 129, 166, 148);
const Color kSoftSlateGray = Color(0xFF4F6D7A);
const Color kSoftTerracotta = Color(0xFFE2725B);
const Color kCharcoal = Color(0xFF333333);
