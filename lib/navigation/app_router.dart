import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../features/recipe/screens/recipe_detail_screen.dart';
import '../features/recipe/screens/recipe_entry_screen.dart';
import 'main_navigation_host.dart';
import 'package:provider/provider.dart';
import '../providers/pantry_provider.dart';

class AppRouter {
  static final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const MainNavigationHost(),
      ),
      GoRoute(
        path: '/recipe/entry',
        builder: (context, state) => RecipeEntryScreen(
          pantryIngredients: context.read<PantryProvider>().ingredients,
        ),
      ),
      GoRoute(
        path: '/recipe/:id',
        builder: (context, state) {
          final recipeId = state.pathParameters['id']!;
          final extra = state.extra as Map<String, dynamic>?;

          if (extra == null) {
            return const Scaffold(
              body: Center(child: Text('Recipe details missing')),
            );
          }

          return RecipeDetailPage(
            recipeId: recipeId,
            recipeTitle: extra['title'] ?? 'Recipe',
            recipeIngredients: extra['ingredients'] ?? [],
            ingredientMeasurements: extra['measurements'] ?? {},
            sharedIngredients: extra['sharedIngredients'] ?? [],
            onIngredientsUpdated: extra['onIngredientsUpdated'] ?? (_) {},
            userProfile: extra['userProfile'],
            onProfileUpdated: extra['onProfileUpdated'] ?? (_) {},
            onAddCommunityReview: extra['onAddCommunityReview'] ?? (_) {},
            reviews: extra['reviews'] ?? [],
            imageUrl: extra['imageUrl'] ?? '',
            cookTime: extra['cookTime'] ?? 0,
            rating: extra['rating'] ?? 0.0,
            nutrition: extra['nutrition'],
            instructions: extra['instructions'] ?? [],
            sourceUrl: extra['sourceUrl'],
            defaultServings: extra['defaultServings'] ?? 4,
            dismissedRestockIds: extra['dismissedRestockIds'] ?? {},
          );
        },
      ),
    ],
  );
}
