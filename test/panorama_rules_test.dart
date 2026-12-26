import 'package:flutter_test/flutter_test.dart';

import 'package:balaynimo/features/panorama/domain/panorama.dart';

PanoramaScene _scene(String id,
        {bool isDefault = false, int order = 0, List<Hotspot> hotspots = const []}) =>
    PanoramaScene(
      id: id,
      title: 'Room $id',
      imagePath: 'p/$id.jpg',
      imageUrl: 'https://x/$id.jpg',
      isDefault: isDefault,
      order: order,
      hotspots: hotspots,
    );

Hotspot _hs({
  String label = 'Aircon',
  double yaw = 10,
  double pitch = 5,
  HotspotType type = HotspotType.info,
  String? target,
  String description = '',
}) =>
    Hotspot(
        id: 'h1',
        type: type,
        yaw: yaw,
        pitch: pitch,
        label: label,
        targetSceneId: target,
        description: description);

void main() {
  group('isEquirectangular', () {
    test('accepts 2:1 images with slack', () {
      expect(PanoramaRules.isEquirectangular(8192, 4096), isTrue);
      expect(PanoramaRules.isEquirectangular(4000, 2010), isTrue);
    });
    test('rejects other ratios and bad sizes', () {
      expect(PanoramaRules.isEquirectangular(4000, 3000), isFalse);
      expect(PanoramaRules.isEquirectangular(0, 100), isFalse);
      expect(PanoramaRules.isEquirectangular(100, 0), isFalse);
    });
  });

  group('validateHotspot', () {
    const ids = {'a', 'b'};
    test('valid info hotspot', () {
      expect(PanoramaRules.validateHotspot(_hs(), sceneId: 'a', sceneIds: ids), isNull);
    });
    test('requires a label and limits length', () {
      expect(PanoramaRules.validateHotspot(_hs(label: '  '), sceneId: 'a', sceneIds: ids),
          isNotNull);
      expect(PanoramaRules.validateHotspot(_hs(label: 'x' * 41), sceneId: 'a', sceneIds: ids),
          isNotNull);
      expect(
          PanoramaRules.validateHotspot(_hs(description: 'x' * 301),
              sceneId: 'a', sceneIds: ids),
          isNotNull);
    });
    test('rejects out-of-range angles', () {
      expect(PanoramaRules.validateHotspot(_hs(yaw: 181), sceneId: 'a', sceneIds: ids), isNotNull);
      expect(PanoramaRules.validateHotspot(_hs(pitch: -91), sceneId: 'a', sceneIds: ids), isNotNull);
      expect(PanoramaRules.validateHotspot(_hs(yaw: -180, pitch: 90), sceneId: 'a', sceneIds: ids),
          isNull);
    });
    test('scene links need a valid, different target', () {
      HotspotType link() => HotspotType.sceneLink;
      expect(PanoramaRules.validateHotspot(_hs(type: link()), sceneId: 'a', sceneIds: ids),
          isNotNull);
      expect(
          PanoramaRules.validateHotspot(_hs(type: link(), target: 'a'),
              sceneId: 'a', sceneIds: ids),
          isNotNull);
      expect(
          PanoramaRules.validateHotspot(_hs(type: link(), target: 'zzz'),
              sceneId: 'a', sceneIds: ids),
          isNotNull);
      expect(
          PanoramaRules.validateHotspot(_hs(type: link(), target: 'b'),
              sceneId: 'a', sceneIds: ids),
          isNull);
    });
  });

  group('ordered', () {
    test('default first, then by order', () {
      final out = PanoramaRules.ordered([
        _scene('c', order: 2),
        _scene('b', order: 1, isDefault: true),
        _scene('a', order: 0),
      ]);
      expect(out.map((s) => s.id), ['b', 'a', 'c']);
    });
  });

  group('viewerConfig', () {
    test('empty list gives an empty config', () {
      expect((PanoramaRules.viewerConfig(const [])['scenes'] as Map), isEmpty);
    });

    test('first scene is the default one unless overridden', () {
      final scenes = [_scene('a'), _scene('b', isDefault: true)];
      expect(PanoramaRules.viewerConfig(scenes)['default']['firstScene'], 'b');
      expect(PanoramaRules.viewerConfig(scenes, firstSceneId: 'a')['default']['firstScene'], 'a');
      expect(PanoramaRules.viewerConfig(scenes, firstSceneId: 'nope')['default']['firstScene'], 'b');
    });

    test('maps hotspot types and drops broken links', () {
      final scenes = [
        _scene('a', hotspots: [
          _hs(label: 'AC', type: HotspotType.appliance, description: 'Inverter'),
          const Hotspot(
              id: 'l1',
              type: HotspotType.sceneLink,
              yaw: 0,
              pitch: 0,
              label: 'Kitchen',
              targetSceneId: 'b'),
          const Hotspot(
              id: 'l2',
              type: HotspotType.sceneLink,
              yaw: 0,
              pitch: 0,
              label: 'Gone',
              targetSceneId: 'deleted'),
        ]),
        _scene('b'),
      ];
      final cfg = PanoramaRules.viewerConfig(scenes);
      final hs = (cfg['scenes']['a']['hotSpots'] as List).cast<Map<String, dynamic>>();
      expect(hs.length, 2);
      expect(hs[0]['type'], 'info');
      expect(hs[0]['hsType'], 'appliance');
      expect(hs[0]['description'], 'Inverter');
      expect(hs[1]['type'], 'scene');
      expect(hs[1]['sceneId'], 'b');
      expect(cfg['scenes']['a']['panorama'], 'https://x/a.jpg');
      expect(cfg['scenes']['a']['type'], 'equirectangular');
    });
  });
}
