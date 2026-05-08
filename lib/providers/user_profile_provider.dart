import 'package:flutter/foundation.dart';
import '../features/profile/models/user_profile.dart';
import '../services/profile_service.dart';
import '../services/firebase_service.dart';

class UserProfileProvider with ChangeNotifier {
  UserProfile? _userProfile;
  Set<String> _followedAuthorIds = {};
  bool _isLoading = true;

  UserProfile? get userProfile => _userProfile;
  bool get isLoading => _isLoading;
  Set<String> get followedAuthorIds => _followedAuthorIds;

  Future<void> loadProfile() async {
    final uid = FirebaseService.currentUser?.uid;
    if (uid == null) {
      _isLoading = false;
      notifyListeners();
      return;
    }

    _isLoading = true;
    notifyListeners();

    try {
      final result = await ProfileService.loadProfile();
      _userProfile = result.profile;
    } catch (e) {
      debugPrint('UserProfileProvider.loadProfile error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateProfile(UserProfile updatedProfile) async {
    _userProfile = updatedProfile;
    notifyListeners();
    await ProfileService.saveProfile(updatedProfile, {}, []);
  }

  void toggleFollow(String authorId) {
    if (_followedAuthorIds.contains(authorId)) {
      _followedAuthorIds.remove(authorId);
    } else {
      _followedAuthorIds.add(authorId);
    }
    notifyListeners();
    // In a real app, this would persist to Firebase
  }

  bool isFollowing(String? authorId) {
    if (authorId == null) return false;
    return _followedAuthorIds.contains(authorId);
  }
}
