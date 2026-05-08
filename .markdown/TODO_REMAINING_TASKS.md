# TODO: Post-Refactor Cleanup & Stabilization

This document tracks the remaining technical debt and stabilization tasks identified during the architectural refactor.

## 1. Finalize Navigation (High Priority)
- [ ] **Wire Router**: Switch `PotluckApp` in `lib/app.dart` to use `MaterialApp.router`.
- [ ] **Auth Redirects**: Implement logic in `AppRouter` to automatically navigate between `/welcome` and `/` based on auth state.
- [ ] **Named Routes**: Refactor `RecipeFeed` and `Profile` screens to use `context.push()` instead of manual `Navigator.push` with `MaterialPageRoute`.

## 2. Eliminate Static State
- [ ] **RecipeProvider**: Replace `RecipeFeedScreenState.fetchedRecipesCache` with a `ChangeNotifier` to manage recipe persistence and search globally.
- [ ] **Dependency Injection**: Refactor service access to use `context.read<T>()` or `get_it` instead of static method calls.

## 3. Real-time Data & Profile
- [ ] **Firebase Integration**: Replace hardcoded mock profile data ("Laura Huynh") with real-time Firestore streams in `UserProfileProvider`.
- [ ] **Sync Logic**: Ensure following/unfollowing updates the global state immediately across all screens.

## 4. Stability & Error Handling
- [ ] **Error Boundaries**: Wrap major feature screens in `ErrorBoundary` widgets to catch rendering failures.
- [ ] **Global Logger**: Implement a centralized logging service for Firebase and API errors.

## 5. Maintenance
- [ ] **Import Cleanup**: Consolidate imports and remove unused references across the 48+ files touched during extraction.
- [ ] **Unit Tests**: Update remaining widget tests in `test/` to align with the new folder structure.

---
