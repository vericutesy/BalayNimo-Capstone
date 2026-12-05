import 'dart:typed_data';

import 'package:balaynimo/features/panorama/domain/panorama.dart';

abstract class PanoramaRepository {
  Stream<List<PanoramaScene>> watchScenes(String propertyId);

  /// Uploads an equirectangular JPEG and creates the scene. The first scene of
  /// a property becomes the default. Updates the listing's panorama counters.
  Future<String> addScene(
    String propertyId, {
    required Uint8List jpegBytes,
    required String title,
    String roomType = '',
  });

  Future<void> updateSceneInfo(String propertyId, String sceneId,
      {required String title, required String roomType});

  /// Replaces the hotspot list of a scene.
  Future<void> saveHotspots(
      String propertyId, String sceneId, List<Hotspot> hotspots);

  Future<void> saveInitialView(String propertyId, String sceneId,
      {required double yaw, required double pitch, required double hfov});

  Future<void> setDefault(String propertyId, String sceneId);

  /// Deletes the scene, its image, and any hotspots in other scenes that link
  /// to it.
  Future<void> deleteScene(String propertyId, PanoramaScene scene);
}
