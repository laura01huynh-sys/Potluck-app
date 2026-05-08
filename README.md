# Potluck 🍳

Potluck is a smart pantry management and recipe discovery app built with Flutter. It leverages AI to help users track their ingredients and find the perfect meal based on what they already have.

## ✨ Key Features

- **Smart Ingredient Entry**: Capture or upload photos of your fridge/pantry. Our AI (Google Gemini) automatically detects and categorizes ingredients for you.
- **Pantry Management**: Organize your kitchen with 7 smart categories: Produce, Dairy & Refrigerated, Meat & Seafood, Pantry Essentials, Spices & Seasonings, Baking, and Frozen.
- **AI-Powered Recipe Matching**: Discover recipes from the Spoonacular API that prioritize the ingredients you already own.
- **Intelligent Caching**: Enjoy a snappy experience with a 30-minute recipe cache and smart refetching that only triggers when your pantry changes significantly.
- **Optimized Performance**: Built-in image compression and API retry logic ensure a smooth experience even on slower connections or when hitting rate limits.

## 🛠️ Tech Stack

- **Frontend**: Flutter / Dart
- **State Management**: Provider
- **Navigation**: GoRouter
- **AI/ML**: Google Gemini (Generative AI) for ingredient detection
- **Backend/APIs**: 
  - Edamam API for recipe data
  - Firebase 12+ (Authentication & Firestore)
  - Precompiled binary frameworks for faster iOS builds
- **Storage**: SharedPreferences & Firestore

## 🚀 Getting Started

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) installed and on your `PATH`
- For iOS: Xcode installed with CocoaPods (`sudo gem install cocoapods`)
- For Android: Android Studio with an emulator or a physical device

### 1. Clone & Install Dependencies
```bash
git clone <your-repo-url>
cd Potluck-app
flutter pub get
```

### 2. Configure Environment Variables
This project uses a `.env` file to store API keys locally — it is **never committed** to version control.

```bash
# Copy the template to create your local .env file
cp .env.example .env
```

Then open `.env` in any text editor and fill in your real credentials:
```
GEMINI_API_KEY=your_gemini_api_key_here
EDAMAM_APP_ID=your_edamam_app_id_here
EDAMAM_APP_KEY=your_edamam_app_key_here
```

| Key | Where to get it |
|---|---|
| `GEMINI_API_KEY` | [Google AI Studio](https://ai.google.dev/) |
| `EDAMAM_APP_ID` / `EDAMAM_APP_KEY` | [Edamam Developer Portal](https://developer.edamam.com/) |

### 3. Set Up iOS (first time only)
The project requires **iOS 15.0** or higher. We use precompiled binary frameworks to minimize compilation time.

```bash
cd ios
pod install --repo-update
cd ..
```

### 4. Run the App
```bash
# Run on a connected device or simulator
flutter run

# Run on a specific platform
flutter run -d ios
flutter run -d android
```

## 📁 Project Structure

- `lib/app.dart`: Application root with MultiProvider and auth routing.
- `lib/features/`: Feature-first modules (recipe, pantry, profile, auth).
- `lib/navigation/`: AppRouter configuration with `GoRouter`.
- `lib/providers/`: State management (Pantry, UserProfile, Reviews).
- `lib/services/`: API and AI service integrations (Gemini, Edamam).
- `lib/models/`: Shared data models.

## 📈 Recent Optimizations

- **Architectural Stabilization**: Transitioned to a feature-first structure for cleaner separation of concerns.
- **Environment Security**: Migrated all API keys to `flutter_dotenv` for protected credentials.
- **Build Optimization**: Integrated precompiled Firestore binary frameworks and raised iOS deployment target to 15.0 for improved stability and speed.
- **State Integration**: Centralized pantry and profile logic using Providers, removing redundant callbacks.

---
*Note: This project is actively being developed. For detailed implementation notes, refer to the internal summary files.*
