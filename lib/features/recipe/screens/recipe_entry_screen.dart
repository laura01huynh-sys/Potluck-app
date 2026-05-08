import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/constants.dart';
import '../../../core/format.dart';
import '../../../models/ingredient.dart';
import '../../../models/recipe.dart';
import 'recipe_feed_screen.dart';

// ================= RECIPE ENTRY SCREEN =================
class RecipeEntryScreen extends StatefulWidget {
  final List<Ingredient> pantryIngredients;
  final Recipe? existingRecipe;
  const RecipeEntryScreen({
    super.key,
    required this.pantryIngredients,
    this.existingRecipe,
  });

  @override
  State<RecipeEntryScreen> createState() => _RecipeEntryScreenState();
}

class _RecipeEntryScreenState extends State<RecipeEntryScreen> {
  final ImagePicker _picker = ImagePicker();
  File? _recipeImage;
  String recipeTitle = '';
  final TextEditingController _titleController = TextEditingController();
  List<Map<String, String>> ingredients = [
    {'name': '', 'amount': ''},
  ];
  List<String> instructions = [''];

  final _ingredientNameControllers = <TextEditingController>[];
  final _ingredientAmountControllers = <TextEditingController>[];
  final _instructionControllers = <TextEditingController>[];

  @override
  void initState() {
    super.initState();
    if (widget.existingRecipe != null) {
      _titleController.text = widget.existingRecipe!.title;
      ingredients = widget.existingRecipe!.ingredients
          .map((ing) => {'name': ing, 'amount': ''})
          .toList();
      instructions = ['']; // Keep simple for now
    }
    _syncControllers();
  }

  void _syncControllers() {
    // Ingredients
    while (_ingredientNameControllers.length < ingredients.length) {
      _ingredientNameControllers.add(
        TextEditingController(
          text: ingredients[_ingredientNameControllers.length]['name'],
        ),
      );
      _ingredientAmountControllers.add(
        TextEditingController(
          text: ingredients[_ingredientAmountControllers.length]['amount'],
        ),
      );
    }
    while (_ingredientNameControllers.length > ingredients.length) {
      _ingredientNameControllers.removeLast().dispose();
      _ingredientAmountControllers.removeLast().dispose();
    }
    // Instructions
    while (_instructionControllers.length < instructions.length) {
      _instructionControllers.add(
        TextEditingController(
          text: instructions[_instructionControllers.length],
        ),
      );
    }
    while (_instructionControllers.length > instructions.length) {
      _instructionControllers.removeLast().dispose();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    for (var c in _ingredientNameControllers) {
      c.dispose();
    }
    for (var c in _ingredientAmountControllers) {
      c.dispose();
    }
    for (var c in _instructionControllers) {
      c.dispose();
    }
    super.dispose();
  }

  Set<String> get pantryNames => widget.pantryIngredients
      .where(
        (ing) => (ing.unitType == UnitType.volume
            ? amountAsDouble(ing.amount) > 0
            : amountAsDouble(ing.amount) > 0),
      )
      .map((ing) => ing.name.toLowerCase())
      .toSet();

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(source: source);
      if (image != null) {
        setState(() {
          _recipeImage = File(image.path);
        });
      }
    } catch (e) {
      // Image picking error - silently handle
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncControllers();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existingRecipe != null ? 'Edit Recipe' : 'Create Recipe',
        ),
        backgroundColor: kBoneCreame,
        foregroundColor: kDeepForestGreen,
        elevation: 0,
      ),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Recipe Title Field
            TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'Recipe Title',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: kDeepForestGreen,
              ),
              onChanged: (val) {
                setState(() {
                  recipeTitle = val;
                });
              },
            ),
            const SizedBox(height: 24),
            // Recipe Image Section
            GestureDetector(
              onTap: () => _showImagePickerModal(),
              child: Container(
                width: double.infinity,
                height: 200,
                decoration: BoxDecoration(
                  color: kBoneCreame,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kMutedGold, width: 2),
                ),
                child: _recipeImage != null
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.file(_recipeImage!, fit: BoxFit.cover),
                      )
                    : Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.camera_alt, size: 48, color: kMutedGold),
                            const SizedBox(height: 12),
                            const Text(
                              'Tap to add recipe photo',
                              style: TextStyle(
                                color: kMutedGold,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 32),
            // Ingredients Section
            const Text(
              'INGREDIENTS',
              style: TextStyle(
                color: kMutedGold,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                fontSize: 13,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ...ingredients.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final ing = entry.value;
                    final inPantry = pantryNames.contains(
                      ing['name']!.toLowerCase(),
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 120,
                                  child: TextField(
                                    controller: _ingredientNameControllers[idx],
                                    decoration: const InputDecoration(
                                      hintText: 'Ingredient',
                                      border: InputBorder.none,
                                    ),
                                    textCapitalization:
                                        TextCapitalization.words,
                                    style: const TextStyle(
                                      color: kDeepForestGreen,
                                      fontFamily: 'Playfair Display',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                    onChanged: (val) {
                                      setState(() {
                                        ingredients[idx]['name'] = val;
                                      });
                                    },
                                  ),
                                ),
                                if (inPantry && ing['name']!.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: kSageGreen.withOpacity(0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'In Pantry',
                                      style: TextStyle(
                                        color: kSageGreen,
                                        fontFamily: 'Inter',
                                        fontWeight: FontWeight.w600,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 80,
                            child: TextField(
                              controller: _ingredientAmountControllers[idx],
                              decoration: const InputDecoration(
                                hintText: 'Amount',
                                border: InputBorder.none,
                              ),
                              style: const TextStyle(
                                color: kMutedGold,
                                fontFamily: 'Inter',
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                              onChanged: (val) {
                                setState(() {
                                  ingredients[idx]['amount'] = val;
                                });
                              },
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: kSoftTerracotta,
                            ),
                            onPressed: ingredients.length > 1
                                ? () {
                                    setState(() {
                                      ingredients.removeAt(idx);
                                    });
                                  }
                                : null,
                          ),
                        ],
                      ),
                    );
                  }),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        ingredients.add({'name': '', 'amount': ''});
                      });
                    },
                    icon: const Icon(Icons.add, color: kSageGreen),
                    label: const Text(
                      'Add Ingredient',
                      style: TextStyle(color: kSageGreen),
                    ),
                  ),
                  const SizedBox(height: 32),
                  const Text(
                    'HOW TO MAKE',
                    style: TextStyle(
                      color: kMutedGold,
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      letterSpacing: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...instructions.asMap().entries.map((entry) {
                    final idx = entry.key;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 18),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${idx + 1}. ',
                            style: const TextStyle(
                              color: kDeepForestGreen,
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _instructionControllers[idx],
                              maxLines: null,
                              decoration: const InputDecoration(
                                hintText: 'Step',
                                border: InputBorder.none,
                              ),
                              textCapitalization: TextCapitalization.sentences,
                              style: const TextStyle(
                                color: kDeepForestGreen,
                                fontFamily: 'Inter',
                                fontSize: 15,
                                height: 1.5,
                              ),
                              onChanged: (val) {
                                setState(() {
                                  instructions[idx] = val;
                                });
                              },
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              color: kSoftTerracotta,
                            ),
                            onPressed: instructions.length > 1
                                ? () {
                                    setState(() {
                                      instructions.removeAt(idx);
                                    });
                                  }
                                : null,
                          ),
                        ],
                      ),
                    );
                  }),
                  TextButton.icon(
                    onPressed: () {
                      setState(() {
                        instructions.add('');
                      });
                    },
                    icon: const Icon(Icons.add, color: kSageGreen),
                    label: const Text(
                      'Add Step',
                      style: TextStyle(color: kSageGreen),
                    ),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        // Validate form
                        if (_titleController.text.trim().isEmpty) {
                          return;
                        }

                        // Create Recipe object from form data
                        final ingredientNames = _ingredientNameControllers
                            .map((c) => c.text.trim())
                            .where((name) => name.isNotEmpty)
                            .toList();

                        if (ingredientNames.isEmpty) {
                          return;
                        }

                        if (widget.existingRecipe != null) {
                          // Update existing recipe
                          final index = RecipeFeedScreenState.userRecipes
                              .indexWhere(
                                (r) => r['id'] == widget.existingRecipe!.id,
                              );
                          if (index != -1) {
                            RecipeFeedScreenState.userRecipes[index] = {
                              'id': widget.existingRecipe!.id,
                              'title': _titleController.text.trim(),
                              'ingredients': ingredientNames,
                              'cookTime':
                                  widget.existingRecipe!.cookTimeMinutes,
                              'rating': widget.existingRecipe!.rating,
                              'reviews': widget.existingRecipe!.reviewCount,
                              'imageUrl': widget.existingRecipe!.imageUrl,
                              'aspectRatio': widget.existingRecipe!.aspectRatio,
                              'authorName': widget.existingRecipe!.authorName,
                            };
                          }
                          Navigator.pop(context);
                        } else {
                          // Create new recipe
                          final newRecipe = Recipe(
                            id: DateTime.now().millisecondsSinceEpoch
                                .toString(),
                            title: _titleController.text.trim(),
                            imageUrl: '',
                            ingredients: ingredientNames,
                            ingredientTags: {},
                            cookTimeMinutes: 30,
                            rating: 5.0,
                            reviewCount: 0,
                            createdDate: DateTime.now(),
                            isSaved: false,
                          );
                          Navigator.pop(context, newRecipe);
                        }
                      },
                      child: Text(
                        widget.existingRecipe != null
                            ? 'UPDATE RECIPE'
                            : 'BRING TO POTLUCK',
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showImagePickerModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Choose Recipe Photo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: kCharcoal,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      _pickImage(ImageSource.camera);
                      Navigator.pop(context);
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: kSageGreen.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 40,
                            color: kSageGreen,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Camera',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      _pickImage(ImageSource.gallery);
                      Navigator.pop(context);
                    },
                    child: Column(
                      children: [
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            color: kMutedGold.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.photo_library,
                            size: 40,
                            color: kMutedGold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Gallery',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_recipeImage != null) ...[
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    setState(() => _recipeImage = null);
                    Navigator.pop(context);
                  },
                  icon: const Icon(Icons.delete, color: kSoftTerracotta),
                  label: const Text(
                    'Remove Photo',
                    style: TextStyle(color: kSoftTerracotta),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
