import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class MediaStorage {
  static const _bucket = 'property-media';

  /// Saves under the user's own folder. Returns (path, public URL).
  static Future<(String, String)> upload(String path, Uint8List bytes) async {
    final full = '${FirebaseAuth.instance.currentUser!.uid}/$path';
    final bucket = Supabase.instance.client.storage.from(_bucket);
    await bucket.uploadBinary(full, bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return (full, bucket.getPublicUrl(full));
  }

  static Future<void> delete(String path) async {
    await Supabase.instance.client.storage.from(_bucket).remove([path]);
  }
}