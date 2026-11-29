import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:interactive_3d/interactive_3d.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const plugin = MethodChannel('interactive_3d_plugin');
  const events = EventChannel('interactive_3d_events_7');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;
  late Object? textureReply;
  MockStreamHandlerEventSink? sink;

  setUp(() {
    calls = [];
    textureReply = {'textureId': 7};
    sink = null;
    messenger.setMockMethodCallHandler(plugin, (call) async {
      calls.add(call);
      return call.method == 'createTexture' ? textureReply : null;
    });
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final key = utf8.decode(message!.buffer.asUint8List());
      return key.contains('missing') ? null : ByteData(8);
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(plugin, null);
    messenger.setMockStreamHandler(events, null);
    messenger.setMockMessageHandler('flutter/assets', null);
  });

  // Registered inside the test body so events are delivered in the fake-async zone.
  void mockEvents() => messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(onListen: (_, events) {
          sink = events;
        }),
      );

  Future<void> pumpViewer(WidgetTester tester, Interactive3d viewer) async {
    mockEvents();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: viewer)));
    await tester.pump();
    await tester.pump();
  }

  Map<dynamic, dynamic> loadArgs() =>
      calls.singleWhere((c) => c.method == 'loadModel').arguments as Map;

  testWidgets('passes selection and cache events to the callbacks',
      (tester) async {
    List<EntityData>? selected;
    List<String>? cached;

    await pumpViewer(
      tester,
      Interactive3d(
        modelPath: 'assets/model.glb',
        loadingWidget: const SizedBox(),
        onSelectionChanged: (entities) => selected = entities,
        onCacheSelectionChanged: (names) => cached = names,
      ),
    );

    sink!.success({
      'event': 'selectionChanged',
      'selectedEntities': [
        {'id': 3, 'name': 'Tooth'},
        {'id': 4, 'name': 'Gum'},
      ],
    });
    sink!.success({
      'event': 'cacheSelectionChanged',
      'cachedEntities': [
        {'name': 'Tooth'},
      ],
    });
    await tester.pump();

    expect(selected!.map((e) => [e.id, e.name]), [
      [3, 'Tooth'],
      [4, 'Gum'],
    ]);
    expect(cached, ['Tooth']);
  });

  testWidgets('sends a tap in render pixels', (tester) async {
    await pumpViewer(
      tester,
      const Interactive3d(
        modelPath: 'assets/model.glb',
        loadingWidget: SizedBox(),
      ),
    );
    final created = calls.firstWhere((c) => c.method == 'createTexture');
    final ratio = (created.arguments as Map)['width'] /
        tester.getSize(find.byType(Texture)).width;
    calls.clear();

    final origin = tester.getTopLeft(find.byType(Texture));
    await tester.tapAt(origin + const Offset(100, 50));
    await tester.pump(const Duration(milliseconds: 500));

    final tap = calls.singleWhere((c) => c.method == 'onTouchEvent');
    expect(tap.arguments, {
      'textureId': 7,
      'action': 'tap',
      'x': 100 * ratio,
      'y': 50 * ratio,
    });
  });

  testWidgets('loads a glTF with its files and skips missing ones',
      (tester) async {
    await pumpViewer(
      tester,
      const Interactive3d(
        modelPath: 'assets/models/tooth.gltf',
        resources: ['scene.bin', 'textures/missing.png'],
        loadingWidget: SizedBox(),
      ),
    );

    final args = loadArgs();
    expect(args['name'], 'tooth.gltf');
    expect((args['resources'] as Map).keys, ['scene.bin']);
  });

  testWidgets('reports a texture that could not be created', (tester) async {
    textureReply = {'textureId': -1};
    Object? reported;

    await pumpViewer(
      tester,
      Interactive3d(
        modelPath: 'assets/model.glb',
        loadingWidget: const SizedBox(),
        onModelLoadError: (error, _) => reported = error,
      ),
    );

    expect(reported, isA<Exception>());
    expect(calls.map((c) => c.method), isNot(contains('loadModel')));
  });

  testWidgets('keeps using Android if the platform override changes later',
      (tester) async {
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

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await controller.clearCache();
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }

    expect(calls.map((c) => c.method), ['clearCache', 'disposeTexture']);
  });

  testWidgets('reports a model URL that does not load', (tester) async {
    Object? reported;

    await pumpViewer(
      tester,
      Interactive3d(
        modelUrl: 'https://example.com/model.glb',
        loadingWidget: const SizedBox(),
        onModelLoadError: (error, _) => reported = error,
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();

    expect(reported, isNotNull);
    expect(calls.map((c) => c.method), isNot(contains('loadModel')));
  });
}
