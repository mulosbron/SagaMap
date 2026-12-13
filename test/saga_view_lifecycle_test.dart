import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_map/saga_map.dart';

/// T-16: four defects that all need a *change* mid-test rather than a static
/// build — a swapped controller, a header, the tail of the map.

const _config = SagaMapConfig.defaultConfig;
const _levelsPerChunk = 10;
const _chunkExtent = 600.0;
const _generator = SagaMapLevelGenerator();

SagaInfiniteMapController _mapController({int seed = 5, int chunks = 3}) {
  return SagaInfiniteMapController(
    sectionsPerChunk: _levelsPerChunk,
    initialChunkCount: chunks,
    chunkLoader: (chunkIndex, sectionsPerChunk) => _generator.generateLevels(
      globalSeed: seed,
      config: _config,
      startLevelId: chunkIndex * sectionsPerChunk,
      count: sectionsPerChunk,
    ),
  );
}

void main() {
  double offsetOf(WidgetTester tester) =>
      tester.widget<Scrollable>(find.byType(Scrollable)).controller!.offset;

  Widget buildView({
    required SagaInfiniteMapController controller,
    SagaMapCameraController? camera,
    double headerExtent = 0,
    bool withHeaders = false,
  }) {
    return MaterialApp(
      home: Scaffold(
        body: SagaInfiniteMapView(
          controller: controller,
          cameraController: camera,
          chunkExtent: _chunkExtent,
          chunkSpanNormalized: _config.spanForLevelCount(_levelsPerChunk),
          lateralBounds: _config.lateralBounds,
          biomeThemeResolver: const DefaultSagaBiomeThemeResolver(),
          responsiveResolver: SagaResponsiveResolver(
            config: SagaMapResponsiveConfig.defaults.copyWith(
              nodeSpacingPolicy: const SagaMapValuePolicy.all(1.0),
            ),
          ),
          episodeHeaderExtent: headerExtent,
          chunkEpisodeHeaderBuilder: withHeaders
              ? (context, chunk) => SizedBox(
                    height: headerExtent,
                    child: Text('Episode ${chunk.chunkIndex}'),
                  )
              : null,
          nodeBuilder: (context, level, layout) =>
              SizedBox.expand(key: ValueKey('node-${level.id}')),
        ),
      ),
    );
  }

  testWidgets('a swapped camera controller is attached, not ignored',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    final first = SagaMapCameraController();
    final second = SagaMapCameraController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final controller = _mapController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(buildView(controller: controller, camera: first));
    await tester.pumpAndSettle();
    expect(first.isAttached, isTrue);

    await tester.pumpWidget(buildView(controller: controller, camera: second));
    await tester.pumpAndSettle();

    // The old handle stops working and the new one starts: a camera that
    // reports success by returning is the worst kind of no-op.
    expect(first.isAttached, isFalse);
    expect(second.isAttached, isTrue);

    await second.scrollToPathPosition(20, duration: Duration.zero);
    await tester.pumpAndSettle();
    expect(offsetOf(tester), greaterThan(0));
  });

  testWidgets('headers are counted in every scroll target', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    const headerExtent = 80.0;
    final camera = SagaMapCameraController();
    addTearDown(camera.dispose);
    final controller = _mapController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(buildView(
      controller: controller,
      camera: camera,
      headerExtent: headerExtent,
      withHeaders: true,
    ));
    await tester.pumpAndSettle();

    // Asserted against where node 20 actually lands, not against the formula:
    // the point is that the camera and the layout agree. Without counting the
    // headers the camera stops short by one header per chunk.
    await camera.scrollToPathPosition(20,
        alignment: 0, duration: Duration.zero);
    await tester.pumpAndSettle();

    final withHeaders =
        tester.getTopLeft(find.byKey(const ValueKey('node-20')));

    // The same map with no headers at all: node 20 lands in the same place
    // relative to the viewport, which is the whole claim.
    final bare = _mapController();
    addTearDown(bare.dispose);
    final bareCamera = SagaMapCameraController();
    addTearDown(bareCamera.dispose);

    await tester.pumpWidget(buildView(controller: bare, camera: bareCamera));
    await tester.pumpAndSettle();
    await bareCamera.scrollToPathPosition(20,
        alignment: 0, duration: Duration.zero);
    await tester.pumpAndSettle();

    final without = tester.getTopLeft(find.byKey(const ValueKey('node-20')));

    // A-05.01: the tolerance used to be exactly `headerExtent`, which is
    // exactly the error the defect produced — the test could not fail. One
    // pixel is the real claim: the camera lands node 20 in the same place
    // whether or not the map has headers.
    expect(withHeaders.dy, closeTo(without.dy, 1.0));
  });

  testWidgets('a controller swap does not render the previous world',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    final first = _mapController(seed: 5);
    final second = _mapController(seed: 777);
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    await tester.pumpWidget(buildView(controller: first));
    await tester.pumpAndSettle();

    SagaChunkContext? contextOf(WidgetTester t) => t
        .widgetList<MapChunkWidget>(find.byType(MapChunkWidget))
        .first
        .chunkContext;

    final before = contextOf(tester)!.levels.map((l) => l.position).toList();

    await tester.pumpWidget(buildView(controller: second));
    await tester.pumpAndSettle();

    final after = contextOf(tester)!.levels.map((l) => l.position).toList();

    // The cache is keyed by chunk index alone, so a new seed at the same index
    // would otherwise keep painting the old world's node positions.
    expect(after, isNot(equals(before)));
    expect(after, equals(second.chunkLevels(0).map((l) => l.position)));
  });

  test('the last level of the last chunk still has a pose', () {
    // The final point has no segment leaving it, so the character used to
    // vanish standing exactly on it — while ownsPathPosition still claimed the
    // position, so no other chunk drew it either.
    final levels = _generator.generateLevels(
      globalSeed: 5,
      config: _config,
      startLevelId: 0,
      count: _levelsPerChunk,
    );
    final context = SagaMapRenderContext(
      levels: levels,
      chunkIndex: 0,
      chunkSize: const SagaSize(width: 400, height: _chunkExtent),
      chunkSpanNormalized: _config.spanForLevelCount(_levelsPerChunk),
      layout: const SagaResponsiveResolver().resolveForWidth(400),
    );

    final lastId = levels.last.id.toDouble();
    expect(context.ownsPathPosition(lastId), isTrue);
    expect(context.poseAtPathPosition(lastId), isNotNull);
    expect(context.characterPixel(lastId), isNotNull);

    // And one level short of it, which always worked, still does.
    expect(context.poseAtPathPosition(lastId - 1), isNotNull);
  });

  testWidgets('A-11 — a swapped controller starts its world with a clean slate',
      (tester) async {
    // `77b98ca` cleared the context caches on a controller swap and left three
    // marks standing. In the second world `onLevelReached` stayed silent for
    // every level the first world had already passed, `onChunkEnter` decided
    // against a stale last index, and the opening scroll — already "done" —
    // never ran again.
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    SagaInfiniteMapController makeController(int seed) =>
        SagaInfiniteMapController(
          sectionsPerChunk: _levelsPerChunk,
          initialChunkCount: 4,
          chunkLoader: (chunkIndex, sectionsPerChunk) =>
              _generator.generateLevels(
            globalSeed: seed,
            config: _config,
            startLevelId: chunkIndex * sectionsPerChunk,
            count: sectionsPerChunk,
          ),
        );

    final first = makeController(5);
    addTearDown(first.dispose);
    final second = makeController(99);
    addTearDown(second.dispose);

    final reached = <int>[];
    final entered = <int>[];
    var controller = first;
    var pathPosition = 0.0;

    Widget build() => MaterialApp(
          home: Scaffold(
            body: SagaInfiniteMapView(
              controller: controller,
              chunkExtent: 600,
              chunkSpanNormalized: _config.spanForLevelCount(_levelsPerChunk),
              biomeThemeResolver: const DefaultSagaBiomeThemeResolver(),
              pathProgressPosition: pathPosition,
              onLevelReached: (level) => reached.add(level.id),
              onChunkEnter: (c) => entered.add(c.chunkIndex),
              nodeBuilder: (context, level, layout) => const SizedBox.shrink(),
            ),
          ),
        );

    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    // The first observation only establishes a baseline — opening the map at
    // level 30 is not the player reaching level 30 — so walking takes two
    // moves: one to set the mark, one to cross it.
    pathPosition = 5;
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
    pathPosition = 12;
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -1300));
    await tester.pumpAndSettle();

    expect(reached, isNotEmpty, reason: 'the first world must report progress');
    reached.clear();
    entered.clear();

    // A new world, on the same view.
    controller = second;
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    // Level 12 was passed in the *previous* world. In this one it has never
    // been reached, so crossing it must be announced.
    pathPosition = 0;
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();
    pathPosition = 12;
    await tester.pumpWidget(build());
    await tester.pumpAndSettle();

    expect(
      reached,
      isNotEmpty,
      reason: 'onLevelReached stayed silent: the high-water mark survived the '
          'controller swap',
    );
  });

  testWidgets(
      'swapping to an already-initialized controller applies opening scroll',
      (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);

    final first = _mapController(seed: 5, chunks: 5);
    final second = _mapController(seed: 99, chunks: 5);
    addTearDown(first.dispose);
    addTearDown(second.dispose);

    // Pre-initialize the second controller before it is mounted into the view.
    await second.initialize();
    expect(second.loadedChunkCount, 5);

    Widget buildWith(SagaInfiniteMapController controller,
            {double? initialPathPosition}) =>
        MaterialApp(
          home: Scaffold(
            body: SagaInfiniteMapView(
              controller: controller,
              chunkExtent: _chunkExtent,
              chunkSpanNormalized: _config.spanForLevelCount(_levelsPerChunk),
              lateralBounds: _config.lateralBounds,
              biomeThemeResolver: const DefaultSagaBiomeThemeResolver(),
              initialPathPosition: initialPathPosition,
              nodeBuilder: (context, level, layout) =>
                  SizedBox.expand(key: ValueKey('node-${level.id}')),
            ),
          ),
        );

    await tester.pumpWidget(buildWith(first, initialPathPosition: 0));
    await tester.pumpAndSettle();
    expect(offsetOf(tester), 0);

    await tester.pumpWidget(buildWith(second, initialPathPosition: 25));
    await tester.pumpAndSettle();

    expect(offsetOf(tester), greaterThan(0));
  });
}
