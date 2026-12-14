import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:factura/design.dart';
import 'package:factura/invoice_export.dart';
import 'package:factura/models.dart';
import 'package:factura/photo_processing.dart';
import 'package:factura/profile.dart';
import 'package:factura/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory directory;
  late FacturaStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('factura_profile_test_');
    store = await FacturaStore.open(
      directory: directory,
      factory: databaseFactoryFfiNoIsolate,
    );
  });

  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  test('saves, backs up, restores, and cleans up company profile and logo', () async {
    expect((await store.companyProfile()).isEmpty, isTrue);

    final firstLogo = _logo(37, 59, 180);
    final saved = await store.saveCompanyProfile(
      const CompanyProfile(
        name: 'Atelier Koffi SARL',
        tagline: 'Services numériques',
        phone: '+225 07 00 00 00 00',
        email: 'contact@koffi.example',
        address: 'Cocody, Abidjan',
        website: 'www.koffi.example',
        taxId: 'RCCM CI-ABJ-2026-B-01234',
        footerNote: 'Merci pour votre confiance',
      ),
      newLogo: firstLogo,
    );

    expect(saved.name, 'Atelier Koffi SARL');
    expect(saved.logoPath, isNotNull);
    final firstLogoFile = store.logo(saved.logoPath)!;
    expect(await firstLogoFile.exists(), isTrue);
    expect(
      await store.companyLogoBytes(saved),
      orderedEquals(firstLogo.thumbnail),
    );

    // Backup & restore roundtrip
    final productId = await store.saveProduct(
      const Product(name: 'Audit', price: 25000, kind: ProductKind.service),
    );
    final invoice = await store.createInvoice(
      customer: 'Moussa',
      selection: [InvoiceSelection(productId, 1)],
    );
    final backupBytes = await store.createBackup();

    // Clear company profile locally and verify old logo file is cleaned up
    await store.saveCompanyProfile(CompanyProfile.empty);
    expect((await store.companyProfile()).isEmpty, isTrue);
    expect(await firstLogoFile.exists(), isFalse);

    // Restore backup and verify company profile + logo return intact
    await store.restoreBackup(backupBytes);
    final restored = await store.companyProfile();
    expect(restored.name, 'Atelier Koffi SARL');
    expect(restored.taxId, 'RCCM CI-ABJ-2026-B-01234');
    expect(restored.footerNote, 'Merci pour votre confiance');
    expect(restored.logoPath, isNotNull);
    final restoredLogo = await store.companyLogoBytes(restored);
    expect(restoredLogo, orderedEquals(firstLogo.thumbnail));

    // PDF includes logo image XObject when companyLogo is passed
    final (lines, _) = await store.invoiceContent(invoice.id);
    final pdfWithCompany = await buildInvoicePdf(
      invoice,
      lines,
      const {},
      company: restored,
      companyLogo: restoredLogo,
    );
    final xObject = RegExp(r'/Subtype\s*/Image\b');
    expect(xObject.hasMatch(latin1.decode(pdfWithCompany)), isTrue);
  });

  test('rejects invalid company logo path in backup payload', () async {
    await store.saveCompanyProfile(
      const CompanyProfile(name: 'Studio Nord'),
      newLogo: _logo(10, 80, 70),
    );
    final backup = await store.createBackup();
    final payload = jsonDecode(utf8.decode(backup)) as Map<String, dynamic>;
    (payload['company'] as Map<String, dynamic>)['logo_path'] =
        '../factura.sqlite';
    final invalid = Uint8List.fromList(utf8.encode(jsonEncode(payload)));

    await expectLater(store.restoreBackup(invalid), throwsFormatException);
    expect((await store.companyProfile()).name, 'Studio Nord');
  });

  testWidgets('ProfileView saves edited company details', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(480, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    CompanyProfile? lastSaved;

    await tester.pumpWidget(
      MaterialApp(
        theme: facturaTheme(Brightness.light),
        home: Scaffold(
          body: ProfileView(
            store: store,
            profile: CompanyProfile.empty,
            onSaved: (profile) => lastSaved = profile,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Nom de l’entreprise'),
      'Maison Diallo',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Téléphone'),
      '+221 77 000 00 00',
    );
    await tester.pump();

    final saveButton = find.widgetWithText(
      FilledButton,
      'Enregistrer le profil',
    );
    expect(saveButton, findsOneWidget);
    await tester.ensureVisible(saveButton);
    await tester.pump();
    await tester.tap(saveButton);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pumpAndSettle();

    expect(lastSaved?.name, 'Maison Diallo');
    expect(lastSaved?.phone, '+221 77 000 00 00');
    final persisted = await tester.runAsync(store.companyProfile);
    expect(persisted?.name, 'Maison Diallo');
    expect(persisted?.phone, '+221 77 000 00 00');
  });
}

PreparedPhoto _logo(int r, int g, int b) {
  final image = img.Image(width: 32, height: 32);
  img.fill(image, color: img.ColorRgb8(r, g, b));
  final jpeg = img.encodeJpg(image);
  return PreparedPhoto(jpeg, jpeg, jpeg);
}
