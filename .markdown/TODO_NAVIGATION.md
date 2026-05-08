# TODO: Complete go_router Integration

This task involves migrating the app from manual `Navigator.push` stacking to declarative, URL-based routing using the `go_router` package.

## 1. Wire Router in App Root
- [ ] Modify `lib/app.dart` to use `MaterialApp.router`.
- [ ] Link `AppRouter.router` configuration.
- [ ] Inject `PantryProvider` and `UserProfileProvider` above the router in `MultiProvider`.

## 2. Implement Auth Redirection
- [ ] Update `lib/navigation/app_router.dart` with a `redirect` handler.
- [ ] Listen to `FirebaseService.authStateChanges` (or a dedicated `AuthProvider`).
- [ ] Automatically route to `/welcome` if unauthenticated.
- [ ] Automatically route to `/` (Home) if authenticated.

## 3. Refactor Navigation Host
- [ ] Update `MainNavigationHost` to use `GoRouter` for detail screen transitions.
- [ ] Replace `MaterialPageRoute` calls with `context.push('/recipe/123')`.
- [ ] Pass necessary state/extra data through router paths.

## 4. Final Cleanup & Linting
- [ ] Fix `AdvancedSearchScreen` and `DietaryHubScreen` missing definitions in `RecipeFeedScreen`.
- [ ] Remove unused `Navigator.push` imports and boilerplate.
- [ ] Verify deep linking works for recipe shares.

---
*Reference: [app_router.dart](file://Users/mrgoodboy/Documents/Potluck-app/lib/navigation/app_router.dart)*
