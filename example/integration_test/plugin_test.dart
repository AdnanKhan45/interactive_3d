import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:interactive_3d/interactive_3d.dart';
import 'package:interactive_3d_example/shared/demo_assets.dart';

// A native crash ends the app and fails the run, so most tests only need to
// reach their last line. Not run in CI: Filament cannot draw on its software GPU.
// From example/: flutter drive --driver=test_driver/integration_test.dart --target=integration_test/plugin_test.dart -d <device>
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // A cold first load on an emulator can take a while.
  const loadTimeout = Duration(seconds: 90);
  final isAndroid = defaultTargetPlatform == TargetPlatform.android;

  Future<void> pumpUntil(WidgetTester tester, Completer<void> done,
      {Duration timeout = loadTimeout}) async {
    final end = DateTime.now().add(timeout);
    while (!done.isCompleted) {
      if (DateTime.now().isAfter(end)) fail('Timed out after $timeout');
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Surfaces a load error as this test's failure.
    await done.future;
  }

  Widget host(Widget viewer, {Size size = const Size(360, 480)}) => MaterialApp(
        home: Scaffold(
          body: Center(child: SizedBox.fromSize(size: size, child: viewer)),
        ),
      );

  Future<Interactive3dController> loadViewer(
    WidgetTester tester, {
    String modelPath = DemoAssets.toothGlb,
    List<String> resources = const [],
    List<MaterialOverride>? initialMaterialOverrides,
    void Function(List<EntityData>)? onSelectionChanged,
    Size size = const Size(360, 480),
  }) async {
    final controller = Interactive3dController();
    final loaded = Completer<void>();
    await tester.pumpWidget(host(
      Interactive3d(
        controller: controller,
        modelPath: modelPath,
        resources: resources,
        initialMaterialOverrides: initialMaterialOverrides,
        onSelectionChanged: onSelectionChanged,
        onModelLoaded: () {
          if (!loaded.isCompleted) loaded.complete();
        },
        onModelLoadError: (error, _) {
          if (!loaded.isCompleted) loaded.completeError(error);
        },
      ),
      size: size,
    ));
    await pumpUntil(tester, loaded);
    return controller;
  }

  testWidgets('loads a GLB model', (tester) async {
    await loadViewer(tester);
  });

  testWidgets('loads a glTF model with separate files', (tester) async {
    await loadViewer(
      tester,
      modelPath: DemoAssets.toothGltf,
      resources: DemoAssets.toothGltfResources,
    );
  });

  testWidgets('closes a view while a part shows an override', (tester) async {
    await loadViewer(
      tester,
      initialMaterialOverrides: [
        MaterialOverride(name: 'Teeth_Lower_8', color: [1, 0, 0, 1]),
      ],
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));

    await loadViewer(tester);
  });

  testWidgets('resets overrides and textures while they are visible',
      (tester) async {
    final controller = await loadViewer(tester);
    final texture =
        (await rootBundle.load(DemoAssets.teethTexture)).buffer.asUint8List();

    await controller
        .setEntityMaterial(name: 'Teeth_Lower_8', color: [1, 0, 0, 1]);
    await controller.setEntityTexture(name: 'Teeth_Lower_8', bytes: texture);
    await tester.pump(const Duration(milliseconds: 500));
    await controller.resetEntityTexture('Teeth_Lower_8');
    await controller.resetEntityMaterial('Teeth_Lower_8');
    await controller.setEntityMaterial(name: 'Teeth_Lower_9', metallic: 1);
    await controller.resetAllMaterialOverrides();
    await tester.pump(const Duration(seconds: 1));

    await controller.clearSelections();
  });

  testWidgets('survives views closed while still loading', (tester) async {
    // A timing probe: varied delays aim at different points of the load.
    for (var i = 0; i < 5; i++) {
      await tester.pumpWidget(host(const Interactive3d(
        modelPath: DemoAssets.toothGlb,
      )));
      await tester.pump(Duration(milliseconds: 50 + 100 * i));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 200));
    }

    await loadViewer(tester);
  });

  testWidgets('selects a part when tapped', (tester) async {
    final selected = Completer<void>();
    await loadViewer(
      tester,
      onSelectionChanged: (entities) {
        if (entities.isNotEmpty && !selected.isCompleted) selected.complete();
      },
    );

    // The default framing puts a part of the tooth model at the centre.
    await tester.tapAt(tester.getCenter(find.byType(Interactive3d)));
    await pumpUntil(tester, selected, timeout: const Duration(seconds: 10));
  }, skip: !isAndroid); // iOS handles taps inside the native view.

  testWidgets('keeps rendering through a resize', (tester) async {
    final controller = await loadViewer(tester);

    await tester.pumpWidget(host(
      Interactive3d(controller: controller, modelPath: DemoAssets.toothGlb),
      size: const Size(480, 300),
    ));
    await tester.pump(const Duration(seconds: 1));

    await controller.zoomBy(0.25);
  }, skip: !isAndroid); // iOS resizes its native view itself.
}
