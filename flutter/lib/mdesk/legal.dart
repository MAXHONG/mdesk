import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const mdeskPrivacyAsset = 'assets/mdesk_privacy.txt';
const mdeskTermsAsset = 'assets/mdesk_terms.txt';
const mdeskServerOffer =
    'https://github.com/MAXHONG/mdesk-server/blob/feature/mdesk-1.0/docs/operator.md';
const mdeskCopyright =
    'RustDesk © 2026 Purslane Tech Pte. Ltd. & contributors\n'
    'MDesk · MAXHONG · 2026-12-20 · AGPL-3.0';

String mdeskLicenseLabel(BuildContext context) =>
    'AGPL-3.0 · ${MaterialLocalizations.of(context).viewLicensesButtonLabel}';

// Flutter collects SDK and Dart notices separately. Load native notices only
// when the user opens the license viewer, including on an offline device.
void registerMDeskLicenses() {
  LicenseRegistry.addLicense(() async* {
    final data = await rootBundle.loadString('assets/mdesk_notices.txt');
    for (final block in data.replaceAll('\r\n', '\n').split(
          '\n\n===== MDesk notice =====\n\n',
        )) {
      final line = block.indexOf('\n');
      if (line < 1) {
        throw const FormatException('Missing MDesk notice heading');
      }
      yield LicenseEntryWithLineBreaks(
        block.substring(0, line).split(' | '),
        block.substring(line + 1),
      );
    }
  });
}

void showMDeskLicenses(BuildContext context) {
  showLicensePage(
    context: context,
    applicationName: 'MDesk',
    applicationLegalese: Localizations.localeOf(context).languageCode == 'zh'
        ? '$mdeskCopyright\n可按许可再分发。除法律规定或另有约定外，不提供担保。'
        : '$mdeskCopyright\nRedistribution permitted under the license. '
            'No warranty except as required by law or agreed in writing.',
  );
}

Future<void> showMDeskDocument(
    BuildContext context, String title, String asset) async {
  final data = await rootBundle.loadString(asset);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(child: SelectableText(data)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(MaterialLocalizations.of(ctx).closeButtonLabel),
        ),
      ],
    ),
  );
}
