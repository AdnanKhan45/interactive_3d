import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_3d/interactive_3d.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  late List<MethodCall> calls;
  late Future<Object?> Function(MethodCall call) reply;
  MockStreamHandlerEventSink? events;
  int? viewId;

  // Stands in for the native view: the plugin's per-view channels are mocked
  // once Flutter asks the platform to create the view.
  void mockPlatformView() {
    calls = [];
    reply = (_) async => null;
    events = null;
    viewId = null;
    messenger.setMockMethodCallHandler(SystemChannels.platform_views,
        (call) async {
      if (call.method != 'create') return null;
      final id = (call.arguments as Map)['id'] as int;
      viewId = id;
      messenger.setMockMethodCallHandler(
        MethodChannel('interactive_3d_$id'),
        (call) {
          calls.add(call);
          return reply(call);
        },
      );
      messenger.setMockStreamHandler(
        EventChannel('interactive_3d_events_$id'),
        MockStreamHandler.inline(onListen: (_, sink) {
          events = sink;
        }),
      );
      return null;
    });
    messenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => ByteData(8),
    );
  }

  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    messenger.setMockMessageHandler('flutter/assets', null);
    if (viewId != null) {
      messenger.setMockMethodCallHandler(
          MethodChannel('interactive_3d_$viewId'), null);
      messenger.setMockStreamHandler(
          EventChannel('interactive_3d_events_$viewId'), null);
    }
  });

  Future<void> pumpViewer(WidgetTester tester, Interactive3d viewer) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: viewer)));
    await tester.pump();
    await tester.pump();
  }

  Iterable<String> methods() => calls.map((c) => c.method);

  MethodCall single(String method) =>
      calls.singleWhere((call) => call.method == method);

  testWidgets('loads the model, then the zoom, then the background',
      (tester) async {
    mockPlatformView();
    var loaded = 0;

    await pumpViewer(
      tester,
      Interactive3d(
        modelPath: 'assets/models/tooth.glb',
        iOSBackgroundEnvPath: 'assets/bg.hdr',
        defaultZoom: 2,
        unselectableEntities: const ['Jaw'],
        solidBackgroundColor: const [1, 1, 1, 1],
        selectionSequence: [
          SequenceConfig(group: 'T', order: ['A', 'B'])
        ],
        initialMaterialOverrides: [MaterialOverride(name: 'A', metallic: 1)],
        loadingWidget: const SizedBox(),
        onModelLoaded: () => loaded++,
      ),
    );

    expect(methods(), ['loadModel', 'setZoomLevel', 'loadHdrBackground']);
    final args = single('loadModel').arguments as Map;
    expect(args['name'], 'tooth.glb');
    expect(args['unselectableEntities'], ['Jaw']);
    expect(args['backgroundColor'], [1, 1, 1, 1]);
    expect(args['selectionSequence'], [
      {
        'group': 'T',
        'order': ['A', 'B'],
        'bidirectional': false,
      },
    ]);
    expect(args['initialMaterialOverrides'], [
      {'name': 'A', 'metallic': 1.0},
    ]);
    expect(single('setZoomLevel').arguments, {'zoom': 2.0});
    expect(loaded, 1);
  }, variant: ios);

  testWidgets('reports a native load failure', (tester) async {
    mockPlatformView();
    reply = (call) async => call.method == 'loadModel'
        ? throw PlatformException(code: 'MODEL_LOAD_FAILED')
        : null;
    Object? reported;

    await pumpViewer(
      tester,
      Interactive3d(
        modelPath: 'assets/model.glb',
        loadingWidget: const SizedBox(),
        onModelLoadError: (error, _) => reported = error,
        errorBuilder: (_, __) => const Text('failed'),
      ),
    );

    expect(reported, isA<PlatformException>());
    expect(find.text('failed'), findsOneWidget);
  }, variant: ios);

  testWidgets('passes native events to the callbacks', (tester) async {
    mockPlatformView();
    List<EntityData>? selected;
    List<String>? cached;
    String? rejected;

    await pumpViewer(
      tester,
      Interactive3d(
        modelPath: 'assets/model.glb',
        loadingWidget: const SizedBox(),
        onSelectionChanged: (entities) => selected = entities,
        onCacheSelectionChanged: (names) => cached = names,
        onSelectionRejected: (name) => rejected = name,
      ),
    );

    events!.success({
      'event': 'selectionChanged',
      'selectedEntities': [
        {'id': 5, 'name': 'Tooth'},
      ],
    });
    events!.success({
      'event': 'cacheSelectionChanged',
      'cachedEntities': [
        {'name': 'Gum'},
      ],
    });
    events!.success({'event': 'selectionRejected', 'name': 'Molar'});
    await tester.pump();

    expect(selected!.single.id, 5);
    expect(selected!.single.name, 'Tooth');
    expect(cached, ['Gum']);
    expect(rejected, 'Molar');
  }, variant: ios);

  testWidgets('ignores camera calls until the model has loaded',
      (tester) async {
    mockPlatformView();
    reply = (call) => call.method == 'loadModel'
        ? Completer<Object?>().future
        : Future.value();
    final controller = Interactive3dController();

    await pumpViewer(
      tester,
      Interactive3d(
        controller: controller,
        modelPath: 'assets/model.glb',
        loadingWidget: const SizedBox(),
      ),
    );
    await controller.zoomBy(0.25);
    await controller.resetCamera();

    expect(methods(), ['loadModel']);
  }, variant: ios);

  testWidgets('sends controller calls to the view channel', (tester) async {
    mockPlatformView();
    final controller = Interactive3dController();
    await pumpViewer(
      tester,
      Interactive3d(
        controller: controller,
        modelPath: 'assets/model.glb',
        defaultZoom: 2,
        loadingWidget: const SizedBox(),
      ),
    );
    calls.clear();

    await controller.setCameraZoomLevel(3);
    await controller.resetCamera();
    await controller.zoomBy(-0.5);
    await controller.clearCache();
    await controller.refreshCacheHighlights();
    await controller.removeFromCache(['A']);
    await controller.updatePartGroupConfig(
      isVisible: true,
      group: ModelPartGroup(title: 'Jaw', names: ['L']),
    );
    await controller.unselectEntities(entityIds: [9]);
    await controller.setEntityMaterial(name: 'A', roughness: 0.5);
    await controller.resetEntityMaterial('A');
    await controller.setEntityTexture(name: 'A', bytes: Uint8List(1));
    await controller.resetAllEntityTextures();

    expect(
      calls.map((c) => [c.method, c.arguments]).toList(),
      [
        [
          'setZoomLevel',
          {'zoom': 3.0},
        ],
        [
          'resetCamera',
          {'zoom': 2.0},
        ],
        [
          'zoomBy',
          {'delta': -0.5},
        ],
        ['clearCache', null],
        ['refreshCacheHighlights', null],
        [
          'removeFromCache',
          ['A'],
        ],
        [
          'setPartGroupVisibility',
          {
            'group': {
              'title': 'Jaw',
              'names': ['L'],
            },
            'visibility': {'Jaw': true},
          },
        ],
        [
          'unselectEntities',
          [9],
        ],
        [
          'setEntityMaterials',
          [
            {'name': 'A', 'roughness': 0.5},
          ],
        ],
        [
          'resetEntityMaterials',
          ['A'],
        ],
        [
          'setEntityTextures',
          [
            {'name': 'A', 'texture': Uint8List(1)},
          ],
        ],
        ['resetEntityTextures', null],
      ],
    );
  }, variant: ios);

  testWidgets('resetCamera sends no zoom when defaultZoom is unset',
      (tester) async {
    mockPlatformView();
    final controller = Interactive3dController();
    await pumpViewer(
      tester,
      Interactive3d(
        controller: controller,
        modelPath: 'assets/model.glb',
        loadingWidget: const SizedBox(),
      ),
    );
    calls.clear();

    await controller.resetCamera();

    expect(single('resetCamera').arguments, {'zoom': null});
  }, variant: ios);

  testWidgets('tells the view to clean up when removed', (tester) async {
    mockPlatformView();
    await pumpViewer(
      tester,
      const Interactive3d(
        modelPath: 'assets/model.glb',
        loadingWidget: SizedBox(),
      ),
    );

    await tester.pumpWidget(const SizedBox());

    expect(methods().last, 'dispose');
  }, variant: ios);
}
