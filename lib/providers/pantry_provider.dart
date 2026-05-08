import 'package:flutter/foundation.dart';
import '../models/ingredient.dart';
import '../services/pantry_service.dart';

class PantryProvider with ChangeNotifier {
  List<Ingredient> _ingredients = [];
  Set<String> _dismissedRestockIds = {};
  bool _isLoading = true;

  List<Ingredient> get ingredients => _ingredients;
  Set<String> get dismissedRestockIds => _dismissedRestockIds;
  bool get isLoading => _isLoading;

  Future<void> loadPantry() async {
    _isLoading = true;
    notifyListeners();

    try {
      final loadedIngredients = await PantryService.loadPantryIngredients();
      final loadedDismissed = await PantryService.loadDismissedRestockIds();

      _ingredients = loadedIngredients;
      _dismissedRestockIds = loadedDismissed;
    } catch (e) {
      debugPrint('PantryProvider.loadPantry error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateIngredients(List<Ingredient> newIngredients) async {
    _ingredients = newIngredients;
    notifyListeners();
    await PantryService.savePantryIngredients(_ingredients);
  }

  Future<void> dismissRestockItem(String id) async {
    _dismissedRestockIds.add(id);
    notifyListeners();
    await PantryService.saveDismissedRestockIds(_dismissedRestockIds);
  }

  Future<void> clearDismissedRestock() async {
    _dismissedRestockIds.clear();
    notifyListeners();
    await PantryService.saveDismissedRestockIds(_dismissedRestockIds);
  }

  Future<void> restockAll(List<String> ids) async {
    var current = _ingredients;
    for (final id in ids) {
      current = PantryService.restockIngredient(current, id);
    }
    await updateIngredients(current);
  }
}
