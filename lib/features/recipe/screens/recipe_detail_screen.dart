import 'dart:io';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/format.dart';
import '../../../core/theme.dart';
import '../../../features/profile/models/user_profile.dart';
import '../../../models/ingredient.dart';
import '../../../models/recipe.dart';
import '../../../models/review.dart';
import '../../../services/firebase_service.dart';
import '../../../services/gemini_recipe_service.dart';
import '../../../services/pantry_service.dart';
import '../../../services/ingredient_match_service.dart';
import '../../../widgets/nutrition_summary_bar.dart';
import '../widgets/community_review.dart';
import '../../../navigation/widgets/potluck_nav_bar.dart';

// ================= RESTOCK SELECTION DIALOG =================
class _RestockSelectionDialog extends StatefulWidget {
  final List<String> recipeIngredients;

  const _RestockSelectionDialog({required this.recipeIngredients});

  @override
  State<_RestockSelectionDialog> createState() =>
      _RestockSelectionDialogState();
}

class _RestockSelectionDialogState extends State<_RestockSelectionDialog> {
  final Set<String> _selectedIngredients = {};

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: kBoneCreame,
      child: Container(
        constraints: const BoxConstraints(maxHeight: 600),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: kDeepForestGreen,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
              ),
              child: Column(
                children: [
                  const Text(
                    'Kitchen Check:',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Lora',
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Need to restock anything?',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ],
              ),
            ),
            // Ingredient list
            Flexible(
              child: Scrollbar(
                thumbVisibility: true,
                thickness: 6,
                radius: const Radius.circular(3),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.recipeIngredients.length,
                  itemBuilder: (context, index) {
                    final ingredient = widget.recipeIngredients[index];
                    final isSelected = _selectedIngredients.contains(
                      ingredient,
                    );

                    return CheckboxListTile(
                      value: isSelected,
                      onChanged: (bool? value) {
                        setState(() {
                          if (value == true) {
                            _selectedIngredients.add(ingredient);
                          } else {
                            _selectedIngredients.remove(ingredient);
                          }
                        });
                      },
                      title: Text(
                        ingredient[0].toUpperCase() + ingredient.substring(1),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                          color: kDeepForestGreen,
                        ),
                      ),
                      activeColor: kDeepForestGreen,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 0,
                      ),
                      dense: true,
                    );
                  },
                ),
              ),
            ),
            // Action buttons
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kBoneCreame,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.of(context).pop(<String>{});
                      },
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: Colors.grey.shade700),
                        backgroundColor: Colors.grey.shade100,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      child: Text(
                        'Skip',
                        style: TextStyle(
                          color: Colors.grey.shade700,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).pop(_selectedIngredients);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kDeepForestGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                      ),
                      child: Text(
                        _selectedIngredients.isEmpty
                            ? 'Done'
                            : 'Add to Restock (${_selectedIngredients.length})',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class RecipeDetailPage extends StatefulWidget {
  final String? recipeId;
  final String recipeTitle;
  final String? imageUrl;
  final List<String> recipeIngredients;
  final int cookTime;
  final double rating;
  final List<String> instructions;
  final Map<String, String> ingredientMeasurements;
  final String? sourceUrl;
  final int defaultServings;
  final UserProfile? userProfile;
  final List<Ingredient> sharedIngredients;
  final Function(List<Ingredient>) onIngredientsUpdated;
  final Function(UserProfile)? onProfileUpdated;
  final List<CommunityReview> reviews;
  final Nutrition? nutrition;
  final Set<String> dismissedRestockIds;
  final Function(CommunityReview)? onAddCommunityReview;

  const RecipeDetailPage({
    super.key,
    required this.recipeId,
    required this.recipeTitle,
    this.imageUrl,
    required this.recipeIngredients,
    required this.cookTime,
    required this.rating,
    required this.instructions,
    required this.ingredientMeasurements,
    this.sourceUrl,
    required this.defaultServings,
    this.userProfile,
    required this.sharedIngredients,
    required this.onIngredientsUpdated,
    this.onProfileUpdated,
    required this.reviews,
    this.nutrition,
    this.dismissedRestockIds = const {},
    this.onAddCommunityReview,
  });

  @override
  State<RecipeDetailPage> createState() => _RecipeDetailPageState();
}

class _RecipeDetailPageState extends State<RecipeDetailPage> {
  late bool _isSaved;
  final GlobalKey _reviewsKey = GlobalKey();
  static const int _initialReviewsToShow = 1;
  // Track which reviews the current user has liked locally
  final Set<String> _likedReviewIds = {};
  // Track which replies the current user has liked locally
  final Set<String> _likedReplyIds = {};
  // Track which reviews' replies are expanded
  final Set<String> _expandedReviewIds = {};
  // Reference to modal's setState for rebuilding when replies are added
  StateSetter? _modalSetState;
  // Serving size selection
  late int _selectedServings;

  // Real instructions fetched via RecipeInstructionService
  List<String> _realInstructions = [];
  bool _isLoadingInstructions = true;
  String? _instructionError;

  // Real ingredients with measurements fetched via RecipeIngredientService
  Map<String, String> _realIngredientMeasurements = {};
  bool _isLoadingIngredients = true;

  // US/Metric toggle for ingredient measurements
  bool _useMetric = false;

  Future<void> _openSourceUrl() async {
    var url = widget.sourceUrl?.trim() ?? '';
    if (url.isEmpty) return;
    if (!url.contains('://')) {
      url = 'https://$url';
    }
    final uri = Uri.tryParse(Uri.encodeFull(url));
    if (uri == null) return;

    try {
      // Try launching directly — skip canLaunchUrl to avoid iOS channel errors
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched && mounted) {
        // Unable to open link
      }
    } catch (e) {
      // Platform channel not ready or other error — show friendly message
      if (!mounted) return;
    }
  }

  @override
  void initState() {
    super.initState();
    _isSaved =
        widget.userProfile != null &&
        widget.recipeId != null &&
        widget.userProfile!.savedRecipeIds.contains(widget.recipeId);
    _selectedServings = widget.defaultServings;
    // Use consolidated service for BOTH measurements and instructions in ONE API call
    _fetchRecipeData();
  }

  /// Fetch both measurements and instructions in a single Gemini API call.
  /// This saves API quota by combining two requests into one.
  Future<void> _fetchRecipeData() async {
    if (widget.recipeId == null) {
      setState(() {
        _isLoadingIngredients = false;
        _isLoadingInstructions = false;
      });
      return;
    }

    try {
      final data = await RecipeDataService.getRecipeData(
        recipeId: widget.recipeId!,
        title: widget.recipeTitle,
        ingredients: _deduplicateIngredients(widget.recipeIngredients),
        existingMeasurements: widget.ingredientMeasurements,
        sourceUrl: widget.sourceUrl,
      );

      if (mounted) {
        setState(() {
          _realIngredientMeasurements = data.measurements;
          _realInstructions = data.instructions;
          _isLoadingIngredients = false;
          _isLoadingInstructions = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _instructionError = e.toString();
          _isLoadingIngredients = false;
          _isLoadingInstructions = false;
        });
      }
    }
  }

  Future<void> _toggleSaveRecipe() async {
    if (widget.userProfile == null || widget.recipeId == null) return;

    setState(() {
      _isSaved = !_isSaved;
    });

    final updatedSavedIds = Set<String>.from(
      widget.userProfile!.savedRecipeIds,
    );

    if (_isSaved) {
      updatedSavedIds.add(widget.recipeId!);
    } else {
      updatedSavedIds.remove(widget.recipeId!);
    }

    final updatedProfile = widget.userProfile!.copyWith(
      savedRecipeIds: updatedSavedIds.toList(),
    );

    widget.onProfileUpdated?.call(updatedProfile);
  }

  Future<void> _onMadeThis() async {
    // Show dialog to let user select which ingredients to restock
    final selectedIngredients = await showDialog<Set<String>>(
      context: context,
      builder: (BuildContext context) {
        return _RestockSelectionDialog(
          recipeIngredients: widget.recipeIngredients,
        );
      },
    );

    // If user cancelled, do nothing
    if (selectedIngredients == null) return;

    // Move selected ingredients to restock (set needsPurchase = true)
    final updatedIngredients = List<Ingredient>.from(widget.sharedIngredients);

    for (final selectedIngredient in selectedIngredients) {
      final selectedLower = selectedIngredient.toLowerCase().trim();

      // Find matching pantry ingredient using fuzzy matching
      for (int i = 0; i < updatedIngredients.length; i++) {
        final pantryNameLower = updatedIngredients[i].name.toLowerCase().trim();

        if (selectedLower == pantryNameLower ||
            selectedLower.contains(pantryNameLower) ||
            pantryNameLower.contains(selectedLower)) {
          // Mark as needs purchase by setting amount to 0 (moves to restock tab)
          updatedIngredients[i] = updatedIngredients[i].copyWith(
            amount: switch (updatedIngredients[i].unitType) {
              UnitType.volume => 0.0,
              UnitType.count => 0,
              UnitType.weight => 0,
            },
          );
          break;
        }
      }
    }

    _onIngredientsUpdate(updatedIngredients, selectedIngredients);
  }

  List<String> _deduplicateIngredients(List<String> list) {
    final seen = <String>{};
    return list.where((s) => seen.add(s.toLowerCase().trim())).toList();
  }

  void _onIngredientsUpdate(
    List<Ingredient> updated,
    Set<String> selectedForRestock,
  ) {
    widget.onIngredientsUpdated(updated);

    // Add recipe to cookedRecipeIds if not already present
    if (widget.userProfile != null && widget.recipeId != null) {
      final cookedIds = List<String>.from(widget.userProfile!.cookedRecipeIds);
      if (!cookedIds.contains(widget.recipeId!)) {
        cookedIds.add(widget.recipeId!);

        final updatedProfile = widget.userProfile!.copyWith(
          cookedRecipeIds: cookedIds,
        );

        widget.onProfileUpdated?.call(updatedProfile);
      }
    }

    // Show success message
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selectedForRestock.isEmpty
                ? 'Recipe marked as cooked!'
                : 'Recipe marked as cooked! ${selectedForRestock.length} item${selectedForRestock.length > 1 ? 's' : ''} moved to restock.',
          ),
          backgroundColor: kDeepForestGreen,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use real AI-extracted instructions, fall back to widget.instructions
    final displayInstructions = _realInstructions.isNotEmpty
        ? _realInstructions
        : (widget.instructions.isNotEmpty ? widget.instructions : <String>[]);
    final sourceUrl = widget.sourceUrl?.trim() ?? '';
    final hasSourceUrl = sourceUrl.isNotEmpty;
    final sourceHost = Uri.tryParse(sourceUrl)?.host ?? '';

    return Scaffold(
      backgroundColor: kBoneCreame,
      appBar: AppBar(
        backgroundColor: kBoneCreame,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: kDeepForestGreen),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.recipeTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: kDeepForestGreen,
            fontFamily: 'Lora',
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (widget.userProfile != null && widget.recipeId != null) ...[
            IconButton(
              icon: const Icon(Icons.ios_share, color: kDeepForestGreen),
              onPressed: () async {
                // Use a standard URL format that Messages will recognize
                final shareText =
                    '${widget.recipeTitle}\n\nView this recipe: https://potluck.app/recipes/${widget.recipeId}';

                // Compute safe origin rect for iPad/Tablet popovers
                Rect shareOrigin = Rect.zero;
                try {
                  final RenderBox? box =
                      context.findRenderObject() as RenderBox?;
                  if (box != null) {
                    shareOrigin = box.localToGlobal(Offset.zero) & box.size;
                  }
                } catch (_) {
                  shareOrigin = Rect.zero;
                }

                try {
                  XFile? xImage;

                  // Get the same image URL that's used in the potluck feed
                  final feedImageUrl =
                      (widget.imageUrl != null && widget.imageUrl!.isNotEmpty)
                      ? widget.imageUrl!
                      : ''; // No fallback - show no image

                  // Try to get image from local file path
                  if (feedImageUrl.startsWith('/')) {
                    final file = File(feedImageUrl);
                    if (await file.exists()) {
                      xImage = XFile(
                        file.path,
                        name: 'recipe_${widget.recipeId}.jpg',
                        mimeType: 'image/jpeg',
                      );
                    }
                  }

                  // Try to download network image (including curated Pexels URLs)
                  if (xImage == null &&
                      feedImageUrl.isNotEmpty &&
                      (feedImageUrl.startsWith('http://') ||
                          feedImageUrl.startsWith('https://'))) {
                    HttpClient? httpClient;
                    try {
                      httpClient = HttpClient();
                      final request = await httpClient.getUrl(
                        Uri.parse(feedImageUrl),
                      );
                      final response = await request.close();
                      if (response.statusCode == 200) {
                        final bytes = await response.fold<List<int>>(<int>[], (
                          prev,
                          el,
                        ) {
                          prev.addAll(el);
                          return prev;
                        });

                        xImage = XFile.fromData(
                          Uint8List.fromList(bytes),
                          name: 'recipe_${widget.recipeId}.jpg',
                          mimeType: 'image/jpeg',
                        );
                      }
                    } finally {
                      httpClient?.close(force: true);
                    }
                  }

                  // Try to share image + text first
                  if (xImage != null) {
                    await Share.shareXFiles(
                      [xImage],
                      subject: widget.recipeTitle,
                      text: shareText,
                      sharePositionOrigin: shareOrigin,
                    );
                  } else {
                    // Fallback: share text only
                    await Share.share(
                      shareText,
                      subject: widget.recipeTitle,
                      sharePositionOrigin: shareOrigin,
                    );
                  }
                } catch (e) {
                  // Final fallback: copy to clipboard
                  try {
                    await Clipboard.setData(ClipboardData(text: shareText));
                  } catch (_) {}
                }
              },
            ),
            IconButton(
              icon: Icon(
                _isSaved ? Icons.favorite : Icons.favorite_outline,
                color: kDeepForestGreen,
              ),
              onPressed: _toggleSaveRecipe,
            ),
          ],
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Recipe Image Hero
            Container(
              height: 280,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: widget.imageUrl != null && widget.imageUrl!.isNotEmpty
                    ? (widget.imageUrl!.startsWith('/')
                          ? Image.file(
                              File(widget.imageUrl!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _buildPlaceholderImage(),
                            )
                          : Image.network(
                              widget.imageUrl!,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) =>
                                  _buildPlaceholderImage(),
                            ))
                    : _buildPlaceholderImage(),
              ),
            ),
            const SizedBox(height: 24),

            // Recipe Title and Meta
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.recipeTitle,
                    style: const TextStyle(
                      fontFamily: 'Lora',
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: kDeepForestGreen,
                      height: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Cook time and rating row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: kDeepForestGreen.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.access_time,
                              size: 16,
                              color: kDeepForestGreen,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              formatCookTime(widget.cookTime),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: kDeepForestGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: kMutedGold.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star, size: 16, color: kMutedGold),
                            const SizedBox(width: 4),
                            Text(
                              widget.rating.toStringAsFixed(1),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: kDeepForestGreen,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Recipe Complete Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _onMadeThis,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kDeepForestGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Mark as Cooked',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),

                  // Ingredients Section
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(255, 248, 243, 234),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: kDeepForestGreen.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.shopping_basket,
                                color: kDeepForestGreen,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Ingredients',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Lora',
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: kDeepForestGreen,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Header row with servings selector and US/Metric switch
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              // Left column: Serving size selector (flex: 3)
                              Expanded(
                                flex: 3,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: kDeepForestGreen.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: kDeepForestGreen.withOpacity(
                                          0.2,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        GestureDetector(
                                          onTap: _selectedServings > 1
                                              ? () {
                                                  setState(() {
                                                    _selectedServings--;
                                                  });
                                                }
                                              : null,
                                          child: Icon(
                                            Icons.remove,
                                            size: 18,
                                            color: _selectedServings > 1
                                                ? kDeepForestGreen
                                                : Colors.grey.shade400,
                                          ),
                                        ),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            '$_selectedServings servings',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: kDeepForestGreen,
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              _selectedServings++;
                                            });
                                          },
                                          child: const Icon(
                                            Icons.add,
                                            size: 18,
                                            color: kDeepForestGreen,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              // Gutter
                              const SizedBox(width: 16),
                              // Right column: US/Metric switch (flex: 2)
                              Expanded(
                                flex: 2,
                                child: Container(
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.grey.shade200,
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: Stack(
                                    children: [
                                      // Sliding selection background
                                      AnimatedPositioned(
                                        duration: const Duration(
                                          milliseconds: 250,
                                        ),
                                        curve: Curves.easeInOut,
                                        left: _useMetric ? null : 0,
                                        right: _useMetric ? 0 : null,
                                        top: 2,
                                        bottom: 2,
                                        width: 60,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: kDeepForestGreen,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                      ),
                                      // US segment
                                      Positioned(
                                        left: 0,
                                        top: 0,
                                        bottom: 0,
                                        width: 60,
                                        child: GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              _useMetric = false;
                                            });
                                          },
                                          child: Center(
                                            child: Text(
                                              'US',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: _useMetric
                                                    ? FontWeight.w500
                                                    : FontWeight.w700,
                                                color: _useMetric
                                                    ? Colors.grey.shade600
                                                    : Colors.white,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      // Metric segment
                                      Positioned(
                                        right: 0,
                                        top: 0,
                                        bottom: 0,
                                        width: 60,
                                        child: GestureDetector(
                                          onTap: () {
                                            setState(() {
                                              _useMetric = true;
                                            });
                                          },
                                          child: Center(
                                            child: Text(
                                              'Metric',
                                              style: TextStyle(
                                                fontSize: 12,
                                                fontWeight: _useMetric
                                                    ? FontWeight.w700
                                                    : FontWeight.w500,
                                                color: _useMetric
                                                    ? Colors.white
                                                    : Colors.grey.shade600,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: widget.recipeIngredients.length,
                          itemBuilder: (context, index) {
                            final ingredient = widget.recipeIngredients[index];

                            // Filter out empty ingredient names
                            if (ingredient.isEmpty) {
                              return const SizedBox.shrink();
                            }

                            final haveIt =
                                IngredientMatchService.isBasicStaple(
                                  ingredient,
                                ) ||
                                widget.sharedIngredients.any((ing) {
                                  final nameMatch =
                                      IngredientMatchService.ingredientMatches(
                                        ingredient,
                                        ing.name,
                                      );
                                  final hasQuantity =
                                      ing.amount != null &&
                                      (ing.unitType == UnitType.volume
                                          ? (ing.amount as double) > 0
                                          : amountAsDouble(ing.amount) > 0);
                                  return nameMatch && hasQuantity;
                                });

                            // Get clean measurement from API and format with fractions
                            // E.g., "1/2 cup", "2 1/3 cups", etc.
                            // Scale by serving size
                            // Prefer Gemini-fetched measurements over Edamam
                            String rawMeasurement;
                            if (_isLoadingIngredients) {
                              rawMeasurement =
                                  widget.ingredientMeasurements[ingredient] ??
                                  '1 serving';
                            } else {
                              // Try exact match first (case-insensitive)
                              final ingredientLower = ingredient
                                  .toLowerCase()
                                  .trim();
                              rawMeasurement =
                                  _realIngredientMeasurements[ingredientLower] ??
                                  // Try partial match if exact match fails
                                  _findPartialMeasurementMatch(
                                    ingredientLower,
                                    _realIngredientMeasurements,
                                  ) ??
                                  // Fall back to Edamam measurements
                                  widget.ingredientMeasurements[ingredient] ??
                                  '1 serving';
                            }
                            String displayMeasurement;
                            final numMatch = RegExp(
                              r'([\d./]+(?:\s+[\d./]+)?)',
                            ).firstMatch(rawMeasurement);
                            if (numMatch != null) {
                              final matchedNum = numMatch.group(1)!.trim();
                              // Parse fraction or mixed number
                              double baseValue;
                              if (matchedNum.contains('/')) {
                                final parts = matchedNum.split(RegExp(r'\s+'));
                                double whole = 0;
                                String fractionPart = matchedNum;
                                if (parts.length == 2) {
                                  whole = double.tryParse(parts[0]) ?? 0;
                                  fractionPart = parts[1];
                                }
                                final fracParts = fractionPart.split('/');
                                if (fracParts.length == 2) {
                                  final num =
                                      double.tryParse(fracParts[0]) ?? 0;
                                  final den =
                                      double.tryParse(fracParts[1]) ?? 1;
                                  baseValue = whole + (den > 0 ? num / den : 0);
                                } else {
                                  baseValue =
                                      double.tryParse(matchedNum) ?? 1.0;
                                }
                              } else {
                                baseValue = double.tryParse(matchedNum) ?? 1.0;
                              }
                              final scaledValue =
                                  baseValue *
                                  _selectedServings /
                                  widget.defaultServings;

                              // Extract unit from raw measurement and abbreviate it
                              // Remove the number part to get just the unit
                              final unitPart = rawMeasurement
                                  .replaceFirst(RegExp(r'[\d./\s]+'), '')
                                  .trim();

                              // Convert to metric if toggle is on
                              double finalValue = scaledValue;
                              String finalUnit = unitPart;
                              if (_useMetric && unitPart.isNotEmpty) {
                                final converted = convertToMetric(
                                  scaledValue,
                                  unitPart,
                                );
                                finalValue = converted.$1;
                                finalUnit = converted.$2;
                              }

                              final abbreviatedUnit = finalUnit.isNotEmpty
                                  ? abbreviateUnit(finalUnit)
                                  : '';

                              // Format the value - use fractions for US, decimals for metric
                              String formattedValue;
                              if (_useMetric) {
                                formattedValue = finalValue >= 10
                                    ? finalValue.round().toString()
                                    : finalValue.toStringAsFixed(
                                        finalValue.truncateToDouble() ==
                                                finalValue
                                            ? 0
                                            : 1,
                                      );
                              } else {
                                formattedValue = decimalToFraction(finalValue);
                              }

                              displayMeasurement = abbreviatedUnit.isNotEmpty
                                  ? '$formattedValue $abbreviatedUnit'
                                  : formattedValue;
                            } else {
                              // No number found — use raw measurement with abbreviation
                              final parts = rawMeasurement.trim().split(
                                RegExp(r'\s+'),
                              );
                              if (parts.length >= 2) {
                                final unitPart = parts.sublist(1).join(' ');
                                final abbreviatedUnit = abbreviateUnit(
                                  unitPart,
                                );
                                displayMeasurement =
                                    '${parts[0]} $abbreviatedUnit';
                              } else {
                                displayMeasurement = rawMeasurement.trim();
                              }
                            }

                            final isLast =
                                index == widget.recipeIngredients.length - 1;

                            return Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      // Left Column: Ingredient Names (flex: 3)
                                      Expanded(
                                        flex: 3,
                                        child: Row(
                                          children: [
                                            Icon(
                                              haveIt
                                                  ? Icons.check_circle
                                                  : Icons.circle_outlined,
                                              color: haveIt
                                                  ? kSageGreen
                                                  : kSoftTerracotta,
                                              size: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                ingredient.capitalize(),
                                                textAlign: TextAlign.left,
                                                style: TextStyle(
                                                  fontSize: 14,
                                                  color: haveIt
                                                      ? kDeepForestGreen
                                                      : kSoftTerracotta,
                                                  fontWeight: haveIt
                                                      ? FontWeight.w500
                                                      : FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      // Gutter
                                      const SizedBox(width: 16),
                                      // Right Column: Measurements (flex: 2)
                                      Expanded(
                                        flex: 2,
                                        child: Text(
                                          displayMeasurement,
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // Divider (except after last item)
                                if (!isLast)
                                  Divider(
                                    height: 1,
                                    color: Colors.grey.shade300,
                                    thickness: 0.5,
                                  ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Instructions Section
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(255, 248, 243, 234),
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.05),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: kMutedGold.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.menu_book,
                                color: kMutedGold,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Text(
                              'How to Make',
                              style: TextStyle(
                                fontFamily: 'Lora',
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: kDeepForestGreen,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        // Show loading spinner while fetching real instructions
                        if (_isLoadingInstructions) ...[
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: kDeepForestGreen,
                                  ),
                                ),
                                SizedBox(width: 12),
                                Text(
                                  'Loading instructions...',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: kSoftSlateGray,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else if (_instructionError != null &&
                            _realInstructions.isEmpty &&
                            widget.instructions.isEmpty) ...[
                          // Error state with retry
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Column(
                              children: [
                                Text(
                                  'Could not load instructions.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: kSoftSlateGray,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                TextButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _isLoadingInstructions = true;
                                      _instructionError = null;
                                    });
                                    _fetchRecipeData();
                                  },
                                  icon: const Icon(Icons.refresh, size: 18),
                                  label: const Text('Retry'),
                                  style: TextButton.styleFrom(
                                    foregroundColor: kDeepForestGreen,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ] else ...[
                          // Show instruction steps
                          ...displayInstructions.asMap().entries.map((entry) {
                            return _buildInstructionStep(
                              entry.key + 1,
                              entry.value,
                            );
                          }),
                        ],
                        // Source link at the bottom of instructions
                        if (hasSourceUrl) ...[
                          const SizedBox(height: 16),
                          Center(
                            child: TextButton.icon(
                              onPressed: _openSourceUrl,
                              icon: Icon(
                                Icons.open_in_new,
                                size: 16,
                                color: kDeepForestGreen.withOpacity(0.7),
                              ),
                              label: Text(
                                'View original on ${sourceHost.isNotEmpty ? sourceHost : "source site"}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: kDeepForestGreen.withOpacity(0.7),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),
                  // Canonical NutritionSummaryBar relocated here (below instructions)
                  if (widget.nutrition != null) ...[
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: const Color.fromARGB(255, 248, 243, 234),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.05),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: kMutedGold.withOpacity(0.2),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(
                                  Icons.local_dining,
                                  color: kMutedGold,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Text(
                                'Nutrition Facts',
                                style: TextStyle(
                                  fontFamily: 'Lora',
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: kDeepForestGreen,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          NutritionSummaryBar(
                            nutrition: widget.nutrition!,
                            servingMultiplier:
                                _selectedServings / widget.defaultServings,
                          ),
                          const SizedBox(height: 12),
                          ExpansionTile(
                            title: const Text(
                              'Additional Nutritional Info',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                                color: kDeepForestGreen,
                              ),
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                                child: CompactNutritionDetails(
                                  nutrition: widget.nutrition!,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Reviews (always visible)
                  Container(
                    key: _reviewsKey,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color.fromARGB(255, 248, 243, 234),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: kSageGreen.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.rate_review,
                                color: kSageGreen,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Text(
                              'Reviews',
                              style: TextStyle(
                                fontFamily: 'Lora',
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: kDeepForestGreen,
                              ),
                            ),
                          ],
                        ),

                        // Community images (if any)
                        if (widget.reviews.any(
                          (r) => r.imageUrl != null && r.imageUrl!.isNotEmpty,
                        )) ...[
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 100,
                            child: ListView.builder(
                              scrollDirection: Axis.horizontal,
                              itemCount: widget.reviews
                                  .where(
                                    (r) =>
                                        r.imageUrl != null &&
                                        r.imageUrl!.isNotEmpty,
                                  )
                                  .length,
                              itemBuilder: (context, index) {
                                final review = widget.reviews
                                    .where(
                                      (r) =>
                                          r.imageUrl != null &&
                                          r.imageUrl!.isNotEmpty,
                                    )
                                    .toList()[index];
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8.0),
                                  child: _buildCommunityDishThumbnail(review),
                                );
                              },
                            ),
                          ),
                        ],

                        const SizedBox(height: 8),
                        // Review cards or empty state
                        if (widget.reviews.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            child: Center(
                              child: Text(
                                'No reviews yet. Be the first to share!',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: kSoftSlateGray,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                          )
                        else ...[
                          // Use SIMPLE review cards here (no Reply button)
                          // Reply functionality is ONLY available in Show All modal
                          ..._buildSimpleReviewCards(),

                          // Show All opens bottom drawer (short underline centered)
                          const SizedBox(height: 12),
                          if (widget.reviews.length > _initialReviewsToShow)
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: _openReviewsDrawer,
                                  style: TextButton.styleFrom(
                                    foregroundColor: kDeepForestGreen,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                  ),
                                  child: const Text('Show All'),
                                ),
                                Center(
                                  child: Container(
                                    margin: const EdgeInsets.only(top: 2),
                                    width: 64,
                                    height: 2,
                                    decoration: BoxDecoration(
                                      color: kDeepForestGreen,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],

                        const SizedBox(height: 16),
                        // Write a Review button (always visible) - filled with white text
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: _openReviewModal,
                            icon: const Icon(Icons.edit, size: 18),
                            label: const Text('Write a Review'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kDeepForestGreen,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 100), // Bottom padding for nav bar
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Builder(
        builder: (context) {
          final shoppingListCount = widget.sharedIngredients
              .where(
                (ing) =>
                    ing.needsPurchase &&
                    !widget.dismissedRestockIds.contains(ing.id),
              )
              .length;

          return SizedBox(
            height: 80, // Fixed height to match main navigation
            child: PotluckNavigationBar(
              currentIndex: 1,
              onTap: (index) {
                // Close detail and return to root so main navigation becomes visible.
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              shoppingListCount: shoppingListCount,
            ),
          );
        },
      ),
    );
  }

  /// Find a measurement match for an ingredient using partial/fuzzy matching
  String? _findPartialMeasurementMatch(
    String ingredientLower,
    Map<String, String> measurements,
  ) {
    // Try to find a key that contains the ingredient name or vice versa
    for (final entry in measurements.entries) {
      final key = entry.key.toLowerCase().trim();

      // Exact match
      if (key == ingredientLower) {
        return entry.value;
      }

      // Partial match - ingredient contains key or key contains ingredient
      if (ingredientLower.contains(key) || key.contains(ingredientLower)) {
        return entry.value;
      }

      // Word-based matching - check if any significant words match
      final ingredientWords = ingredientLower.split(RegExp(r'\s+'));
      final keyWords = key.split(RegExp(r'\s+'));

      for (final iWord in ingredientWords) {
        if (iWord.length < 3) continue; // Skip short words
        for (final kWord in keyWords) {
          if (kWord.length < 3) continue;
          if (iWord == kWord ||
              iWord.contains(kWord) ||
              kWord.contains(iWord)) {
            return entry.value;
          }
        }
      }
    }

    return null;
  }

  Widget _buildPlaceholderImage() {
    return Container(
      color: kBoneCreame,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.restaurant,
              size: 60,
              color: kDeepForestGreen.withOpacity(0.3),
            ),
            const SizedBox(height: 8),
            Text(
              'Delicious awaits!',
              style: TextStyle(
                color: kDeepForestGreen.withOpacity(0.5),
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstructionStep(int stepNumber, String instruction) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: kDeepForestGreen,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: Text(
                '$stepNumber',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              instruction,
              style: const TextStyle(
                fontSize: 15,
                color: kSoftSlateGray,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityDishThumbnail(CommunityReview review) {
    return GestureDetector(
      onTap: () => _showFullScreenImage(review),
      child: Container(
        width: 120,
        margin: const EdgeInsets.only(right: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              Image.file(
                File(review.imageUrl!),
                fit: BoxFit.cover,
                width: 120,
                height: 120,
                errorBuilder: (context, error, stackTrace) => Container(
                  width: 120,
                  height: 120,
                  color: Colors.grey.shade300,
                  child: const Icon(
                    Icons.image_not_supported,
                    color: Colors.grey,
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: CircleAvatar(
                  radius: 14,
                  backgroundColor: Colors.white,
                  child: Text(
                    review.userName.isNotEmpty
                        ? review.userName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                      color: kDeepForestGreen,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showFullScreenImage(CommunityReview review) {
    final imageReviews = widget.reviews
        .where((r) => r.imageUrl != null && r.imageUrl!.isNotEmpty)
        .toList();
    final initialIndex = imageReviews.indexWhere((r) => r.id == review.id);
    final pageController = PageController(initialPage: initialIndex);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        insetPadding: EdgeInsets.zero,
        backgroundColor: Colors.black,
        child: PageView.builder(
          controller: pageController,
          itemCount: imageReviews.length,
          itemBuilder: (context, pageIndex) {
            final currentReview = imageReviews[pageIndex];
            return Stack(
              children: [
                Center(
                  child: Image.file(
                    File(currentReview.imageUrl!),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.image_not_supported,
                      color: Colors.white,
                      size: 50,
                    ),
                  ),
                ),
                Positioned(
                  top: 40,
                  right: 20,
                  child: IconButton(
                    icon: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.8),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              currentReview.userName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            Row(
                              children: List.generate(5, (index) {
                                return Icon(
                                  index < currentReview.rating
                                      ? Icons.star
                                      : Icons.star_border,
                                  size: 16,
                                  color: kMutedGold,
                                );
                              }),
                            ),
                          ],
                        ),
                        if (currentReview.comment.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            currentReview.comment,
                            style: const TextStyle(
                              fontSize: 14,
                              color: Colors.white70,
                              height: 1.4,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          _formatDate(currentReview.createdDate),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Builds SIMPLE review cards for main detail page (NO reply functionality)
  /// This is used in the main RecipeDetailPage view before clicking "Show All"
  List<Widget> _buildSimpleReviewCards() {
    // Sort reviews by likes (highest first)
    final sortedReviews = List<CommunityReview>.from(widget.reviews)
      ..sort((a, b) => b.likes.compareTo(a.likes));

    // Show only top N reviews
    final reviewsToShow = sortedReviews.take(_initialReviewsToShow).toList();

    return reviewsToShow
        .map((review) => _buildSimpleReviewCard(review))
        .toList();
  }

  /// Builds SIMPLE review card - comment only, NO Reply button, NO reply counts
  /// Used in the main detail page view (before clicking Show All)
  Widget _buildSimpleReviewCard(CommunityReview review) {
    const double avatarSize = 40.0;
    final parts = review.userName.split(' ');
    String initials = '';
    if (parts.isNotEmpty) {
      initials = parts
          .where((p) => p.isNotEmpty)
          .map((p) => p[0].toUpperCase())
          .take(2)
          .join();
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color.fromARGB(255, 248, 243, 234),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Avatar
          Container(
            width: avatarSize,
            height: avatarSize,
            decoration: BoxDecoration(
              color: kSageGreen.withOpacity(0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initials.isNotEmpty ? initials : '?',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: kDeepForestGreen,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Content
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Name and rating row
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        review.userName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: kDeepForestGreen,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Star rating
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(5, (index) {
                        return Icon(
                          index < review.rating
                              ? Icons.star
                              : Icons.star_border,
                          size: 12,
                          color: kMutedGold,
                        );
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                // Comment text only - NO reply info
                Text(
                  review.comment,
                  style: const TextStyle(
                    fontSize: 14,
                    color: kSoftSlateGray,
                    height: 1.4,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          // Like count + Heart at top-right
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${review.likes}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(width: 6),
              GestureDetector(
                onTap: () {
                  setState(() {
                    final liked = _likedReviewIds.contains(review.id);
                    final newLikes = liked
                        ? review.likes - 1
                        : review.likes + 1;
                    if (liked) {
                      _likedReviewIds.remove(review.id);
                    } else {
                      _likedReviewIds.add(review.id);
                    }

                    final index = widget.reviews.indexWhere(
                      (r) => r.id == review.id,
                    );
                    if (index != -1) {
                      widget.reviews[index] = CommunityReview(
                        id: review.id,
                        recipeId: review.recipeId,
                        userName: review.userName,
                        userAvatarUrl: review.userAvatarUrl,
                        rating: review.rating,
                        comment: review.comment,
                        imageUrl: review.imageUrl,
                        createdDate: review.createdDate,
                        likes: newLikes,
                        replies: review.replies,
                      );
                    }
                  });
                },
                child: Icon(
                  _likedReviewIds.contains(review.id)
                      ? Icons.favorite
                      : Icons.favorite_border,
                  size: 16,
                  color: _likedReviewIds.contains(review.id)
                      ? Colors.red
                      : Colors.grey.shade500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Renders FULL review card with Reply button, Show/Hide toggle, and replies.
  /// ONLY used in Show All modal (_openReviewsDrawer).
  Widget _buildReviewCard(CommunityReview review) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color.fromARGB(255, 248, 243, 234),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header: avatar (initials) + name and rating
              Builder(
                builder: (context) {
                  const double avatarSize = 40.0;
                  final parts = review.userName.split(' ');
                  String initials = '';
                  if (parts.isNotEmpty) {
                    initials = parts
                        .where((p) => p.isNotEmpty)
                        .map((p) => p[0].toUpperCase())
                        .take(2)
                        .join();
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: avatarSize,
                        height: avatarSize,
                        decoration: BoxDecoration(
                          color: kSageGreen.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: Text(
                            initials.isNotEmpty ? initials : '?',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: kDeepForestGreen,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  fit: FlexFit.loose,
                                  child: Text(
                                    review.userName,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: kDeepForestGreen,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _formatDate(review.createdDate),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: kCharcoal,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: List.generate(5, (index) {
                                return Icon(
                                  index < review.rating
                                      ? Icons.star
                                      : Icons.star_border,
                                  size: 16,
                                  color: kMutedGold,
                                );
                              }),
                            ),
                          ],
                        ),
                      ),

                      // Like count + Heart at top-right
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${review.likes}',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () {
                              final liked = _likedReviewIds.contains(review.id);
                              final newLikes = liked
                                  ? review.likes - 1
                                  : review.likes + 1;
                              if (liked) {
                                _likedReviewIds.remove(review.id);
                              } else {
                                _likedReviewIds.add(review.id);
                              }

                              final index = widget.reviews.indexWhere(
                                (r) => r.id == review.id,
                              );
                              if (index != -1) {
                                widget.reviews[index] = CommunityReview(
                                  id: review.id,
                                  recipeId: review.recipeId,
                                  userName: review.userName,
                                  userAvatarUrl: review.userAvatarUrl,
                                  rating: review.rating,
                                  comment: review.comment,
                                  imageUrl: review.imageUrl,
                                  createdDate: review.createdDate,
                                  likes: newLikes,
                                  replies: review.replies,
                                );
                              }

                              // Update both modal and main page state
                              if (_modalSetState != null) {
                                _modalSetState!(() {});
                              }
                              setState(() {});
                            },
                            child: Icon(
                              _likedReviewIds.contains(review.id)
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: 18,
                              color: _likedReviewIds.contains(review.id)
                                  ? Colors.red
                                  : Colors.grey.shade500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: 12),

              // Comment body aligned with start of username
              Padding(
                padding: const EdgeInsets.only(left: 52.0),
                child: Text(
                  review.comment,
                  style: const TextStyle(
                    fontSize: 15,
                    color: kSoftSlateGray,
                    height: 1.6,
                  ),
                ),
              ),

              const SizedBox(height: 8),

              // Reply button (subtle) aligned with comment; toggle shown on next indented line
              Padding(
                padding: const EdgeInsets.only(left: 52.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => _showReplyInput(review),
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            minimumSize: const Size(0, 0),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Reply',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (review.replies.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.only(left: 12.0),
                        child: GestureDetector(
                          onTap: () {
                            // Use modal setState to update the toggle in the modal
                            if (_modalSetState != null) {
                              _modalSetState!(() {
                                if (_expandedReviewIds.contains(review.id)) {
                                  _expandedReviewIds.remove(review.id);
                                } else {
                                  _expandedReviewIds.add(review.id);
                                }
                              });
                            }
                          },
                          child: Text(
                            _expandedReviewIds.contains(review.id)
                                ? 'Hide ${review.replies.length} ${review.replies.length == 1 ? 'reply' : 'replies'}'
                                : 'Show ${review.replies.length} ${review.replies.length == 1 ? 'reply' : 'replies'}',
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade600,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              // Display replies (only when expanded)
              if (_expandedReviewIds.contains(review.id) &&
                  review.replies.isNotEmpty) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: 52.0),
                  child: Builder(
                    builder: (context) {
                      // Get fresh review data to ensure we have latest replies
                      final freshReview = widget.reviews.firstWhere(
                        (r) => r.id == review.id,
                        orElse: () => review,
                      );
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: freshReview.replies.map((reply) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.grey.shade50,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      reply.userName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        color: kDeepForestGreen,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatDate(reply.createdDate),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey.shade600,
                                      ),
                                    ),
                                    const Spacer(),
                                    // Like count and heart for replies
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${reply.likes}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () {
                                            final liked = _likedReplyIds
                                                .contains(reply.id);
                                            final newLikes = liked
                                                ? reply.likes - 1
                                                : reply.likes + 1;

                                            // Update tracking
                                            if (liked) {
                                              _likedReplyIds.remove(reply.id);
                                            } else {
                                              _likedReplyIds.add(reply.id);
                                            }

                                            // Update the reply in the review
                                            final reviewIndex = widget.reviews
                                                .indexWhere(
                                                  (r) => r.id == review.id,
                                                );
                                            if (reviewIndex != -1) {
                                              final replyIndex = widget
                                                  .reviews[reviewIndex]
                                                  .replies
                                                  .indexWhere(
                                                    (rep) => rep.id == reply.id,
                                                  );
                                              if (replyIndex != -1) {
                                                final updatedReplies =
                                                    List<ReviewReply>.from(
                                                      widget
                                                          .reviews[reviewIndex]
                                                          .replies,
                                                    );
                                                updatedReplies[replyIndex] =
                                                    ReviewReply(
                                                      id: reply.id,
                                                      userName: reply.userName,
                                                      comment: reply.comment,
                                                      createdDate:
                                                          reply.createdDate,
                                                      likes: newLikes,
                                                    );
                                                widget.reviews[reviewIndex] =
                                                    CommunityReview(
                                                      id: review.id,
                                                      recipeId: review.recipeId,
                                                      userName: review.userName,
                                                      userAvatarUrl:
                                                          review.userAvatarUrl,
                                                      rating: review.rating,
                                                      comment: review.comment,
                                                      imageUrl: review.imageUrl,
                                                      createdDate:
                                                          review.createdDate,
                                                      likes: review.likes,
                                                      replies: updatedReplies,
                                                    );
                                              }
                                            }

                                            // Update both modal and main page state
                                            if (_modalSetState != null) {
                                              _modalSetState!(() {});
                                            }
                                            setState(() {});
                                          },
                                          child: Icon(
                                            _likedReplyIds.contains(reply.id)
                                                ? Icons.favorite
                                                : Icons.favorite_border,
                                            size: 14,
                                            color:
                                                _likedReplyIds.contains(
                                                  reply.id,
                                                )
                                                ? Colors.red
                                                : Colors.grey.shade500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  reply.comment,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    color: kSoftSlateGray,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                ),
              ],

              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();
    final difference = now.difference(date);
    final minutes = difference.inMinutes;
    if (minutes < 60) {
      final m = minutes <= 0 ? 0 : minutes;
      return '${m}m';
    }

    final hours = difference.inHours;
    if (hours < 24) {
      return '${hours}h';
    }

    final days = difference.inDays;
    if (days < 7) {
      return '${days}d';
    }

    final weeks = (days / 7).floor();
    return '${weeks}w';
  }

  // Review survey is shown in a modal via _openReviewModal

  void _submitReviewOnly({
    required int rating,
    required String comment,
    File? imageFile,
  }) {
    // Create and add community review (no ingredient deduction)
    if (widget.recipeId != null) {
      final review = CommunityReview(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        recipeId: widget.recipeId!,
        userName: widget.userProfile?.userName ?? 'Anonymous',
        userAvatarUrl: widget.userProfile?.avatarUrl,
        rating: rating,
        comment: comment,
        imageUrl: imageFile?.path,
        createdDate: DateTime.now(),
        likes: Random().nextInt(20),
      );

      // Add review to local state for immediate display
      setState(() {
        widget.reviews.insert(0, review);
      });

      // Also notify parent to update global list
      widget.onAddCommunityReview?.call(review);
    }

    // Survey is shown in a modal; no inline flag to update
  }

  void _openReviewsDrawer() {
    // Keep replies collapsed by default (user clicks Show to expand)
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      enableDrag: true,
      isDismissible: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            // Capture the setModalState so we can use it from _addReplyToReview
            _modalSetState = setModalState;

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.80,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              builder: (context, scrollController) {
                // Sort reviews by likes (most liked first)
                final sortedReviews = List<CommunityReview>.from(widget.reviews)
                  ..sort((a, b) => b.likes.compareTo(a.likes));

                return Container(
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  child: Column(
                    children: [
                      // Grabber bar at the top center
                      Padding(
                        padding: const EdgeInsets.only(top: 10.0, bottom: 12.0),
                        child: Center(
                          child: Container(
                            width: 40,
                            height: 5,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade300,
                              borderRadius: BorderRadius.circular(2.5),
                            ),
                          ),
                        ),
                      ),

                      // Header: title and close button
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Reviews',
                              style: TextStyle(
                                fontFamily: 'Lora',
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: kDeepForestGreen,
                              ),
                            ),
                            // Close X button in top-right
                            IconButton(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(
                                Icons.close,
                                color: kDeepForestGreen,
                                size: 24,
                              ),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                            ),
                          ],
                        ),
                      ),

                      const Divider(height: 1, thickness: 1),

                      // Scrollable reviews list
                      Expanded(
                        child: ListView.builder(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                          itemCount: sortedReviews.length,
                          itemBuilder: (context, index) {
                            final review = sortedReviews[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: _buildReviewCard(review),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    ).whenComplete(() {
      // Collapse replies that belong to this recipe's reviews when the drawer closes
      setState(() {
        for (var r in widget.reviews) {
          _expandedReviewIds.remove(r.id);
        }
      });
      // Clear modal state reference
      _modalSetState = null;
    });
  }

  void _showReplyInput(CommunityReview review) {
    final TextEditingController replyController = TextEditingController();

    // Ensure replies are visible when replying
    setState(() {
      _expandedReviewIds.add(review.id);
    });

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
          left: 20,
          right: 20,
          top: 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Reply to ${review.userName}',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: kDeepForestGreen,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: replyController,
              maxLines: 3,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Write your reply...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                filled: true,
                fillColor: kBoneCreame.withOpacity(0.5),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  var replyText = replyController.text.trim();
                  if (replyText.isNotEmpty) {
                    // Ensure first character is capitalized
                    if (replyText.length == 1) {
                      replyText = replyText.toUpperCase();
                    } else {
                      replyText =
                          replyText[0].toUpperCase() + replyText.substring(1);
                    }
                    _addReplyToReview(review, replyText);
                    Navigator.pop(context);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: kDeepForestGreen,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'Post Reply',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _addReplyToReview(CommunityReview review, String replyText) {
    final newReply = ReviewReply(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      userName: widget.userProfile?.userName ?? 'Anonymous',
      comment: replyText,
      createdDate: DateTime.now(),
    );

    // Update page state
    setState(() {
      final index = widget.reviews.indexWhere((r) => r.id == review.id);
      if (index != -1) {
        final updatedReplies = [...widget.reviews[index].replies, newReply];
        widget.reviews[index] = CommunityReview(
          id: review.id,
          recipeId: review.recipeId,
          userName: review.userName,
          userAvatarUrl: review.userAvatarUrl,
          rating: review.rating,
          comment: review.comment,
          imageUrl: review.imageUrl,
          createdDate: review.createdDate,
          likes: review.likes,
          replies: updatedReplies,
        );
        // Keep the replies expanded when a new reply is added
        _expandedReviewIds.add(review.id);
      }
    });

    // Also trigger modal rebuild to show new reply immediately
    if (_modalSetState != null) {
      _modalSetState!(() {
        // Modal state setter - forces modal to rebuild with new reply visible
      });
    }

    // Reply input modal is closed by the button's onPressed handler
    // Do NOT pop again here - that would close the reviews modal
  }

  void _openReviewModal() {
    final picker = ImagePicker();

    showGeneralDialog(
      context: context,
      barrierLabel: 'Write a review',
      barrierDismissible: true,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, animation, secondaryAnimation) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: FractionallySizedBox(
            heightFactor: 0.72,
            widthFactor: 1.0,
            child: Material(
              color: Colors.transparent,
              child: Container(
                margin: const EdgeInsets.all(0),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                    child: _ReviewSurveyContent(
                      picker: picker,
                      onSubmit: (rating, comment, imageFile) {
                        _submitReviewOnly(
                          rating: rating,
                          comment: comment,
                          imageFile: imageFile,
                        );
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, anim, secAnim, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          child: child,
        );
      },
    );
  }
}

// Separate stateful widget for review survey to properly manage state
class _ReviewSurveyContent extends StatefulWidget {
  final Function(int rating, String comment, File? imageFile) onSubmit;
  final ImagePicker picker;

  const _ReviewSurveyContent({required this.onSubmit, required this.picker});

  @override
  State<_ReviewSurveyContent> createState() => _ReviewSurveyContentState();
}

class _ReviewSurveyContentState extends State<_ReviewSurveyContent> {
  int _rating = 0;
  File? _selectedImage;
  final TextEditingController _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Share Your Experience',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: kDeepForestGreen,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (index) {
            final isSelected = index < _rating;
            return IconButton(
              icon: Icon(
                isSelected ? Icons.star : Icons.star_border,
                color: kMutedGold,
                size: 28,
              ),
              onPressed: () {
                setState(() {
                  _rating = index + 1;
                });
              },
            );
          }),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _commentController,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: 'How did it turn out? Any tips?',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            filled: true,
            fillColor: kBoneCreame.withOpacity(0.5),
          ),
        ),
        const SizedBox(height: 12),
        GestureDetector(
          onTap: () async {
            final source = await showDialog<ImageSource>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Choose Image Source'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, ImageSource.camera),
                    child: const Text('Camera'),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.pop(context, ImageSource.gallery),
                    child: const Text('Gallery'),
                  ),
                ],
              ),
            );
            if (source != null) {
              try {
                final pickedFile = await widget.picker.pickImage(
                  source: source,
                );
                if (pickedFile != null) {
                  setState(() {
                    _selectedImage = File(pickedFile.path);
                  });
                }
              } catch (e) {
                // Image picking error - silently handle
              }
            }
          },
          child: Container(
            height: 80,
            width: double.infinity,
            decoration: BoxDecoration(
              color: kBoneCreame,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kMutedGold, width: 2),
            ),
            child: _selectedImage != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(
                      _selectedImage!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
                  )
                : const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.camera_alt, size: 24, color: kMutedGold),
                        SizedBox(height: 4),
                        Text(
                          'Tap to add photo',
                          style: TextStyle(
                            color: kMutedGold,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () {
              var comment = _commentController.text.trim();
              if (comment.isNotEmpty) {
                if (comment.length == 1) {
                  comment = comment.toUpperCase();
                } else {
                  comment = comment[0].toUpperCase() + comment.substring(1);
                }
              }
              widget.onSubmit(_rating, comment, _selectedImage);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: kDeepForestGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Share Review',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ],
    );
  }
}
