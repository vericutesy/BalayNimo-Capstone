import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:balaynimo/features/panorama/data/panorama_repository_impl.dart';
import 'package:balaynimo/features/panorama/domain/panorama.dart';
import 'package:balaynimo/features/panorama/domain/panorama_repository.dart';
import 'package:balaynimo/shared/providers/firebase_providers.dart';

final panoramaRepositoryProvider = Provider<PanoramaRepository>((ref) {
  return PanoramaRepositoryImpl(
    ref.watch(firestoreProvider),
    ref.watch(firebaseStorageProvider),
  );
});

final panoramaScenesProvider = StreamProvider.autoDispose
    .family<List<PanoramaScene>, String>((ref, propertyId) {
  return ref.watch(panoramaRepositoryProvider).watchScenes(propertyId);
});
