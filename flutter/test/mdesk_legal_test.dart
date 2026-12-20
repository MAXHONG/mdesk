import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/mdesk/legal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MDesk provides offline notices without the removed GPU plugin',
      (tester) async {
    registerMDeskLicenses();
    final entries =
        await tester.runAsync(() => LicenseRegistry.licenses.toList());
    final agpl = entries!.firstWhere((e) => e.packages.contains('MDesk'));
    final text = agpl.paragraphs.map((p) => p.text).join(' ');
    expect(text, contains('GNU AFFERO GENERAL PUBLIC LICENSE'));
    expect(text, contains('Remote Network Interaction'));
    final serial =
        entries.firstWhere((e) => e.packages.contains('serial-windows 0.4.0'));
    expect(serial.paragraphs.map((p) => p.text).join(' '),
        contains('2015 David Cuddeback'));
    final packages = entries.expand((e) => e.packages);
    expect(packages, contains('mac_address 1.1.7'));
    expect(packages.any((name) => name.startsWith('libwebm ')), isTrue);
    expect(
        packages.any((name) => name.startsWith('flutter_gpu_texture_renderer')),
        isFalse);
  });

  testWidgets('Both offline documents fit a narrow screen', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const documents = {
      mdeskPrivacyAsset: '个人信息收集与使用清单',
      mdeskTermsAsset: '开源权利',
    };
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
            builder: (context) => Column(children: [
                  for (final asset in documents.keys)
                    TextButton(
                      onPressed: () =>
                          showMDeskDocument(context, 'MDesk', asset),
                      child: Text(asset),
                    ),
                ])),
      ),
    ));
    for (final doc in documents.entries) {
      await tester.tap(find.text(doc.key));
      // Wait for the real asset load shared with the dialog.
      await tester.runAsync(() => rootBundle.loadString(doc.key));
      await tester.pumpAndSettle();
      final text = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(text.data, contains(doc.value));
      await tester.tap(find.byType(TextButton).last);
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText), findsNothing);
    }
  });
}
