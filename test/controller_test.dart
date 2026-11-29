import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_3d/interactive_3d.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const plugin = MethodChannel('interactive_3d_plugin');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  late int nextTextureId;

  setUp(() {
    calls = [];
    nextTextureId = 7;
    messenger.setMockMethodCallHandler(plugin, (call) async {
      calls.add(call);
      return call.method == 'createTexture'
          ? {'textureId': nextTextureId++}
          : null;
    });
    messenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => ByteData(8),
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(plugin, null);
    messenger.setMockMessageHandler('flutter/assets', null);
  });

  // Registered inside each test so events stay in the fake-async zone.
  void mockEvents(List<int> ids) {
    for (final id in ids) {
      messenger.setMockStreamHandler(
        EventChannel('interactive_3d_events_$id'),
        MockStreamHandler.inline(onListen: (_, __) {}),
      );
    }
  }

  Widget viewer(Interactive3dController controller, {Key? key}) => MaterialApp(
        home: Scaffold(
          body: Interactive3d(
            key: key,
            controller: controller,
            modelPath: 'assets/model.glb',
            loadingWidget: const SizedBox(),
          ),
        ),
      );

  Future<Interactive3dController> pumpViewer(WidgetTester tester) async {
    mockEvents([7]);
    final controller = Interactive3dController();
    await tester.pumpWidget(viewer(controller));
    await tester.pump();
    await tester.pump();
    calls.clear();
    return controller;
  }

  MethodCall single(String method) =>
      calls.singleWhere((call) => call.method == method);

  group('before it is attached', () {
    final controller = Interactive3dController();
    final calls = <String, Future<void> Function()>{
      'unselectEntities': () => controller.unselectEntities(),
      'clearSelections': controller.clearSelections,
      'setCameraZoomLevel': () => controller.setCameraZoomLevel(2),
      'resetCamera': controller.resetCamera,
      'zoomBy': () => controller.zoomBy(0.25),
      'updatePartGroupConfig': () => controller.updatePartGroupConfig(
            isVisible: true,
            group: ModelPartGroup(title: 'Jaw', names: ['L']),
          ),
      'clearCache': controller.clearCache,
      'refreshCacheHighlights': controller.refreshCacheHighlights,
      'removeFromCache': () => controller.removeFromCache(['A']),
      'setEntityMaterial': () => controller.setEntityMaterial(name: 'A'),
      'setEntityMaterials': () => controller.setEntityMaterials([]),
      'resetEntityMaterial': () => controller.resetEntityMaterial('A'),
      'resetAllMaterialOverrides': controller.resetAllMaterialOverrides,
      'setEntityTexture': () =>
          controller.setEntityTexture(name: 'A', bytes: Uint8List(0)),
      'setEntityTextures': () => controller.setEntityTextures([]),
      'resetEntityTexture': () => controller.resetEntityTexture('A'),
      'resetAllEntityTextures': controller.resetAllEntityTextures,
    };

    for (final entry in calls.entries) {
      test('${entry.key} throws a StateError', () {
        expect(entry.value, throwsStateError);
      });
    }
  });

  testWidgets('stays attached to the new view when the key changes',
      (tester) async {
    mockEvents([7, 8]);
    final controller = Interactive3dController();
    await tester.pumpWidget(viewer(controller, key: const ValueKey(1)));
    await tester.pump();
    await tester.pump();

    await tester.pumpWidget(viewer(controller, key: const ValueKey(2)));
    await tester.pump();
    await tester.pump();
    calls.clear();

    await controller.clearCache();

    expect(single('clearCache').arguments, {'textureId': 8});
  });

  testWidgets('detaches when its widget is removed', (tester) async {
    final controller = await pumpViewer(tester);

    await tester.pumpWidget(const SizedBox());

    expect(controller.clearCache, throwsStateError);
  });

  testWidgets('moves to a new controller passed to the same widget',
      (tester) async {
    final first = await pumpViewer(tester);
    final second = Interactive3dController();

    await tester.pumpWidget(viewer(second));
    await second.clearCache();

    expect(first.clearCache, throwsStateError);
    expect(single('clearCache').arguments, {'textureId': 7});
  });

  group('sends each call to the view', () {
    testWidgets('selection and cache', (tester) async {
      final controller = await pumpViewer(tester);

      await controller.unselectEntities(entityIds: [3]);
      await controller.clearSelections();
      await controller.clearCache();
      await controller.refreshCacheHighlights();
      await controller.removeFromCache(['A']);

      expect(
        calls.map((c) => [c.method, c.arguments]).toList(),
        [
          [
            'unselectEntities',
            {
              'textureId': 7,
              'entityIds': [3],
            },
          ],
          [
            'unselectEntities',
            {'textureId': 7, 'entityIds': null},
          ],
          [
            'clearCache',
            {'textureId': 7},
          ],
          [
            'refreshCacheHighlights',
            {'textureId': 7},
          ],
          [
            'removeFromCache',
            {
              'textureId': 7,
              'names': ['A'],
            },
          ],
        ],
      );
    });

    testWidgets('part group visibility', (tester) async {
      final controller = await pumpViewer(tester);

      await controller.updatePartGroupConfig(
        isVisible: false,
        group: ModelPartGroup(title: 'Jaw', names: ['L', 'R']),
      );

      expect(single('setPartGroupVisibility').arguments, {
        'textureId': 7,
        'group': {
          'title': 'Jaw',
          'names': ['L', 'R'],
        },
        'visibility': {'Jaw': false},
      });
    });

    testWidgets('camera zoom, ignoring invalid levels', (tester) async {
      final controller = await pumpViewer(tester);

      await controller.setCameraZoomLevel(2.5);
      await controller.setCameraZoomLevel(0);
      await controller.setCameraZoomLevel(double.nan);

      expect(single('setZoomLevel').arguments, {'textureId': 7, 'zoom': 2.5});
    });

    testWidgets('material overrides', (tester) async {
      final controller = await pumpViewer(tester);

      await controller.setEntityMaterial(name: 'A', roughness: 0.3);
      await controller.setEntityMaterials([
        MaterialOverride(name: 'B', color: [1, 0, 0, 1]),
      ]);
      await controller.setEntityMaterials([]);
      await controller.resetEntityMaterial('A');
      await controller.resetAllMaterialOverrides();

      expect(
        calls.map((c) => [c.method, c.arguments]).toList(),
        [
          [
            'setEntityMaterials',
            {
              'textureId': 7,
              'overrides': [
                {'name': 'A', 'roughness': 0.3},
              ],
            },
          ],
          [
            'setEntityMaterials',
            {
              'textureId': 7,
              'overrides': [
                {
                  'name': 'B',
                  'color': [1, 0, 0, 1],
                },
              ],
            },
          ],
          [
            'resetEntityMaterials',
            {
              'textureId': 7,
              'names': ['A'],
            },
          ],
          [
            'resetEntityMaterials',
            {'textureId': 7, 'names': null},
          ],
        ],
      );
    });

    testWidgets('textures', (tester) async {
      final controller = await pumpViewer(tester);
      final bytes = Uint8List.fromList([1, 2]);

      await controller.setEntityTexture(name: 'A', bytes: bytes);
      await controller.setEntityTextures([]);
      await controller.resetEntityTexture('A');
      await controller.resetAllEntityTextures();

      expect(
        calls.map((c) => [c.method, c.arguments]).toList(),
        [
          [
            'setEntityTextures',
            {
              'textureId': 7,
              'textures': [
                {'name': 'A', 'texture': bytes},
              ],
            },
          ],
          [
            'resetEntityTextures',
            {
              'textureId': 7,
              'names': ['A'],
            },
          ],
          [
            'resetEntityTextures',
            {'textureId': 7, 'names': null},
          ],
        ],
      );
    });
  });
}
