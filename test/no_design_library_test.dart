@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saga_map/src/rendering/widgets/saga_loading_indicator.dart';

void main() {
  test('lib does not import a design library', () {
    final pattern = RegExp(
      r'package:(flutter/(material|cupertino)|material_ui/|cupertino_ui/)',
    );
    final sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.dart'))
        .toList();

    expect(sources, isNotEmpty);
    expect(
      [
        for (final file in sources)
          if (pattern.hasMatch(file.readAsStringSync())) file.path,
      ],
      isEmpty,
    );
  });

  testWidgets('loading indicator animates without a Material app',
      (tester) async {
    await tester.pumpWidget(
      const Center(child: SagaLoadingIndicator()),
    );

    double turns() => tester
        .widget<RotationTransition>(find.byType(RotationTransition))
        .turns
        .value;

    final before = turns();
    await tester.pump(const Duration(milliseconds: 200));

    expect(turns(), isNot(before));
    expect(
      tester.getSize(find.byType(SagaLoadingIndicator)),
      const Size.square(36),
    );
  });
}
