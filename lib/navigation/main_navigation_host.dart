// ignore_for_file: deprecated_member_use, library_private_types_in_public_api
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/pantry_provider.dart';
import '../providers/user_profile_provider.dart';
import '../providers/review_provider.dart';

import '../services/firebase_service.dart';
import '../services/pantry_service.dart';
import '../services/profile_service.dart';
import '../services/maintenance_service.dart';
import '../models/ingredient.dart';
import '../models/review.dart';
import '../features/profile/models/user_profile.dart';
import '../features/pantry/screens/add_ingredient_screen.dart';
import '../features/pantry/screens/pantry_screen.dart';
import '../features/profile/screens/hub_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/shopping/screens/shopping_list_screen.dart';
import '../features/recipe/screens/recipe_feed_screen.dart';
import '../features/recipe/screens/recipe_detail_screen.dart';
import '../core/theme.dart';
import 'main_navigation.dart';

// ================= MAIN NAVIGATION (HUB) =================
/// Stateful host: owns shared state and builds tab content; delegates
/// visual shell to [MainNavigation] in navigation/main_navigation.dart.
class MainNavigationHost extends StatefulWidget {
  const MainNavigationHost({super.key});

  @override
  State<MainNavigationHost> createState() => _MainNavigationHostState();
}

class _MainNavigationHostState extends State<MainNavigationHost> {
  int _currentIndex = 0;
  Set<String> _selectedIngredientIds = {};

  @override
  void initState() {
    super.initState();
    MaintenanceService.runStartupTasks();
  }

  void _onTabTapped(int index) {
    if (_currentIndex == index) return;
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    final pantryProvider = context.watch<PantryProvider>();
    final profileProvider = context.watch<UserProfileProvider>();
    final reviewProvider = context.watch<CommunityReviewProvider>();

    final shoppingListCount = pantryProvider.ingredients
        .where(
          (ing) =>
              ing.needsPurchase &&
              !pantryProvider.dismissedRestockIds.contains(ing.id),
        )
        .length;

    return MainNavigation(
      currentIndex: _currentIndex,
      onTabTapped: _onTabTapped,
      shoppingListCount: shoppingListCount,
      tabBuilder: (index) => _buildScreen(
        index,
        pantryProvider,
        profileProvider,
        reviewProvider,
      ),
    );
  }

  Widget _buildScreen(
    int index,
    PantryProvider pantry,
    UserProfileProvider profile,
    CommunityReviewProvider reviews,
  ) {
    final userProfile =
        profile.userProfile ??
        UserProfile(
          userId: '1',
          userName: 'Loading...',
          recipesCookedCount: 0,
          estimatedMoneySaved: 0.0,
        );

    switch (index) {
      case 0:
        return PantryScreen(
          key: const PageStorageKey('PantryScreen'),
          onIngredientsUpdated: (ingredients) =>
              pantry.updateIngredients(ingredients),
          sharedIngredients: pantry.ingredients,
          selectedIngredientIds: _selectedIngredientIds,
          onSelectionChanged: (ids) {
            setState(() => _selectedIngredientIds = ids);
          },
          onFindRecipes: () {
            setState(() => _currentIndex = 1);
          },
        );
      case 1:
        return RecipeFeedScreen(
          key: const PageStorageKey('RecipeFeedScreen'),
          sharedIngredients: pantry.ingredients,
          onIngredientsUpdated: (ingredients) =>
              pantry.updateIngredients(ingredients),
          userProfile: userProfile,
          onProfileUpdated: (updated) => profile.updateProfile(updated),
          onAddCommunityReview: (review) => reviews.addReview(review),
          communityReviews: reviews.reviews,
          dismissedRestockIds: pantry.dismissedRestockIds,
          selectedIngredientIds: _selectedIngredientIds,
          onClearSelection: () {
            setState(() => _selectedIngredientIds = {});
          },
          onFollowAuthor: (authorId) => profile.toggleFollow(authorId ?? ''),
          isFollowingAuthor: (id) => profile.isFollowing(id),
        );
      case 2:
        return AddIngredientScreen(
          key: const PageStorageKey('AddIngredientScreen'),
          onSwitchTab: _onTabTapped,
          onAddIngredients: (newIngs) {
            final merged = PantryService.mergeConfirmedIngredients(
              pantry.ingredients,
              newIngs,
            );
            pantry.updateIngredients(merged);
          },
        );
      case 3:
        return ShoppingListScreen(
          key: const PageStorageKey('ShoppingListScreen'),
          pantryIngredients: pantry.ingredients,
          onRestock: (id) => pantry.restockAll([id]),
          onAddIngredients: (newIngs) {
            final merged = PantryService.mergeConfirmedIngredients(
              pantry.ingredients,
              newIngs,
            );
            pantry.updateIngredients(merged);
          },
          onDismissRestock: (itemId) => pantry.dismissRestockItem(itemId),
        );
      case 4:
        return HubScreen(
          key: const PageStorageKey('HubScreen'),
          body: ProfileScreen(
            pantryIngredients: pantry.ingredients,
            onIngredientsUpdated: (ingredients) =>
                pantry.updateIngredients(ingredients),
            userProfile: userProfile,
            onProfileUpdated: (updated) => profile.updateProfile(updated),
            onAddCommunityReview: (review) => reviews.addReview(review),
            communityReviews: reviews.reviews,
            followerCount: 0, // Simplified for now
            userRecipes: RecipeFeedScreenState.userRecipes,
            fetchedRecipesCache: RecipeFeedScreenState.fetchedRecipesCache,
            onRecipeTap: (context, recipe) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RecipeDetailPage(
                    sharedIngredients: pantry.ingredients,
                    onIngredientsUpdated: (ingredients) =>
                        pantry.updateIngredients(ingredients),
                    recipeTitle: recipe.title,
                    recipeIngredients: recipe.ingredients,
                    ingredientMeasurements: recipe.ingredientMeasurements,
                    userProfile: userProfile,
                    onProfileUpdated: (updated) =>
                        profile.updateProfile(updated),
                    recipeId: recipe.id,
                    onAddCommunityReview: (review) => reviews.addReview(review),
                    reviews: reviews.getReviewsForRecipe(recipe.id),
                    imageUrl: recipe.imageUrl.isNotEmpty ? recipe.imageUrl : '',
                    cookTime: recipe.cookTimeMinutes,
                    rating: recipe.rating,
                    nutrition: recipe.nutrition,
                    instructions: const [],
                    sourceUrl: recipe.sourceUrl,
                    defaultServings: 4,
                    dismissedRestockIds: pantry.dismissedRestockIds,
                  ),
                ),
              );
            },
            onDeleteRecipe: (id) {
              setState(() {
                RecipeFeedScreenState.userRecipes.removeWhere(
                  (r) => r['id'] == id,
                );
              });
            },
          ),
        );
      default:
        return const SizedBox.shrink();
  }
}
