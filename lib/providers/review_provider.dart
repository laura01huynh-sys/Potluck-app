import 'package:flutter/foundation.dart';
import '../models/review.dart';

class CommunityReviewProvider with ChangeNotifier {
  final List<CommunityReview> _reviews = [];

  List<CommunityReview> get reviews => _reviews;

  void addReview(CommunityReview review) {
    _reviews.add(review);
    notifyListeners();
  }

  List<CommunityReview> getReviewsForRecipe(String recipeId) {
    return _reviews.where((r) => r.recipeId == recipeId).toList();
  }
}
