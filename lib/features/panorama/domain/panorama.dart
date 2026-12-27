/// Pure-Dart panorama entities and rules (no Flutter/Firebase imports).
library;

enum HotspotType {
  info('info', 'Information'),
  appliance('appliance', 'Appliance / fixture'),
  sceneLink('scene_link', 'Go to another room');

  const HotspotType(this.key, this.label);
  final String key;
  final String label;

  static HotspotType parse(String? v) => HotspotType.values
      .firstWhere((e) => e.key == v, orElse: () => HotspotType.info);
}

class Hotspot {
  const Hotspot({
    required this.id,
    required this.type,
    required this.yaw,
    required this.pitch,
    required this.label,
    this.description = '',
    this.targetSceneId,
  });

  final String id;
  final HotspotType type;

  /// Horizontal angle in degrees, -180..180.
  final double yaw;

  /// Vertical angle in degrees, -90..90.
  final double pitch;
  final String label;
  final String description;
  final String? targetSceneId;
}

class PanoramaScene {
  const PanoramaScene({
    required this.id,
    required this.title,
    required this.imagePath,
    required this.imageUrl,
    this.roomType = '',
    this.order = 0,
    this.isDefault = false,
    this.initialYaw = 0,
    this.initialPitch = 0,
    this.initialHfov = 100,
    this.hotspots = const [],
  });

  final String id;
  final String title;
  final String roomType;
  final String imagePath;
  final String imageUrl;
  final int order;
  final bool isDefault;
  final double initialYaw;
  final double initialPitch;
  final double initialHfov;
  final List<Hotspot> hotspots;
}

class PanoramaRules {
  const PanoramaRules._();

  static const maxScenes = 12;
  static const maxHotspotsPerScene = 25;
  static const maxLabelLength = 40;
  static const maxDescriptionLength = 300;

  /// Equirectangular panoramas are 2:1. Allow a little slack for rounding.
  static bool isEquirectangular(int width, int height) {
    if (width <= 0 || height <= 0) return false;
    final ratio = width / height;
    return ratio >= 1.95 && ratio <= 2.05;
  }

  /// Returns an error message, or null when the hotspot is valid.
  /// [sceneIds] are the ids of all scenes of the property, [sceneId] the scene
  /// that owns the hotspot.
  static String? validateHotspot(
    Hotspot h, {
    required String sceneId,
    required Set<String> sceneIds,
  }) {
    if (h.label.trim().isEmpty) return 'Add a label.';
    if (h.label.trim().length > maxLabelLength) {
      return 'Label must be at most $maxLabelLength characters.';
    }
    if (h.description.length > maxDescriptionLength) {
      return 'Description must be at most $maxDescriptionLength characters.';
    }
    if (h.yaw < -180 || h.yaw > 180 || h.pitch < -90 || h.pitch > 90) {
      return 'Hotspot position is out of range.';
    }
    if (h.type == HotspotType.sceneLink) {
      final t = h.targetSceneId;
      if (t == null || t.isEmpty) {
        return 'Choose the room this hotspot leads to.';
      }
      if (t == sceneId) return 'A hotspot cannot link to its own room.';
      if (!sceneIds.contains(t)) return 'The linked room no longer exists.';
    }
    return null;
  }

  /// Scenes sorted for display: the default scene first, then by [order].
  static List<PanoramaScene> ordered(List<PanoramaScene> scenes) {
    final out = [...scenes];
    out.sort((a, b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.order.compareTo(b.order);
    });
    return out;
  }

  /// Builds the Pannellum multi-scene configuration. Scene-link hotspots that
  /// point to a missing scene are dropped so the viewer never breaks.
  static Map<String, dynamic> viewerConfig(
    List<PanoramaScene> scenes, {
    String? firstSceneId,
  }) {
    final list = ordered(scenes);
    if (list.isEmpty) return {'default': {}, 'scenes': <String, dynamic>{}};
    final ids = list.map((s) => s.id).toSet();
    final first = (firstSceneId != null && ids.contains(firstSceneId))
        ? firstSceneId
        : list.first.id;
    return {
      'default': {
        'firstScene': first,
        'sceneFadeDuration': 600,
        'autoLoad': true,
        'showControls': true,
        'compass': false,
      },
      'scenes': {
        for (final s in list)
          s.id: {
            'title': s.title,
            'type': 'equirectangular',
            'panorama': s.imageUrl,
            'yaw': s.initialYaw,
            'pitch': s.initialPitch,
            'hfov': s.initialHfov,
            'hotSpots': [
              for (final h in s.hotspots)
                if (h.type != HotspotType.sceneLink ||
                    (h.targetSceneId != null && ids.contains(h.targetSceneId)))
                  {
                    'id': h.id,
                    'yaw': h.yaw,
                    'pitch': h.pitch,
                    'type': h.type == HotspotType.sceneLink ? 'scene' : 'info',
                    'text': h.label,
                    if (h.type == HotspotType.sceneLink)
                      'sceneId': h.targetSceneId,
                    'hsType': h.type.key,
                    'description': h.description,
                  },
            ],
          },
      },
    };
  }
}
