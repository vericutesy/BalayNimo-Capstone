import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'package:balaynimo/core/error/failure.dart';
import 'package:balaynimo/features/panorama/domain/panorama.dart';
import 'package:balaynimo/features/panorama/domain/panorama_repository.dart';

class PanoramaRepositoryImpl implements PanoramaRepository {
  PanoramaRepositoryImpl(this._db, this._storage);
  final FirebaseFirestore _db;
  final FirebaseStorage _storage;

  DocumentReference<Map<String, dynamic>> _property(String id) =>
      _db.collection('properties').doc(id);
  CollectionReference<Map<String, dynamic>> _scenes(String id) =>
      _property(id).collection('panorama_scenes');

  // ---- mapping ----
  static Map<String, dynamic> hotspotToMap(Hotspot h) => {
        'id': h.id,
        'type': h.type.key,
        'yaw': h.yaw,
        'pitch': h.pitch,
        'label': h.label.trim(),
        'description': h.description.trim(),
        if (h.targetSceneId != null) 'targetSceneId': h.targetSceneId,
      };

  static Hotspot hotspotFromMap(Map<String, dynamic> m) => Hotspot(
        id: (m['id'] as String?) ?? '',
        type: HotspotType.parse(m['type'] as String?),
        yaw: (m['yaw'] as num?)?.toDouble() ?? 0,
        pitch: (m['pitch'] as num?)?.toDouble() ?? 0,
        label: (m['label'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        targetSceneId: m['targetSceneId'] as String?,
      );

  static PanoramaScene sceneFromMap(String id, Map<String, dynamic> m) {
    final view =
        (m['initialView'] as Map?)?.cast<String, dynamic>() ?? const {};
    return PanoramaScene(
      id: id,
      title: (m['title'] as String?) ?? '',
      roomType: (m['roomType'] as String?) ?? '',
      imagePath: (m['imagePath'] as String?) ?? '',
      imageUrl: (m['imageUrl'] as String?) ?? '',
      order: (m['order'] as num?)?.toInt() ?? 0,
      isDefault: (m['isDefault'] as bool?) ?? false,
      initialYaw: (view['yaw'] as num?)?.toDouble() ?? 0,
      initialPitch: (view['pitch'] as num?)?.toDouble() ?? 0,
      initialHfov: (view['hfov'] as num?)?.toDouble() ?? 100,
      hotspots: ((m['hotspots'] as List?) ?? const [])
          .map((e) => hotspotFromMap((e as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  // ---- repository ----
  @override
  Stream<List<PanoramaScene>> watchScenes(String propertyId) =>
      _scenes(propertyId).orderBy('order').snapshots().map(
            (s) => PanoramaRules.ordered(
                s.docs.map((d) => sceneFromMap(d.id, d.data())).toList()),
          );

  Future<void> _syncCounters(String propertyId) async {
    final n = (await _scenes(propertyId).count().get()).count ?? 0;
    await _property(propertyId).update({
      'hasPanorama': n > 0,
      'panoramaSceneCount': n,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<String> addScene(
    String propertyId, {
    required Uint8List jpegBytes,
    required String title,
    String roomType = '',
  }) async {
    try {
      final existing = await _scenes(propertyId).get();
      if (existing.docs.length >= PanoramaRules.maxScenes) {
        throw const Failure(
            'You can add up to ${PanoramaRules.maxScenes} rooms.');
      }
      final ref = _scenes(propertyId).doc();
      final path = 'properties/$propertyId/panoramas/${ref.id}.jpg';
      final file = _storage.ref(path);
      await file.putData(
          jpegBytes, SettableMetadata(contentType: 'image/jpeg'));
      final url = await file.getDownloadURL();
      final nextOrder = existing.docs
              .map((d) => (d.data()['order'] as num?)?.toInt() ?? 0)
              .fold<int>(-1, (a, b) => a > b ? a : b) +
          1;
      await ref.set({
        'title': title.trim(),
        'roomType': roomType.trim(),
        'imagePath': path,
        'imageUrl': url,
        'order': nextOrder,
        'isDefault': existing.docs.isEmpty,
        'initialView': {'yaw': 0, 'pitch': 0, 'hfov': 100},
        'hotspots': <Map<String, dynamic>>[],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await _syncCounters(propertyId);
      return ref.id;
    } catch (e) {
      throw Failure.from(e);
    }
  }

  Future<void> _update(
      String propertyId, String sceneId, Map<String, dynamic> data) async {
    try {
      await _scenes(propertyId)
          .doc(sceneId)
          .update({...data, 'updatedAt': FieldValue.serverTimestamp()});
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> updateSceneInfo(String propertyId, String sceneId,
          {required String title, required String roomType}) =>
      _update(propertyId, sceneId,
          {'title': title.trim(), 'roomType': roomType.trim()});

  @override
  Future<void> saveHotspots(
      String propertyId, String sceneId, List<Hotspot> hotspots) {
    if (hotspots.length > PanoramaRules.maxHotspotsPerScene) {
      throw const Failure(
          'A room can have at most ${PanoramaRules.maxHotspotsPerScene} hotspots.');
    }
    return _update(
        propertyId, sceneId, {'hotspots': hotspots.map(hotspotToMap).toList()});
  }

  @override
  Future<void> saveInitialView(String propertyId, String sceneId,
          {required double yaw, required double pitch, required double hfov}) =>
      _update(propertyId, sceneId, {
        'initialView': {'yaw': yaw, 'pitch': pitch, 'hfov': hfov}
      });

  @override
  Future<void> setDefault(String propertyId, String sceneId) async {
    try {
      final all = await _scenes(propertyId).get();
      final batch = _db.batch();
      for (final d in all.docs) {
        batch.update(d.reference, {'isDefault': d.id == sceneId});
      }
      await batch.commit();
    } catch (e) {
      throw Failure.from(e);
    }
  }

  @override
  Future<void> deleteScene(String propertyId, PanoramaScene scene) async {
    try {
      final all = await _scenes(propertyId).get();
      final batch = _db.batch();
      var promoteDefault = scene.isDefault;
      for (final d in all.docs) {
        if (d.id == scene.id) {
          batch.delete(d.reference);
          continue;
        }
        final other = sceneFromMap(d.id, d.data());
        final cleaned =
            other.hotspots.where((h) => h.targetSceneId != scene.id).toList();
        final updates = <String, dynamic>{};
        if (cleaned.length != other.hotspots.length) {
          updates['hotspots'] = cleaned.map(hotspotToMap).toList();
        }
        if (promoteDefault) {
          updates['isDefault'] = true;
          promoteDefault = false;
        }
        if (updates.isNotEmpty) batch.update(d.reference, updates);
      }
      await batch.commit();
      try {
        await _storage.ref(scene.imagePath).delete();
      } on FirebaseException catch (e) {
        if (e.code != 'object-not-found') rethrow;
      }
      await _syncCounters(propertyId);
    } catch (e) {
      throw Failure.from(e);
    }
  }
}
