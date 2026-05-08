// ignore_for_file: deprecated_member_use, library_private_types_in_public_api
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../../../core/dietary.dart'; // Added for RecipeDataConstants
import '../../../features/profile/models/user_profile.dart';
import '../../../models/ingredient.dart';
import '../../../models/recipe.dart';
import '../../../models/review.dart';
import '../../../models/recipe_filter.dart'; // Ensure this exists
import '../../../services/firebase_service.dart';
import '../../../services/gemini_recipe_service.dart';
import '../../../services/pantry_service.dart';
import '../../../services/dietary_filter_service.dart';
import '../../../services/ingredient_match_service.dart'; // Added
import '../../../services/edamam_service.dart'; // Added
import '../../../services/recipe_image_service.dart'; // Added
import '../widgets/recipe_card.dart';
import 'recipe_detail_screen.dart';
import 'recipe_entry_screen.dart';
import 'advanced_search_screen.dart';
import '../../profile/screens/dietary_hub_screen.dart';

class RecipeFeedScreen extends StatefulWidget {
  final List<Ingredient> sharedIngredients;
  final Function(List<Ingredient>) onIngredientsUpdated;
  final UserProfile userProfile;
  final Function(UserProfile)? onProfileUpdated;
  final Function(CommunityReview)? onAddCommunityReview;
  final List<CommunityReview> communityReviews;
  final Set<String> dismissedRestockIds;
  final Set<String> selectedIngredientIds;
  final VoidCallback? onClearSelection;
  final void Function(String? authorId)? onFollowAuthor;
  final bool Function(String? authorId) isFollowingAuthor;

  const RecipeFeedScreen({
    super.key,
    required this.sharedIngredients,
    required this.onIngredientsUpdated,
    required this.userProfile,
    this.onProfileUpdated,
    this.onAddCommunityReview,
    required this.communityReviews,
    this.dismissedRestockIds = const {},
    this.selectedIngredientIds = const {},
    this.onClearSelection,
    this.onFollowAuthor,
    this.isFollowingAuthor = _defaultIsFollowingAuthor,
  });

  @override
  State<RecipeFeedScreen> createState() => RecipeFeedScreenState();
}

bool _defaultIsFollowingAuthor(String? authorId) => false;

class RecipeFeedScreenState extends State<RecipeFeedScreen> {
  // Filter state
  late RecipeFilter _filter;
  final bool _debugForceShow = false;
  final EdamamRecipeService _edamamRecipeService = EdamamRecipeService();
  String? _remoteError;
  Future<List<Map<String, dynamic>>>? _remoteRecipesFuture;
  List<Map<String, dynamic>>? _cachedFilteredRecipes;
  String? _lastFilterSignature;
  // Track last pantry for significant change detection
  static const int _cacheMaxAgeMins = 30;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Profile-based filter state
  late Map<String, dynamic> _appliedFilters;
  bool _showDietaryBanner = true; // Track if banner is visible

  // Infinite scroll pagination state
  final ScrollController _scrollController = ScrollController();
  static const int _pageSize = 20;
  int _currentPage = 0;
  List<Map<String, dynamic>> _displayedRecipes = [];
  List<Map<String, dynamic>> _allFilteredRecipes = [];
  bool _isLoadingMore = false;
  bool _hasMoreRecipes = true;

  // Feed toggle state: 'forYou' or 'discover'
  String _selectedFeed = 'forYou';

  @override
  void initState() {
    super.initState();
    _filter = RecipeFilter(
      allergyIngredients: widget.userProfile.allergies,
      avoidedIngredients: widget.userProfile.avoided,
    );

    // Initialize applied filters from Profile
    _appliedFilters = {
      'diets': widget.userProfile.selectedLifestyles.toList(),
      'intolerances': widget.userProfile.allergies.toList(),
      'cuisines': <String>[],
      'mealTypes': <String>[],
      'cookingMethods': <String>[],
      'macroGoals': <String>[],
      'prepTime': '',
    };

    _remoteRecipesFuture = _fetchRemoteRecipes();

    // Add scroll listener for infinite scroll
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// Scroll listener for infinite scroll pagination
  void _onScroll() {
    if (_isLoadingMore || !_hasMoreRecipes) return;

    // Load more when user scrolls to 80% of the list
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    final threshold = maxScroll * 0.8;

    if (currentScroll >= threshold) {
      _loadMoreRecipes();
    }
  }

  /// Load next page of recipes
  void _loadMoreRecipes() {
    if (_isLoadingMore || !_hasMoreRecipes) return;

    setState(() {
      _isLoadingMore = true;
    });

    // Simulate a small delay for smooth UX
    Future.delayed(const Duration(milliseconds: 200), () {
      if (!mounted) return;

      final startIndex = (_currentPage + 1) * _pageSize;
      final endIndex = (startIndex + _pageSize).clamp(
        0,
        _allFilteredRecipes.length,
      );

      if (startIndex >= _allFilteredRecipes.length) {
        setState(() {
          _hasMoreRecipes = false;
          _isLoadingMore = false;
        });
        return;
      }

      final newRecipes = _allFilteredRecipes.sublist(startIndex, endIndex);

      setState(() {
        _displayedRecipes.addAll(newRecipes);
        _currentPage++;
        _hasMoreRecipes = endIndex < _allFilteredRecipes.length;
        _isLoadingMore = false;
      });
    });
  }

  /// Reset pagination when filters change or new data is loaded
  void _resetPagination(List<Map<String, dynamic>> allRecipes) {
    _allFilteredRecipes = allRecipes;
    _currentPage = 0;
    _hasMoreRecipes = allRecipes.length > _pageSize;

    // Load first page
    final endIndex = _pageSize.clamp(0, allRecipes.length);
    _displayedRecipes = allRecipes.sublist(0, endIndex);
  }

  @override
  void didUpdateWidget(RecipeFeedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.userProfile != widget.userProfile) {
      setState(() {
        _filter = _filter.copyWith(
          allergyIngredients: widget.userProfile.allergies,
          avoidedIngredients: widget.userProfile.avoided,
        );
      });
    }

    // Refetch when pantry contents significantly change (not on every tiny change)

    if (_hasSignificantChange(
      oldWidget.sharedIngredients,
      widget.sharedIngredients,
    )) {
      setState(() {
        _remoteRecipesFuture = _fetchRemoteRecipes();
      });
    }
  }

  /// Get sorted list of pantry ingredient names for cache key/change detection
  List<String> _getPantryList() {
    return widget.sharedIngredients
        .where(
          (ing) => (ing.unitType == UnitType.volume
              ? (ing.amount as double) > 0
              : amountAsDouble(ing.amount) > 0),
        )
        .map((ing) => ing.name.toLowerCase())
        .toList()
      ..sort();
  }

  /// Detect if pantry changed significantly (added/removed items, not quantity tweaks)
  bool _hasSignificantChange(
    List<Ingredient> oldList,
    List<Ingredient> newList,
  ) {
    final oldNames = oldList
        .where(
          (ing) => (ing.unitType == UnitType.volume
              ? (ing.amount as double) > 0
              : amountAsDouble(ing.amount) > 0),
        )
        .map((ing) => ing.name)
        .toSet();

    final newNames = newList
        .where(
          (ing) => (ing.unitType == UnitType.volume
              ? (ing.amount as double) > 0
              : amountAsDouble(ing.amount) > 0),
        )
        .map((ing) => ing.name)
        .toSet();

    // Significant if items were added or removed (not just quantity changes)
    return oldNames != newNames;
  }

  /// Get cache key based on sorted pantry ingredients
  Future<String> _getCacheKey() async {
    final pantryNames = _getPantryList();
    if (pantryNames.isEmpty) return 'edamam_cache_v1_empty';
    return 'edamam_cache_v1_${pantryNames.join('_')}';
  }

  /// Check if cache is still valid (less than 30 minutes old)
  Future<bool> _isCacheValid() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = await _getCacheKey();
      final timestampKey = '${cacheKey}_timestamp';

      final timestamp = prefs.getInt(timestampKey);
      if (timestamp == null) return false;

      final cacheAge = DateTime.now().difference(
        DateTime.fromMillisecondsSinceEpoch(timestamp),
      );
      final isValid = cacheAge.inMinutes < _cacheMaxAgeMins;
      return isValid;
    } catch (e) {
      return false;
    }
  }

  /// Load recipes from cache
  Future<List<Map<String, dynamic>>?> _loadFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = await _getCacheKey();
      final cachedJson = prefs.getString(cacheKey);

      if (cachedJson == null) {
        return null;
      }

      final decoded = jsonDecode(cachedJson) as List<dynamic>;
      final results = decoded.cast<Map<String, dynamic>>();
      return results;
    } catch (e) {
      return null;
    }
  }

  /// Save recipes to cache with timestamp
  Future<void> _saveToCache(List<Map<String, dynamic>> recipes) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cacheKey = await _getCacheKey();
      final timestampKey = '${cacheKey}_timestamp';

      final json = jsonEncode(recipes);
      await prefs.setString(cacheKey, json);
      await prefs.setInt(timestampKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      // ignore: empty catch blocks
    }
  }

  /// Fetch recipes with cache-first strategy
  /// Set [forceRefresh] to true to bypass cache and fetch from network
  Future<List<Map<String, dynamic>>> _fetchRemoteRecipes({
    bool forceRefresh = false,
  }) async {
    final pantryNames = _getPantryList();

    // Try cache first (unless force refresh)
    // This allows showing cached recipes on app startup even if pantry hasn't loaded yet
    if (!forceRefresh) {
      if (await _isCacheValid()) {
        final cached = await _loadFromCache();
        // Only use cache if it has actual recipes (don't return empty cache)
        if (cached != null && cached.isNotEmpty) {
          _remoteError = null;
          return cached;
        }
      }
    }

    // If pantry is empty, don't fetch new recipes (only use cache)
    if (pantryNames.isEmpty) {
      _remoteError = null;
      return [];
    }

    // Cache miss or expired or forced refresh - fetch from network
    try {
      _remoteError = null;

      // Note: Edamam fetches recipes based on pantry items
      // Dietary filters will be applied client-side after generation
      // Fetch more recipes (100) for infinite scroll pagination
      final results = await _edamamRecipeService.fetchRecipesFromPantry(
        widget.sharedIngredients,
        forceRefresh: forceRefresh,
        maxResults: 100,
      );
      if (results.isNotEmpty) {
        // Only cache if we got actual results (don't cache empty responses)
        await _saveToCache(results);
      }
      return results;
    } catch (e) {
      _remoteError = e.toString();

      // On network error, try to fall back to stale cache if available
      try {
        final prefs = await SharedPreferences.getInstance();
        final cacheKey = await _getCacheKey();
        final cachedJson = prefs.getString(cacheKey);
        if (cachedJson != null) {
          final decoded = jsonDecode(cachedJson) as List<dynamic>;
          return decoded.cast<Map<String, dynamic>>();
        }
      } catch (_) {}

      throw Exception(_remoteError);
    }
  }

  // Mock recipes database
  // User-created recipes (no bundled mock data)
  static final List<Map<String, dynamic>> userRecipes = [];

  // Cached fetched recipes from Edamam API (accessible to ProfileScreen for saved/cooked)
  static List<Map<String, dynamic>> fetchedRecipesCache = [];

  /// Calculate recipe match percentage (case-insensitive, partial matching)
  double _getRecipeMatchPercentage(List<String> recipeIngredients) {
    if (recipeIngredients.isEmpty) return 0.0;
    if (widget.sharedIngredients.isEmpty) return 0.0;

    int matched = 0;
    for (var recipeIng in recipeIngredients) {
      if (IngredientMatchService.isBasicStaple(recipeIng)) {
        matched++;
        continue;
      }
      final hasIngredient = widget.sharedIngredients.any((pantryIng) {
        final hasQuantity =
            pantryIng.amount != null &&
            (pantryIng.unitType == UnitType.volume
                ? (pantryIng.amount as double) > 0
                : amountAsDouble(pantryIng.amount) > 0);
        if (!hasQuantity) return false;
        return IngredientMatchService.ingredientMatches(
          recipeIng,
          pantryIng.name,
        );
      });
      if (hasIngredient) matched++;
    }

    return (matched / recipeIngredients.length) * 100.0;
  }

  /// Get count of missing ingredients
  int _getMissingIngredientsCount(List<String> recipeIngredients) {
    if (widget.sharedIngredients.isEmpty) {
      return recipeIngredients.length; // All missing if no pantry items
    }

    int missing = 0;
    for (var recipeIng in recipeIngredients) {
      if (IngredientMatchService.isBasicStaple(recipeIng)) {
        continue;
      }
      final hasIngredient = widget.sharedIngredients.any((pantryIng) {
        final hasQuantity =
            pantryIng.amount != null &&
            (pantryIng.unitType == UnitType.volume
                ? (pantryIng.amount as double) > 0
                : amountAsDouble(pantryIng.amount) > 0);
        if (!hasQuantity) return false;
        return IngredientMatchService.ingredientMatches(
          recipeIng,
          pantryIng.name,
        );
      });
      if (!hasIngredient) missing++;
    }
    return missing;
  }

  /// Get list of missing ingredients
  List<String> _getMissingIngredients(List<String> recipeIngredients) {
    if (widget.sharedIngredients.isEmpty) {
      return recipeIngredients; // All missing if no pantry items
    }

    final missing = <String>[];
    for (var recipeIng in recipeIngredients) {
      if (IngredientMatchService.isBasicStaple(recipeIng)) {
        continue;
      }
      final hasIngredient = widget.sharedIngredients.any((pantryIng) {
        final hasQuantity =
            pantryIng.amount != null &&
            (pantryIng.unitType == UnitType.volume
                ? (pantryIng.amount as double) > 0
                : amountAsDouble(pantryIng.amount) > 0);
        if (!hasQuantity) return false;
        return IngredientMatchService.ingredientMatches(
          recipeIng,
          pantryIng.name,
        );
      });
      if (!hasIngredient) missing.add(recipeIng);
    }
    return missing;
  }

  /// Check if recipe has all ingredients
  bool _isReadyToCook(List<String> recipeIngredients) {
    return _getMissingIngredientsCount(recipeIngredients) == 0;
  }

  /// Callback when AdvancedSearchScreen applies filters
  void _onFiltersApplied(Map<String, dynamic> filters) {
    // Update UI immediately for responsive feel
    setState(() {
      _appliedFilters = filters;
    });

    // Refetch recipes after UI update (non-blocking)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        setState(() {
          _remoteRecipesFuture = _fetchRemoteRecipes();
        });
      }
    });
  }

  /// Check if any filters are currently active
  bool _hasActiveFilters() {
    final diets = (_appliedFilters['diets'] as List<String>?) ?? [];
    final intolerances =
        (_appliedFilters['intolerances'] as List<String>?) ?? [];
    final cuisines = (_appliedFilters['cuisines'] as List<String>?) ?? [];
    final mealTypes = (_appliedFilters['mealTypes'] as List<String>?) ?? [];
    final cookingMethods =
        (_appliedFilters['cookingMethods'] as List<String>?) ?? [];
    final macroGoals = (_appliedFilters['macroGoals'] as List<String>?) ?? [];
    final prepTime = (_appliedFilters['prepTime'] as String?) ?? '';
    final searchQuery = (_appliedFilters['searchQuery'] as String?) ?? '';

    return diets.isNotEmpty ||
        intolerances.isNotEmpty ||
        cuisines.isNotEmpty ||
        mealTypes.isNotEmpty ||
        cookingMethods.isNotEmpty ||
        macroGoals.isNotEmpty ||
        prepTime.isNotEmpty ||
        searchQuery.isNotEmpty;
  }

  /// Get list of active filter chips with their type and value
  List<Map<String, String>> _getActiveFilterChips() {
    final chips = <Map<String, String>>[];

    final diets = (_appliedFilters['diets'] as List<String>?) ?? [];
    final intolerances =
        (_appliedFilters['intolerances'] as List<String>?) ?? [];
    final cuisines = (_appliedFilters['cuisines'] as List<String>?) ?? [];
    final mealTypes = (_appliedFilters['mealTypes'] as List<String>?) ?? [];
    final cookingMethods =
        (_appliedFilters['cookingMethods'] as List<String>?) ?? [];
    final macroGoals = (_appliedFilters['macroGoals'] as List<String>?) ?? [];
    final prepTime = (_appliedFilters['prepTime'] as String?) ?? '';
    final searchQuery = (_appliedFilters['searchQuery'] as String?) ?? '';

    for (final diet in diets) {
      chips.add({'type': 'diets', 'value': diet});
    }
    for (final intolerance in intolerances) {
      chips.add({'type': 'intolerances', 'value': intolerance});
    }
    for (final cuisine in cuisines) {
      chips.add({'type': 'cuisines', 'value': cuisine});
    }
    for (final mealType in mealTypes) {
      chips.add({'type': 'mealTypes', 'value': mealType});
    }
    for (final method in cookingMethods) {
      chips.add({'type': 'cookingMethods', 'value': method});
    }
    for (final macro in macroGoals) {
      chips.add({'type': 'macroGoals', 'value': macro});
    }
    if (prepTime.isNotEmpty) {
      chips.add({'type': 'prepTime', 'value': prepTime});
    }
    if (searchQuery.isNotEmpty) {
      chips.add({'type': 'searchQuery', 'value': '"$searchQuery"'});
    }

    return chips;
  }

  /// Remove a specific filter
  void _removeFilter(String filterType, String value) {
    setState(() {
      if (filterType == 'prepTime') {
        _appliedFilters['prepTime'] = '';
      } else if (filterType == 'searchQuery') {
        _appliedFilters['searchQuery'] = '';
      } else {
        final list = (_appliedFilters[filterType] as List<String>?) ?? [];
        list.remove(value);
        _appliedFilters[filterType] = list;
      }
      // Refetch recipes with updated filters
      _remoteRecipesFuture = _fetchRemoteRecipes();
    });
  }

  /// Clear all filters
  void _clearAllFilters() {
    // Update UI immediately - no need to refetch since recipes are cached
    setState(() {
      _appliedFilters = {
        'diets': <String>[],
        'intolerances': <String>[],
        'cuisines': <String>[],
        'mealTypes': <String>[],
        'cookingMethods': <String>[],
        'macroGoals': <String>[],
        'prepTime': '',
        'searchQuery': '',
      };
      // Reset pagination to show all recipes
      _resetPagination(_allFilteredRecipes);
    });
  }

  /// Build the filter chips widget
  Widget _buildFilterChips() {
    final chips = _getActiveFilterChips();
    if (chips.isEmpty) return const SizedBox.shrink();

    // Compact horizontal strip with explicit small height so it always renders
    return SizedBox(
      height: 28,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          // Clear All button
          GestureDetector(
            onTap: _clearAllFilters,
            child: Container(
              // Extra-thin Clear All chip with fixed height
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
              margin: const EdgeInsets.only(right: 8),
              constraints: const BoxConstraints(minHeight: 16, maxHeight: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.grey.withOpacity(0.2),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.grey.withOpacity(0.6),
                  width: 0.8,
                ),
              ),
              child: Text(
                'Clear All',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Colors.grey.shade700,
                  height: 1.0,
                ),
              ),
            ),
          ),
          // Individual filter chips
          ...chips.map((chip) {
            final type = chip['type']!;
            final value = chip['value']!;
            // Clean up display value (remove quotes for searchQuery)
            final displayValue = type == 'searchQuery' ? value : value;

            return Container(
              margin: const EdgeInsets.only(right: 8),
              child: Chip(
                // Minimal gap between label text and close icon
                labelPadding: const EdgeInsets.only(left: 8, right: 0),
                label: Text(
                  displayValue,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: kDeepForestGreen,
                  ),
                ),
                deleteIcon: const Icon(Icons.close, size: 13),
                deleteIconColor: kDeepForestGreen.withOpacity(0.7),
                onDeleted: () => _removeFilter(
                  type,
                  type == 'searchQuery' ? value.replaceAll('"', '') : value,
                ),
                backgroundColor: kDeepForestGreen.withOpacity(0.1),
                side: BorderSide(color: kDeepForestGreen.withOpacity(0.3)),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            );
          }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _remoteRecipesFuture,
        builder: (context, snapshot) {
          final isLoading = snapshot.connectionState == ConnectionState.waiting;
          final remoteRecipes = snapshot.data ?? [];
          final remoteError = snapshot.error?.toString() ?? _remoteError;

          // Cache fetched recipes for ProfileScreen's saved/cooked tabs
          // remoteRecipes are already converted by EdamamRecipeService.fetchRecipesFromPantry()
          if (remoteRecipes.isNotEmpty) {
            // Build set of IDs that are saved or cooked — never overwrite these
            // so that restored profile data survives a feed refresh
            final savedIds = <String>{
              ...widget.userProfile.savedRecipeIds,
              ...widget.userProfile.cookedRecipeIds,
            };

            // Start from existing cache (preserves restored saved/cooked entries)
            final recipesById = <String, Map<String, dynamic>>{
              for (final r in fetchedRecipesCache)
                if (r['id']?.toString() != null) r['id'].toString(): r,
            };

            // Add new remote recipes, but never overwrite saved/cooked entries
            for (final recipe in remoteRecipes) {
              final id = recipe['id']?.toString();
              if (id != null && id.isNotEmpty && !savedIds.contains(id)) {
                recipesById[id] = recipe;
              }
            }

            fetchedRecipesCache = recipesById.values.toList();
          }

          // Combine cached recipes with user recipes (no duplicates)
          // Use fetchedRecipesCache which already has deduplicated remote recipes
          var allRecipes = <Map<String, dynamic>>[
            ...fetchedRecipesCache,
            ...userRecipes,
          ];

          // Safety check: If data is missing, show error
          if (allRecipes.isEmpty && !isLoading) {
            return CustomScrollView(
              slivers: [
                SliverAppBar(
                  pinned: true,
                  expandedHeight: 0,
                  backgroundColor: kBoneCreame,
                  title: const Text('Potluck'),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Refresh Recipes',
                      onPressed: () {
                        setState(() {
                          _remoteRecipesFuture = _fetchRemoteRecipes(
                            forceRefresh: true,
                          );
                        });
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.add),
                      tooltip: 'Post a Recipe',
                      onPressed: () async {
                        final newRecipe = await Navigator.push<Recipe>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RecipeEntryScreen(
                              pantryIngredients: widget.sharedIngredients,
                            ),
                          ),
                        );

                        if (newRecipe != null && mounted) {
                          // Use empty string for imageUrl since we're not using ImagenService
                          final imageUrl = '';
                          setState(() {
                            final aspectChoices = [0.85, 0.88, 0.9, 0.92, 0.95];
                            final ar =
                                aspectChoices[Random().nextInt(
                                  aspectChoices.length,
                                )];
                            userRecipes.insert(0, {
                              'id': newRecipe.id,
                              'title': newRecipe.title,
                              'ingredients': newRecipe.ingredients,
                              'cookTime': newRecipe.cookTimeMinutes,
                              'rating': newRecipe.rating,
                              'reviews': newRecipe.reviewCount,
                              'imageUrl': imageUrl,
                              'aspectRatio': ar,
                              'authorName': newRecipe.authorName,
                            });
                          });
                        }
                      },
                    ),
                  ],
                  bottom: PreferredSize(
                    preferredSize: Size.fromHeight(
                      _hasActiveFilters() ? 120 : 76,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                          child: GestureDetector(
                            onTap: () {
                              Navigator.push<Map<String, dynamic>>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => AdvancedSearchScreen(
                                    userProfile: widget.userProfile,
                                    onApplyFilters: _onFiltersApplied,
                                  ),
                                ),
                              );
                            },
                            child: AbsorbPointer(
                              child: TextField(
                                controller: _searchController,
                                onChanged: (value) {
                                  setState(() {
                                    _searchQuery = value.toLowerCase();
                                  });
                                },
                                decoration: InputDecoration(
                                  hintText: 'Search recipes...',
                                  prefixIcon: const Icon(
                                    Icons.search,
                                    color: Colors.grey,
                                  ),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear),
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() {
                                              _searchQuery = '';
                                            });
                                          },
                                        )
                                      : null,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: kDeepForestGreen,
                                      width: 2,
                                    ),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(
                                      color: kDeepForestGreen,
                                      width: 2,
                                    ),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(
                                      color: kDeepForestGreen,
                                      width: 2,
                                    ),
                                  ),
                                  filled: true,
                                  fillColor: kBoneCreame.withOpacity(0.5),
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: _buildFilterChips(),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.restaurant_menu,
                          size: 48,
                          color: Colors.grey.shade300,
                        ),
                        Text(
                          'No recipes available',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Add a recipe or ingredients to get started!',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          }

          // Cache filtering/sorting to avoid recomputation on tab switches
          final pantryKey = _getPantryList().join('|');
          final dietsKey =
              ((_appliedFilters['diets'] as List<dynamic>?) ?? [])
                  .map((e) => e.toString().toLowerCase())
                  .toList()
                ..sort();
          final intolerancesKey =
              ((_appliedFilters['intolerances'] as List<dynamic>?) ?? [])
                  .map((e) => e.toString().toLowerCase())
                  .toList()
                ..sort();
          final cuisinesKey =
              ((_appliedFilters['cuisines'] as List<dynamic>?) ?? [])
                  .map((e) => e.toString().toLowerCase())
                  .toList()
                ..sort();
          final mealTypesKey =
              ((_appliedFilters['mealTypes'] as List<dynamic>?) ?? [])
                  .map((e) => e.toString().toLowerCase())
                  .toList()
                ..sort();
          final cookingMethodsKey =
              ((_appliedFilters['cookingMethods'] as List<dynamic>?) ?? [])
                  .map((e) => e.toString().toLowerCase())
                  .toList()
                ..sort();
          final macroGoalsKey =
              ((_appliedFilters['macroGoals'] as List<dynamic>?) ?? [])
                  .map((e) => e.toString().toLowerCase())
                  .toList()
                ..sort();
          final prepTimeKey = (_appliedFilters['prepTime'] as String?) ?? '';
          final advancedSearchQuery =
              (_appliedFilters['searchQuery'] as String?) ?? '';
          final allIdsKey = allRecipes
              .map((r) => r['id']?.toString() ?? '')
              .join('|');
          final signature = [
            pantryKey,
            allIdsKey,
            dietsKey.join(','),
            intolerancesKey.join(','),
            cuisinesKey.join(','),
            mealTypesKey.join(','),
            cookingMethodsKey.join(','),
            macroGoalsKey.join(','),
            prepTimeKey,
            _searchQuery,
            advancedSearchQuery,
            _debugForceShow.toString(),
          ].join('::');

          List<Map<String, dynamic>> filteredRecipes;
          if (_lastFilterSignature == signature &&
              _cachedFilteredRecipes != null) {
            filteredRecipes = _cachedFilteredRecipes!;
            // Ensure pagination is initialized from cache
            if (_allFilteredRecipes.isEmpty ||
                _allFilteredRecipes != filteredRecipes) {
              _resetPagination(filteredRecipes);
            }
          } else {
            // Sort by pantry match percentage first (more matches = better), then by rating
            allRecipes.sort((a, b) {
              // Calculate match percentages
              final aIngredients = (a['ingredients'] as List<dynamic>? ?? [])
                  .map((e) => e.toString().toLowerCase().trim())
                  .toList();
              final bIngredients = (b['ingredients'] as List<dynamic>? ?? [])
                  .map((e) => e.toString().toLowerCase().trim())
                  .toList();

              final pantryNames = widget.sharedIngredients
                  .where(
                    (ing) =>
                        ing.amount != null &&
                        ((ing.unitType == UnitType.volume &&
                                (ing.amount as double) > 0) ||
                            (ing.unitType != UnitType.volume &&
                                amountAsDouble(ing.amount) > 0)),
                  )
                  .map((e) => e.name.toLowerCase().trim())
                  .toSet();

              int aMatches = 0, bMatches = 0;
              for (var ing in aIngredients) {
                if (IngredientMatchService.isBasicStaple(ing)) {
                  aMatches++;
                  continue;
                }
                if (pantryNames.any(
                  (p) => IngredientMatchService.ingredientMatches(ing, p),
                )) {
                  aMatches++;
                }
              }
              for (var ing in bIngredients) {
                if (IngredientMatchService.isBasicStaple(ing)) {
                  bMatches++;
                  continue;
                }
                if (pantryNames.any(
                  (p) => IngredientMatchService.ingredientMatches(ing, p),
                )) {
                  bMatches++;
                }
              }

              // Higher match count comes first
              final aMatchPct = aIngredients.isNotEmpty
                  ? (aMatches / aIngredients.length) * 100
                  : 0;
              final bMatchPct = bIngredients.isNotEmpty
                  ? (bMatches / bIngredients.length) * 100
                  : 0;

              // Compare match percentages first (descending)
              final matchComparison = bMatchPct.compareTo(aMatchPct);
              if (matchComparison != 0) return matchComparison;

              // If match is equal, use rating as tiebreaker
              final ratingA = a['rating'] as double? ?? 0.0;
              final ratingB = b['rating'] as double? ?? 0.0;
              return ratingB.compareTo(ratingA);
            });

            // Apply feed-based filtering first
            if (_selectedFeed == 'forYou') {
              // FOR YOU: Show pantry-based recipes (Edamam API recipes)
              filteredRecipes = allRecipes.where((recipe) {
                final authorName = recipe['authorName'] as String? ?? '';
                // Show only API-fetched recipes (not user-created)
                return authorName != 'You' && authorName != 'Anonymous';
              }).toList();
            } else {
              // DISCOVER: Show community/user-created recipes
              filteredRecipes = allRecipes.where((recipe) {
                final authorName = recipe['authorName'] as String? ?? '';
                // Show only user-created recipes
                return authorName == 'You' || authorName == 'Anonymous';
              }).toList();
            }

            // Apply ingredient matching and dietary filtering
            if (_debugForceShow) {
              // Keep current filtered recipes
            } else {
              filteredRecipes = filteredRecipes.where((recipe) {
                final ingredientsList =
                    recipe['ingredients'] as List<dynamic>? ?? [];
                final ingredients = ingredientsList
                    .map((s) => s.toString().toLowerCase().trim())
                    .toList();

                // Apply dietary filtering to ALL recipes (uses dietary_filter_service)
                if (dietsKey.isNotEmpty || intolerancesKey.isNotEmpty) {
                  for (final diet in dietsKey) {
                    final blocked =
                        RecipeDataConstants.lifestyleRules[diet
                            .toLowerCase()] ??
                        [];
                    if (blocked.isNotEmpty &&
                        ingredients.any(
                          (ing) =>
                              !FilterService.isIngredientSafe(ing, blocked),
                        )) {
                      return false;
                    }
                  }
                  for (final intolerance in intolerancesKey) {
                    if (RecipeFilterService.recipeContainsIntolerance(
                      ingredients,
                      intolerance,
                    )) {
                      return false;
                    }
                  }
                }

                // For "For You" feed, recipes are already pantry-matched by Edamam API
                if (_selectedFeed == 'forYou') {
                  return true;
                }

                // For "Discover" feed, no additional filtering needed
                return true;
              }).toList();
            }

            // Apply search filter from main search bar
            if (_searchQuery.isNotEmpty) {
              filteredRecipes = filteredRecipes.where((recipe) {
                final title = (recipe['title'] as String).toLowerCase();
                return title.contains(_searchQuery);
              }).toList();
            }

            // Apply search filter from Advanced Search page
            if (advancedSearchQuery.isNotEmpty) {
              filteredRecipes = filteredRecipes.where((recipe) {
                final title = (recipe['title'] as String).toLowerCase();
                return title.contains(advancedSearchQuery);
              }).toList();
            }

            // Apply prep time filter
            if (prepTimeKey.isNotEmpty) {
              filteredRecipes = filteredRecipes.where((recipe) {
                final cookTime = recipe['cookTime'] as int? ?? 30;
                if (prepTimeKey.contains('15')) {
                  return cookTime <= 15;
                } else if (prepTimeKey.contains('30')) {
                  return cookTime <= 30;
                } else if (prepTimeKey.contains('45')) {
                  return cookTime <= 45;
                } else if (prepTimeKey.contains('1hr') ||
                    prepTimeKey.contains('slow')) {
                  return cookTime > 45;
                }
                return true;
              }).toList();
            }

            // Apply meal type filter
            if (mealTypesKey.isNotEmpty) {
              filteredRecipes = filteredRecipes.where((recipe) {
                final recipeMealTypes =
                    (recipe['mealTypes'] as List<dynamic>?)
                        ?.map((e) => e.toString().toLowerCase())
                        .toList() ??
                    ['lunch'];
                // Check if any selected meal type matches
                return mealTypesKey.any((selectedType) {
                  final normalizedSelected = selectedType
                      .replaceAll(' ', '')
                      .toLowerCase();
                  return recipeMealTypes.any((recipeType) {
                    final normalizedRecipe = recipeType
                        .replaceAll(' ', '')
                        .toLowerCase();
                    return normalizedRecipe.contains(normalizedSelected) ||
                        normalizedSelected.contains(normalizedRecipe) ||
                        // Handle main course = dinner/lunch
                        (normalizedSelected == 'maincourse' &&
                            (normalizedRecipe == 'dinner' ||
                                normalizedRecipe == 'lunch'));
                  });
                });
              }).toList();
            }

            // Apply macro goals filter
            if (macroGoalsKey.isNotEmpty) {
              filteredRecipes = filteredRecipes.where((recipe) {
                final nutrition = recipe['nutrition'];
                if (nutrition == null) {
                  return true; // Don't filter out recipes without nutrition info
                }

                // Extract nutrition values
                int calories = 0;
                double protein = 0;
                double carbs = 0;
                double fat = 0;

                if (nutrition is Map<String, dynamic>) {
                  calories = (nutrition['calories'] as num?)?.toInt() ?? 0;
                  protein = (nutrition['protein'] as num?)?.toDouble() ?? 0;
                  carbs = (nutrition['carbs'] as num?)?.toDouble() ?? 0;
                  fat = (nutrition['fat'] as num?)?.toDouble() ?? 0;
                }

                for (final goal in macroGoalsKey) {
                  if (goal.contains('high protein') && protein < 20) {
                    return false;
                  }
                  if (goal.contains('low carb') && carbs > 20) return false;
                  if (goal.contains('low calorie') && calories > 400) {
                    return false;
                  }
                  if (goal.contains('low fat') && fat > 15) return false;
                }
                return true;
              }).toList();
            }

            // Filter by selected ingredients from Pantry screen
            if (widget.selectedIngredientIds.isNotEmpty) {
              // Get the names of selected ingredients
              final selectedIngredientNames = widget.sharedIngredients
                  .where((ing) => widget.selectedIngredientIds.contains(ing.id))
                  .map((ing) => ing.name.toLowerCase().trim())
                  .toSet();

              // Filter recipes that contain at least one selected ingredient
              filteredRecipes = filteredRecipes.where((recipe) {
                final ingredientsList =
                    recipe['ingredients'] as List<dynamic>? ?? [];
                final ingredients = ingredientsList
                    .map((s) => s.toString().toLowerCase().trim())
                    .toList();

                // Check if recipe contains any selected ingredient
                return selectedIngredientNames.any(
                  (selected) => ingredients.any(
                    (recipeIng) => IngredientMatchService.ingredientMatches(
                      recipeIng,
                      selected,
                    ),
                  ),
                );
              }).toList();

              // Sort to prioritize recipes with more selected ingredients
              filteredRecipes.sort((a, b) {
                final aIngredients = (a['ingredients'] as List<dynamic>? ?? [])
                    .map((e) => e.toString().toLowerCase().trim())
                    .toList();
                final bIngredients = (b['ingredients'] as List<dynamic>? ?? [])
                    .map((e) => e.toString().toLowerCase().trim())
                    .toList();

                int aMatches = 0, bMatches = 0;
                for (final selected in selectedIngredientNames) {
                  if (aIngredients.any(
                    (ing) =>
                        IngredientMatchService.ingredientMatches(ing, selected),
                  )) {
                    aMatches++;
                  }
                  if (bIngredients.any(
                    (ing) =>
                        IngredientMatchService.ingredientMatches(ing, selected),
                  )) {
                    bMatches++;
                  }
                }

                // Sort by number of matching selected ingredients (descending)
                return bMatches.compareTo(aMatches);
              });
            }

            _cachedFilteredRecipes = filteredRecipes;
            _lastFilterSignature = signature;

            // Reset pagination when filter changes
            _resetPagination(filteredRecipes);
          }

          return CustomScrollView(
            controller: _scrollController,
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 0,
                backgroundColor: kBoneCreame,
                title: const Text('Potluck'),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Refresh Recipes',
                    onPressed: () {
                      setState(() {
                        _remoteRecipesFuture = _fetchRemoteRecipes(
                          forceRefresh: true,
                        );
                      });
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: 'Post a Recipe',
                    onPressed: () async {
                      final newRecipe = await Navigator.push<Recipe>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => RecipeEntryScreen(
                            pantryIngredients: widget.sharedIngredients,
                          ),
                        ),
                      );

                      if (newRecipe != null && mounted) {
                        // Use empty string for imageUrl since we're not using ImagenService
                        final imageUrl = '';
                        setState(() {
                          final aspectChoices = [0.85, 0.88, 0.9, 0.92, 0.95];
                          final ar =
                              aspectChoices[Random().nextInt(
                                aspectChoices.length,
                              )];
                          userRecipes.insert(0, {
                            'id': newRecipe.id,
                            'title': newRecipe.title,
                            'ingredients': newRecipe.ingredients,
                            'cookTime': newRecipe.cookTimeMinutes,
                            'rating': newRecipe.rating,
                            'reviews': newRecipe.reviewCount,
                            'imageUrl': imageUrl,
                            'aspectRatio': ar,
                            'authorName': newRecipe.authorName,
                          });
                        });
                      }
                    },
                  ),
                ],
                bottom: PreferredSize(
                  // Slightly tighter header so recipes start closer to the search bar
                  preferredSize: Size.fromHeight(
                    _hasActiveFilters() ? 152 : 112,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Segmented Control Toggle
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Container(
                          decoration: BoxDecoration(
                            color: kDeepForestGreen.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _selectedFeed = 'forYou';
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _selectedFeed == 'forYou'
                                          ? kDeepForestGreen
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: _selectedFeed == 'forYou'
                                          ? [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(
                                                  0.1,
                                                ),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : [],
                                    ),
                                    child: Text(
                                      'For You',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: _selectedFeed == 'forYou'
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: _selectedFeed == 'forYou'
                                            ? kBoneCreame
                                            : kDeepForestGreen.withOpacity(0.6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _selectedFeed = 'discover';
                                    });
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _selectedFeed == 'discover'
                                          ? kDeepForestGreen
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: _selectedFeed == 'discover'
                                          ? [
                                              BoxShadow(
                                                color: Colors.black.withOpacity(
                                                  0.1,
                                                ),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : [],
                                    ),
                                    child: Text(
                                      'Discover',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: _selectedFeed == 'discover'
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: _selectedFeed == 'discover'
                                            ? kBoneCreame
                                            : kDeepForestGreen.withOpacity(0.6),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Search bar with symmetric gap above and below the filter chips
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                        child: GestureDetector(
                          onTap: () {
                            Navigator.push<Map<String, dynamic>>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => AdvancedSearchScreen(
                                  userProfile: widget.userProfile,
                                  onApplyFilters: _onFiltersApplied,
                                ),
                              ),
                            );
                          },
                          child: AbsorbPointer(
                            child: TextField(
                              controller: _searchController,
                              onChanged: (value) {
                                setState(() {
                                  _searchQuery = value.toLowerCase();
                                });
                              },
                              decoration: InputDecoration(
                                hintText: 'Search recipes...',
                                prefixIcon: const Icon(
                                  Icons.search,
                                  color: Colors.grey,
                                ),
                                suffixIcon: _searchQuery.isNotEmpty
                                    ? IconButton(
                                        icon: const Icon(Icons.clear),
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() {
                                            _searchQuery = '';
                                          });
                                        },
                                      )
                                    : null,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: kDeepForestGreen,
                                    width: 2,
                                  ),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                    color: kDeepForestGreen,
                                    width: 2,
                                  ),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: kDeepForestGreen,
                                    width: 2,
                                  ),
                                ),
                                filled: true,
                                fillColor: kBoneCreame.withOpacity(0.5),
                                contentPadding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: _buildFilterChips(),
                      ),
                    ],
                  ),
                ),
              ),
              // Dietary Restrictions Banner (dismissible)
              if (_showDietaryBanner &&
                  (widget.userProfile.allergies.isNotEmpty ||
                      widget.userProfile.avoided.isNotEmpty ||
                      widget.userProfile.selectedLifestyles.isNotEmpty))
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: kDeepForestGreen.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: kDeepForestGreen.withOpacity(0.2),
                          width: 1,
                        ),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.info_outline,
                            size: 20,
                            color: kDeepForestGreen,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Your Dietary Restrictions',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: kDeepForestGreen,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    if (widget
                                        .userProfile
                                        .allergies
                                        .isNotEmpty) ...[
                                      ...widget.userProfile.allergies.map(
                                        (allergy) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade50,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: Colors.red.shade200,
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Text(
                                            '⚠️ $allergy',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.red.shade700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (widget
                                        .userProfile
                                        .avoided
                                        .isNotEmpty) ...[
                                      ...widget.userProfile.avoided.map(
                                        (avoided) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.orange.shade50,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: Colors.orange.shade200,
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Text(
                                            avoided,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.orange.shade700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (widget
                                        .userProfile
                                        .selectedLifestyles
                                        .isNotEmpty) ...[
                                      ...widget.userProfile.selectedLifestyles
                                          .map(
                                            (lifestyle) => Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: Colors.blue.shade50,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                border: Border.all(
                                                  color: Colors.blue.shade200,
                                                  width: 0.5,
                                                ),
                                              ),
                                              child: Text(
                                                lifestyle,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.blue.shade700,
                                                ),
                                              ),
                                            ),
                                          ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (context) => DietaryHubScreen(
                                      userProfile: widget.userProfile,
                                      onProfileUpdated:
                                          widget.onProfileUpdated!,
                                    ),
                                  ),
                                ),
                                child: Icon(
                                  Icons.edit,
                                  size: 16,
                                  color: kDeepForestGreen,
                                ),
                              ),
                              const SizedBox(height: 8),
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    _showDietaryBanner = false;
                                  });
                                },
                                child: Icon(
                                  Icons.close,
                                  size: 16,
                                  color: kDeepForestGreen.withOpacity(0.5),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              // Selected Ingredients Filter Banner
              if (widget.selectedIngredientIds.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: kMutedGold.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: kMutedGold.withOpacity(0.4),
                          width: 1,
                        ),
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Icon(Icons.filter_list, size: 20, color: kMutedGold),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Filtering by ${widget.selectedIngredientIds.length} selected ingredient${widget.selectedIngredientIds.length > 1 ? 's' : ''}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: kDeepForestGreen,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: widget.sharedIngredients
                                      .where(
                                        (ing) => widget.selectedIngredientIds
                                            .contains(ing.id),
                                      )
                                      .map(
                                        (ing) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: kMutedGold.withOpacity(0.2),
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                            border: Border.all(
                                              color: kMutedGold.withOpacity(
                                                0.5,
                                              ),
                                              width: 0.5,
                                            ),
                                          ),
                                          child: Text(
                                            ing.name,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: kDeepForestGreen,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () {
                              widget.onClearSelection?.call();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: kMutedGold.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.close,
                                size: 16,
                                color: kDeepForestGreen,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (isLoading)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('Finding recipes that match your pantry...'),
                      ],
                    ),
                  ),
                ),
              if (remoteError != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: kSoftTerracotta.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        remoteError,
                        style: const TextStyle(color: kSoftTerracotta),
                      ),
                    ),
                  ),
                ),
              // Recipe grid with items
              if (widget.sharedIngredients.isEmpty)
                SliverFillRemaining(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          size: 64,
                          color: Colors.grey.shade300,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Add ingredients to get started!',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Browse all recipes or add items from your pantry',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey.shade500,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: Padding(
                    // Remove extra top padding so recipes sit right under the header/banners
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: MasonryGridView.count(
                      // For You = 1 column; Discover = 2 columns
                      crossAxisCount: _selectedFeed == 'forYou' ? 1 : 2,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: _selectedFeed == 'forYou' ? 0 : 16,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _displayedRecipes.length,
                      itemBuilder: (context, index) {
                        final recipe = _displayedRecipes[index];
                        final ingredientsList =
                            recipe['ingredients'] as List<dynamic>? ?? [];
                        final ingredients = ingredientsList
                            .map((e) => e.toString())
                            .toList();

                        // Smart image URL: use existing URL if valid, otherwise use curated fallback
                        final recipeTitle = recipe['title'] as String;
                        final rawImageUrl = recipe['imageUrl'] as String?;
                        final imageUrl =
                            (rawImageUrl != null && rawImageUrl.isNotEmpty)
                            ? rawImageUrl
                            : ''; // No fallback - show no image

                        // Compute real rating & review count from community reviews
                        final recipeId = recipe['id'] as String;
                        final recipeReviews = widget.communityReviews
                            .where((r) => r.recipeId == recipeId)
                            .toList();
                        final realReviewCount = recipeReviews.length;
                        final realRating = realReviewCount > 0
                            ? recipeReviews
                                      .map((r) => r.rating)
                                      .reduce((a, b) => a + b) /
                                  realReviewCount
                            : 0.0; // Show 0 stars when no reviews

                        return RecipeCard(
                          sharedIngredients: widget.sharedIngredients,
                          onIngredientsUpdated: widget.onIngredientsUpdated,
                          recipeTitle: recipeTitle,
                          recipeIngredients: ingredients,
                          cookTime: recipe['cookTime'] as int,
                          rating: realRating.toDouble(),
                          reviewCount: realReviewCount,
                          matchPercentage: _getRecipeMatchPercentage(
                            ingredients,
                          ),
                          nutrition: recipe['nutrition'] != null
                              ? (recipe['nutrition'] is Nutrition
                                    ? recipe['nutrition'] as Nutrition
                                    : Nutrition.fromMap(
                                        (recipe['nutrition']
                                            as Map<String, dynamic>),
                                      ))
                              : null,
                          instructions:
                              (recipe['instructions'] as List<dynamic>?)
                                  ?.map((e) => e.toString())
                                  .toList() ??
                              [],
                          missingCount: _getMissingIngredientsCount(
                            ingredients,
                          ),
                          missingIngredients: _getMissingIngredients(
                            ingredients,
                          ),
                          isReadyToCook: _isReadyToCook(ingredients),
                          isRecommendation: false,
                          onTap: (context) => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RecipeDetailPage(
                                sharedIngredients: widget.sharedIngredients,
                                onIngredientsUpdated:
                                    widget.onIngredientsUpdated,
                                recipeTitle: recipeTitle,
                                recipeIngredients: ingredients,
                                ingredientMeasurements:
                                    (recipe['ingredientMeasurements']
                                            as Map<String, dynamic>?)
                                        ?.cast<String, String>() ??
                                    {},
                                userProfile: widget.userProfile,
                                onProfileUpdated: widget.onProfileUpdated,
                                recipeId: recipe['id'] as String,
                                onAddCommunityReview:
                                    widget.onAddCommunityReview,
                                reviews: widget.communityReviews
                                    .where(
                                      (r) =>
                                          r.recipeId ==
                                          (recipe['id'] as String),
                                    )
                                    .toList(),
                                imageUrl: imageUrl,
                                cookTime: recipe['cookTime'] as int,
                                rating: realRating.toDouble(),
                                nutrition: recipe['nutrition'] != null
                                    ? (recipe['nutrition'] is Nutrition
                                          ? recipe['nutrition'] as Nutrition
                                          : Nutrition.fromMap(
                                              (recipe['nutrition']
                                                  as Map<String, dynamic>),
                                            ))
                                    : null,
                                instructions:
                                    (recipe['instructions'] as List<dynamic>?)
                                        ?.map((e) => e.toString())
                                        .toList() ??
                                    [],
                                sourceUrl: recipe['sourceUrl'] as String?,
                                defaultServings:
                                    (recipe['servings'] as int?) ?? 4,
                                dismissedRestockIds: widget.dismissedRestockIds,
                              ),
                            ),
                          ),
                          ensureRecipeImageCached: (recipeId, imageUrl) async {
                            if (imageUrl == null ||
                                imageUrl.isEmpty ||
                                imageUrl.startsWith('/'))
                              return;
                            try {
                              final localImagePath =
                                  await RecipeImageFileService.downloadAndSaveImage(
                                    imageUrl: imageUrl,
                                    recipeId: recipeId,
                                  );
                              if (localImagePath == null) return;
                              final fetchedIndex = RecipeFeedScreenState
                                  .fetchedRecipesCache
                                  .indexWhere((r) => r['id'] == recipeId);
                              if (fetchedIndex != -1) {
                                RecipeFeedScreenState
                                        .fetchedRecipesCache[fetchedIndex]['imageUrl'] =
                                    localImagePath;
                              }
                              final userIndex = RecipeFeedScreenState
                                  .userRecipes
                                  .indexWhere((r) => r['id'] == recipeId);
                              if (userIndex != -1) {
                                RecipeFeedScreenState
                                        .userRecipes[userIndex]['imageUrl'] =
                                    localImagePath;
                              }
                            } catch (_) {}
                          },
                          onEditRecipe: (recipe['authorName'] ?? '') == 'You'
                              ? (context) {
                                  final recipeMap = RecipeFeedScreenState
                                      .userRecipes
                                      .firstWhere(
                                        (r) => r['id'] == recipe['id'],
                                        orElse: () => <String, dynamic>{},
                                      );
                                  if (recipeMap.isEmpty) return;
                                  final r = Recipe(
                                    id: recipeMap['id'],
                                    title: recipeMap['title'],
                                    imageUrl: recipeMap['imageUrl'] ?? '',
                                    ingredients: recipeMap['ingredients'],
                                    ingredientTags: {},
                                    cookTimeMinutes:
                                        recipeMap['cookTime'] ?? 30,
                                    rating: recipeMap['rating'] ?? 4.0,
                                    reviewCount: recipeMap['reviews'] ?? 0,
                                    createdDate: DateTime.now(),
                                    isSaved: false,
                                    mealTypes: ['lunch'],
                                    proteinGrams: 0,
                                    authorName:
                                        recipeMap['authorName'] ?? 'Anonymous',
                                    aspectRatio:
                                        recipeMap['aspectRatio'] ?? 1.0,
                                  );
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => RecipeEntryScreen(
                                        pantryIngredients:
                                            widget.sharedIngredients,
                                        existingRecipe: r,
                                      ),
                                    ),
                                  );
                                }
                              : null,
                          userProfile: widget.userProfile,
                          onProfileUpdated: widget.onProfileUpdated,
                          recipeId: recipe['id'] as String,
                          imageUrl: imageUrl,
                          ingredientMeasurements:
                              (recipe['ingredientMeasurements']
                                      as Map<String, dynamic>?)
                                  ?.cast<String, String>() ??
                              {},
                          aspectRatio: _selectedFeed == 'forYou'
                              ? 1.0
                              : (recipe['aspectRatio'] as double?) ?? 1.0,
                          isAuthor: (recipe['authorName'] ?? '') == 'You',
                          onAddCommunityReview: widget.onAddCommunityReview,
                          communityReviews: widget.communityReviews,
                          sourceUrl: recipe['sourceUrl'] as String?,
                          defaultServings: (recipe['servings'] as int?) ?? 4,
                          dismissedRestockIds: widget.dismissedRestockIds,
                          authorName: recipe['authorName'] as String?,
                          authorAvatar: recipe['authorAvatar'] as String?,
                          authorId: recipe['authorId'] as String?,
                          isDiscoverFeed: _selectedFeed == 'discover',
                          onFollowAuthor: widget.onFollowAuthor,
                          isFollowing: widget.isFollowingAuthor(
                            recipe['authorId'] as String?,
                          ),
                          onDelete: (id) {
                            setState(() {
                              userRecipes.removeWhere((r) => r['id'] == id);
                            });
                          },
                        );
                      },
                    ),
                  ),
                ),
              // Loading indicator for infinite scroll
              if (_isLoadingMore)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: kDeepForestGreen,
                        ),
                      ),
                    ),
                  ),
                ),
              // "Load more" message or end of list
              if (!_isLoadingMore &&
                  _hasMoreRecipes &&
                  _displayedRecipes.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        'Scroll for more recipes',
                        style: TextStyle(
                          color: Colors.grey.shade500,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
              // Bottom padding for navigation bar
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          );
        },
      ),
    );
  }
}
