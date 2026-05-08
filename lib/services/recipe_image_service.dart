import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class RecipeImageFileService {
  static Future<String?> downloadAndSaveImage({
    required String imageUrl,
    required String recipeId,
  }) async {
    try {
      if (imageUrl.isEmpty ||
          imageUrl.startsWith('assets/') ||
          imageUrl.startsWith('file://')) {
        return null;
      }

      final directory = await getApplicationDocumentsDirectory();
      final imagesDir = Directory(p.join(directory.path, 'recipe_images'));

      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }

      final extension = p.extension(Uri.parse(imageUrl).path).toLowerCase();
      final fileName = '$recipeId${extension.isEmpty ? '.jpg' : extension}';
      final localFile = File(p.join(imagesDir.path, fileName));

      if (await localFile.exists()) {
        return localFile.path;
      }

      final response = await http
          .get(Uri.parse(imageUrl))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        await localFile.writeAsBytes(response.bodyBytes);
        return localFile.path;
      }
    } catch (e) {
      print('Error saving image: $e');
    }
    return null;
  }
}
