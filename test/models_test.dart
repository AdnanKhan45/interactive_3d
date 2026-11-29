import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_3d/interactive_3d.dart';

void main() {
  group('SequenceConfig', () {
    test('serializes its order and leaves tiedGroup out when unset', () {
      final config = SequenceConfig(group: 'Teeth', order: ['A', 'B']);

      expect(config.toJson(), {
        'group': 'Teeth',
        'order': ['A', 'B'],
        'bidirectional': false,
      });
    });

    test('includes bidirectional and tiedGroup when set', () {
      final config = SequenceConfig(
        group: 'Lower',
        order: ['A'],
        bidirectional: true,
        tiedGroup: 'Upper',
      );

      expect(config.toJson(), {
        'group': 'Lower',
        'order': ['A'],
        'bidirectional': true,
        'tiedGroup': 'Upper',
      });
    });
  });

  test('ModelPartGroup serializes its title and names', () {
    final group = ModelPartGroup(title: 'Jaw', names: ['L', 'R']);

    expect(group.toMap(), {
      'title': 'Jaw',
      'names': ['L', 'R'],
    });
  });

  group('MaterialOverride', () {
    test('sends only the fields that are set', () {
      final override = MaterialOverride(name: 'Tooth', metallic: 0.5);

      expect(override.toMap(), {'name': 'Tooth', 'metallic': 0.5});
    });

    test('sends every field when all are set', () {
      final override = MaterialOverride(
        name: 'Tooth',
        color: [1, 0, 0, 1],
        metallic: 0.2,
        roughness: 0.8,
        emissive: [0.5, 0.5, 0],
      );

      expect(override.toMap(), {
        'name': 'Tooth',
        'color': [1, 0, 0, 1],
        'metallic': 0.2,
        'roughness': 0.8,
        'emissive': [0.5, 0.5, 0],
      });
    });

    test('rejects a color that is not RGBA', () {
      expect(
        () => MaterialOverride(name: 'Tooth', color: [1, 0, 0]),
        throwsAssertionError,
      );
    });

    test('rejects an emissive that is not RGB', () {
      expect(
        () => MaterialOverride(name: 'Tooth', emissive: [1, 0, 0, 1]),
        throwsAssertionError,
      );
    });
  });

  test('EntityTexture sends its bytes under the texture key', () {
    final bytes = Uint8List.fromList([1, 2, 3]);

    expect(EntityTexture(name: 'Tooth', bytes: bytes).toMap(), {
      'name': 'Tooth',
      'texture': bytes,
    });
  });

  test('EntityData and PatchColor keep their values', () {
    final entity = EntityData(id: 4, name: 'Tooth');
    final patch = PatchColor(name: 'Gum', color: [1, 1, 1, 1]);

    expect([entity.id, entity.name], [4, 'Tooth']);
    expect([
      patch.name,
      patch.color
    ], [
      'Gum',
      [1, 1, 1, 1],
    ]);
  });
}
