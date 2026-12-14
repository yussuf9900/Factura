import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:factura/design.dart';
import 'package:factura/invoice_export.dart';
import 'package:factura/invoices.dart';
import 'package:factura/models.dart';
import 'package:factura/photo_processing.dart';
import 'package:factura/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  late Directory directory;
  late FacturaStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('factura_test_');
    store = await FacturaStore.open(
      directory: directory,
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() async {
    await store.close();
    await directory.delete(recursive: true);
  });

  testWidgets('the invoice footer leaves space for the form on a phone', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(375, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: facturaTheme(Brightness.light),
        home: InvoiceEditor(store: store, products: [_item(id: 1)]),
      ),
    );
    await tester.pumpAndSettle();

    final form = tester.getRect(find.byType(ListView));
    final create = tester.getRect(
      find.widgetWithText(FilledButton, 'Créer la facture'),
    );
    expect(form.height, greaterThan(300));
    final customer = find.byType(TextFormField);
    expect(form.contains(tester.getCenter(customer)), isTrue);
    await tester.tap(customer);
    await tester.pump();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );
    expect(form.bottom, lessThan(create.top));
    expect(create.bottom, lessThanOrEqualTo(800));
  });

  test('compresses a real image and stores a square thumbnail', () async {
    final random = Random(7);
    final pixels = Uint8List.fromList(
      List.generate(1800 * 1600 * 3, (_) => random.nextInt(256)),
    );
    final png = img.encodePng(
      img.Image.fromBytes(width: 1800, height: 1600, bytes: pixels.buffer),
    );
    final source = await PhotoSource.read(png);
    expect(source.width, 1600);
    final prepared = await source.crop(150, 100, 1000);
    final image = img.decodeJpg(prepared.image)!;
    final thumb = img.decodeJpg(prepared.thumbnail)!;
    expect((image.width, image.height), (960, 960));
    expect((thumb.width, thumb.height), (320, 320));
    expect(prepared.image.length, lessThan(png.length));

    final id = await store.saveProduct(_item(), newPhoto: prepared);
    final saved = (await store.products()).single;
    expect(saved.id, id);
    expect(p.isRelative(saved.imagePath!), isTrue);
    expect(await store.thumbnail(saved.imagePath)!.exists(), isTrue);
    expect(await store.source(saved.imagePath)!.exists(), isTrue);
  });

  test(
    'defaults to no photos and preserves requested snapshots across restore',
    () async {
      final red = _photo(223);
      final blue = _photo(42);
      final productId = await store.saveProduct(_item(), newPhoto: red);
      final product = (await store.products()).single;
      final initialThumbnail = store.thumbnail(product.imagePath)!;
      final selection = [InvoiceSelection(productId, 2)];

      final normal = await store.createInvoice(
        customer: 'Aïda',
        selection: selection,
      );
      final illustrated = await store.createInvoice(
        customer: 'Aïda',
        selection: selection,
        includePhotos: true,
      );

      final (withoutLines, withoutImages) = await store.invoiceContent(
        normal.id,
      );
      expect(normal.includePhotos, isFalse);
      expect(withoutLines.single.imagePath, isNull);
      expect(withoutImages, isEmpty);
      final (withLines, withImages) = await store.invoiceContent(
        illustrated.id,
      );
      final frozen = store.photo(withLines.single.imagePath)!;
      expect(frozen.path, isNot(initialThumbnail.path));
      expect(withImages.values.single, orderedEquals(red.thumbnail));

      await store.saveProduct(_item(id: productId), newPhoto: blue);
      expect(await initialThumbnail.exists(), isFalse);
      final snapshotBytes = await store.createBackup();
      await store.deleteProduct(productId);
      expect(await frozen.exists(), isTrue);
      await store.deleteInvoice(illustrated.id);
      expect(await frozen.exists(), isFalse);

      await store.restoreBackup(snapshotBytes);
      final restored = (await store.products()).single;
      expect(
        await store.thumbnail(restored.imagePath)!.readAsBytes(),
        orderedEquals(blue.thumbnail),
      );
      final (restoredLines, restoredPhotos) = await store.invoiceContent(
        illustrated.id,
      );
      expect(restoredLines.single.total, 2400);
      expect(restoredPhotos.values.single, orderedEquals(red.thumbnail));

      final plainPdf = await buildInvoicePdf(
        normal,
        withoutLines,
        withoutImages,
      );
      final photoPdf = await buildInvoicePdf(
        illustrated,
        restoredLines,
        restoredPhotos,
      );
      final xObject = RegExp(r'/Subtype\s*/Image\b');
      expect(xObject.hasMatch(latin1.decode(plainPdf)), isFalse);
      expect(xObject.hasMatch(latin1.decode(photoPdf)), isTrue);

      await store.saveProduct(_item(id: productId));
      expect((await store.products()).single.imagePath, isNull);
      expect(await store.photo(restored.imagePath)!.exists(), isFalse);
      expect(
        await store.photo(restoredLines.single.imagePath)!.exists(),
        isTrue,
      );
    },
  );

  test(
    'rejects an invalid photo reference before replacing existing data',
    () async {
      await store.saveProduct(_item(), newPhoto: _photo(90));
      final backup = await store.createBackup();
      final payload = jsonDecode(utf8.decode(backup)) as Map;
      final rows = payload['tables']['products'] as List;
      rows.single['image_path'] = '../factura.sqlite';
      final invalid = Uint8List.fromList(utf8.encode(jsonEncode(payload)));

      await expectLater(store.restoreBackup(invalid), throwsFormatException);
      final product = (await store.products()).single;
      expect(product.name, 'Café');
      expect(await store.photo(product.imagePath)!.exists(), isTrue);
    },
  );

  test(
    'migrates existing products and invoices with nullable photo paths',
    () async {
      final legacyDirectory = await directory.createTemp('legacy_');
      final legacy = await databaseFactoryFfi.openDatabase(
        p.join(legacyDirectory.path, 'factura.sqlite'),
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE products (id INTEGER PRIMARY KEY, name TEXT, price INTEGER, kind TEXT)',
            );
            await db.execute(
              'CREATE TABLE invoices (id INTEGER PRIMARY KEY, customer TEXT, created_at INTEGER)',
            );
            await db.execute(
              'CREATE TABLE invoice_lines (id INTEGER PRIMARY KEY, invoice_id INTEGER, name TEXT, price INTEGER, quantity INTEGER)',
            );
            await db.insert('products', {
              'id': 1,
              'name': 'Café',
              'price': 1200,
              'kind': 'product',
            });
            await db.insert('invoices', {
              'id': 1,
              'customer': 'Aïda',
              'created_at': 0,
            });
            await db.insert('invoice_lines', {
              'id': 1,
              'invoice_id': 1,
              'name': 'Café',
              'price': 1200,
              'quantity': 2,
            });
          },
        ),
      );
      await legacy.close();
      final migrated = await FacturaStore.open(
        directory: legacyDirectory,
        factory: databaseFactoryFfi,
      );
      expect((await migrated.products()).single.imagePath, isNull);
      expect((await migrated.invoices()).single.includePhotos, isFalse);
      final (lines, photos) = await migrated.invoiceContent(1);
      expect(lines.single.total, 2400);
      expect(lines.single.imagePath, isNull);
      expect(photos, isEmpty);
      await migrated.close();
    },
  );
}

Product _item({int? id}) =>
    Product(id: id, name: 'Café', price: 1200, kind: ProductKind.product);

PreparedPhoto _photo(int red) {
  final source = img.Image(width: 16, height: 16);
  img.fill(source, color: img.ColorRgb8(red, 12, 100));
  final jpeg = img.encodeJpg(source);
  return PreparedPhoto(jpeg, jpeg, jpeg);
}
