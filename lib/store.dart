import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:synchronized/synchronized.dart';

import 'models.dart';
import 'photo_processing.dart';

part 'backup.dart';

class FacturaStore {
  FacturaStore._(this._db, this._root);

  final Database _db;
  final Directory _root;
  final _lock = Lock();
  final _random = Random.secure();
  static const companyProfileKey = 'company_profile';
  static final _assetPath = RegExp(
    r'^(?:(?:products|company)/[a-f0-9]{32}(?:\.(?:source|thumb))?|invoices/[a-f0-9]{32})\.jpg$',
  );

  static Future<FacturaStore> open({
    Directory? directory,
    DatabaseFactory? factory,
  }) async {
    final root = directory ?? await getApplicationSupportDirectory();
    await root.create(recursive: true);
    final db = await (factory ?? databaseFactory).openDatabase(
      p.join(root.path, 'factura.sqlite'),
      options: OpenDatabaseOptions(
        version: 2,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE products (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL CHECK(length(name) BETWEEN 1 AND 120),
              price INTEGER NOT NULL CHECK(price BETWEEN 0 AND 999999999),
              kind TEXT NOT NULL CHECK(kind IN ('product', 'service')),
              image_path TEXT
            )
          ''');
          await db.execute('''
            CREATE TABLE invoices (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              customer TEXT NOT NULL CHECK(length(customer) BETWEEN 1 AND 120),
              created_at INTEGER NOT NULL,
              include_photos INTEGER NOT NULL DEFAULT 0
                CHECK(include_photos IN (0, 1))
            )
          ''');
          await db.execute('''
            CREATE TABLE invoice_lines (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              invoice_id INTEGER NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
              name TEXT NOT NULL CHECK(length(name) BETWEEN 1 AND 120),
              price INTEGER NOT NULL CHECK(price BETWEEN 0 AND 999999999),
              quantity INTEGER NOT NULL CHECK(quantity BETWEEN 1 AND 999),
              image_path TEXT
            )
          ''');
          await db.execute(
            'CREATE INDEX invoice_lines_invoice ON invoice_lines(invoice_id)',
          );
          await _createSettings(db);
        },
        onUpgrade: (db, old, _) async {
          if (old < 2) {
            await db.execute('ALTER TABLE products ADD COLUMN image_path TEXT');
            await db.execute('''
              ALTER TABLE invoices ADD COLUMN include_photos INTEGER
                NOT NULL DEFAULT 0 CHECK(include_photos IN (0, 1))
            ''');
            await db.execute(
              'ALTER TABLE invoice_lines ADD COLUMN image_path TEXT',
            );
            await _createSettings(db);
          }
        },
      ),
    );
    final store = FacturaStore._(db, root);
    await store._cleanup();
    return store;
  }

  static Future<void> _createSettings(Database db) => db.execute(
    'CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );

  Future<void> close() => _lock.synchronized(_db.close);

  Future<String?> setting(String key) => _lock.synchronized(() async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  });

  Future<void> setSetting(String key, String? value) =>
      _lock.synchronized(() async {
        if (value == null) {
          await _db.delete('settings', where: 'key = ?', whereArgs: [key]);
        } else {
          await _db.insert('settings', {
            'key': key,
            'value': value,
          }, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });

  Future<List<Product>> products() async => (await _db.query(
    'products',
    orderBy: 'name COLLATE NOCASE, id',
  )).map(Product.fromRow).toList();

  Future<List<Invoice>> invoices() async => (await _db.query(
    'invoices',
    orderBy: 'id DESC',
  )).map(Invoice.fromRow).toList();

  Future<CompanyProfile> companyProfile() =>
      _lock.synchronized(_readCompanyProfile);

  Future<CompanyProfile> _readCompanyProfile() async {
    final rows = await _db.query(
      'settings',
      where: 'key = ?',
      whereArgs: [companyProfileKey],
    );
    if (rows.isEmpty) return CompanyProfile.empty;
    try {
      final decoded = jsonDecode(rows.single['value'] as String);
      if (decoded is! Map) return CompanyProfile.empty;
      final profile = CompanyProfile.fromJson(decoded.cast<String, Object?>());
      final logo = profile.logoPath;
      if (logo != null && (!_isManaged(logo) || !logo.startsWith('company/'))) {
        return profile.copyWith(clearLogo: true);
      }
      return profile;
    } catch (_) {
      return CompanyProfile.empty;
    }
  }

  Future<CompanyProfile> saveCompanyProfile(
    CompanyProfile profile, {
    PreparedPhoto? newLogo,
  }) => _lock.synchronized(() async {
    final current = await _readCompanyProfile();
    var path = profile.logoPath;
    try {
      if (newLogo != null) {
        path = 'company/${_id()}.jpg';
        await _write(_variant(path, 'source'), newLogo.original);
        await _write(_variant(path, 'thumb'), newLogo.thumbnail);
        await _write(path, newLogo.image);
      } else if (path != null && path != current.logoPath) {
        throw StateError('Le logo a changé. Rouvrez le profil.');
      }

      String clip(String value, int max) {
        final trimmed = value.trim();
        return trimmed.length <= max ? trimmed : trimmed.substring(0, max);
      }

      final cleaned = CompanyProfile(
        name: clip(profile.name, 120),
        tagline: clip(profile.tagline, 120),
        phone: clip(profile.phone, 60),
        email: clip(profile.email, 120),
        address: clip(profile.address, 240),
        website: clip(profile.website, 120),
        taxId: clip(profile.taxId, 120),
        footerNote: clip(profile.footerNote, 240),
        logoPath: path,
      );
      if (cleaned.isEmpty) {
        await _db.delete(
          'settings',
          where: 'key = ?',
          whereArgs: [companyProfileKey],
        );
      } else {
        await _db.insert('settings', {
          'key': companyProfileKey,
          'value': jsonEncode(cleaned.toJson()),
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      return cleaned;
    } finally {
      await _cleanup();
    }
  });

  Future<Uint8List?> companyLogoBytes(CompanyProfile profile) =>
      _lock.synchronized(() async {
        final file = logoThumbnail(profile.logoPath);
        if (file == null || !await file.exists()) return null;
        return file.readAsBytes();
      });

  File? thumbnail(String? path) => _managedVariant(path, 'thumb', 'products/');
  File? source(String? path) => _managedVariant(path, 'source', 'products/');
  File? logo(String? path) => _managedFile(path, 'company/');
  File? logoThumbnail(String? path) =>
      _managedVariant(path, 'thumb', 'company/');
  File? logoSource(String? path) => _managedVariant(path, 'source', 'company/');

  File? _managedFile(String? path, String prefix) {
    if (path == null || !_isManaged(path) || !path.startsWith(prefix)) {
      return null;
    }
    return _file(path);
  }

  File? _managedVariant(String? path, String variant, String prefix) {
    if (path == null || !_isManaged(path) || !path.startsWith(prefix)) {
      return null;
    }
    return _file(_variant(path, variant));
  }

  File? photo(String? path) =>
      path == null || !_isManaged(path) ? null : _file(path);

  Future<int> saveProduct(Product product, {PreparedPhoto? newPhoto}) =>
      _lock.synchronized(() async {
        var path = product.imagePath;
        try {
          if (product.id == null || newPhoto != null) {
            path = null;
          } else if (path != null) {
            final rows = await _db.query(
              'products',
              columns: ['image_path'],
              where: 'id = ?',
              whereArgs: [product.id],
            );
            if (rows.isEmpty || rows.single['image_path'] != path) {
              throw StateError('La fiche a changé. Rouvrez le produit.');
            }
          }
          if (newPhoto != null) {
            path = 'products/${_id()}.jpg';
            await _write(_variant(path, 'source'), newPhoto.original);
            await _write(_variant(path, 'thumb'), newPhoto.thumbnail);
            await _write(path, newPhoto.image);
          }
          final row = {
            'name': product.name,
            'price': product.price,
            'kind': product.kind.name,
            'image_path': path,
          };
          final id = product.id;
          if (id == null) return await _db.insert('products', row);
          final changed = await _db.update(
            'products',
            row,
            where: 'id = ?',
            whereArgs: [id],
          );
          if (changed != 1) throw StateError('Produit introuvable.');
          return id;
        } finally {
          await _cleanup();
        }
      });

  Future<void> deleteProduct(int id) => _lock.synchronized(() async {
    await _db.delete('products', where: 'id = ?', whereArgs: [id]);
    await _cleanup();
  });

  Future<void> deleteInvoice(int id) => _lock.synchronized(() async {
    await _db.delete('invoices', where: 'id = ?', whereArgs: [id]);
    await _cleanup();
  });

  Future<Invoice> createInvoice({
    required String customer,
    required List<InvoiceSelection> selection,
    bool includePhotos = false,
  }) => _lock.synchronized(() async {
    if (selection.isEmpty) throw ArgumentError('La facture est vide.');
    final row = <String, Object?>{
      'customer': customer,
      'created_at': DateTime.now().millisecondsSinceEpoch,
      'include_photos': includePhotos ? 1 : 0,
    };
    try {
      final lines = <RowData>[];
      final snapshots = <String, String>{};
      for (final item in selection) {
        final rows = await _db.query(
          'products',
          where: 'id = ?',
          whereArgs: [item.productId],
        );
        if (rows.isEmpty) {
          throw StateError('Un article a été retiré du catalogue.');
        }
        final product = Product.fromRow(rows.single);
        String? snapshot;
        final path = product.imagePath;
        if (includePhotos && path != null) {
          snapshot = snapshots[path];
          if (snapshot == null) {
            final thumbnailFile = thumbnail(path);
            if (thumbnailFile == null) throw StateError('Photo introuvable.');
            snapshot = 'invoices/${_id()}.jpg';
            await _write(snapshot, await thumbnailFile.readAsBytes());
            snapshots[path] = snapshot;
          }
        }
        lines.add({
          'name': product.name,
          'price': product.price,
          'quantity': item.quantity,
          'image_path': snapshot,
        });
      }
      final id = await _db.transaction((txn) async {
        final id = await txn.insert('invoices', row);
        for (final line in lines) {
          await txn.insert('invoice_lines', {...line, 'invoice_id': id});
        }
        return id;
      });
      return Invoice.fromRow({...row, 'id': id});
    } finally {
      await _cleanup();
    }
  });

  Future<(List<InvoiceLine>, Map<String, Uint8List>)> invoiceContent(
    int id, {
    bool loadPhotos = true,
  }) => _lock.synchronized(() async {
    final lines = (await _db.query(
      'invoice_lines',
      where: 'invoice_id = ?',
      whereArgs: [id],
      orderBy: 'id',
    )).map(InvoiceLine.fromRow).toList();
    final images = <String, Uint8List>{};
    if (loadPhotos) {
      for (final line in lines) {
        final path = line.imagePath;
        if (path != null && !images.containsKey(path)) {
          if (!_isManaged(path) || !path.startsWith('invoices/')) {
            throw const FormatException('Photo de facture invalide.');
          }
          images[path] = await _file(path).readAsBytes();
        }
      }
    }
    return (lines, images);
  });

  String _id() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static String _variant(String path, String type) =>
      '${path.substring(0, path.length - 4)}.$type.jpg';

  static bool _isManaged(String value) {
    final match = _assetPath.matchAsPrefix(value);
    return match != null && match.end == value.length;
  }

  File _file(String path) =>
      File(p.joinAll([_root.path, 'photos', ...path.split('/')]));

  Future<void> _write(String path, Uint8List bytes) async {
    if (!_isManaged(path)) {
      throw const FormatException('Chemin photo invalide.');
    }
    final file = _file(path);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.part');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
  }

  static Set<String> _photoPaths(
    List<RowData> products,
    List<RowData> lines, {
    String? companyLogoPath,
  }) {
    return {
      for (final row in products)
        if (row['image_path'] case final String path when _isManaged(path)) ...[
          path,
          _variant(path, 'source'),
          _variant(path, 'thumb'),
        ],
      for (final row in lines)
        if (row['image_path'] case final String path when _isManaged(path))
          path,
      if (companyLogoPath != null &&
          _isManaged(companyLogoPath) &&
          companyLogoPath.startsWith('company/')) ...[
        companyLogoPath,
        _variant(companyLogoPath, 'source'),
        _variant(companyLogoPath, 'thumb'),
      ],
    };
  }

  Future<void> _cleanup() async {
    try {
      final profile = await _readCompanyProfile();
      final referenced = _photoPaths(
        await _db.query('products', columns: ['image_path']),
        await _db.query('invoice_lines', columns: ['image_path']),
        companyLogoPath: profile.logoPath,
      );
      final photosRoot = Directory(p.join(_root.path, 'photos'));
      if (await FileSystemEntity.type(photosRoot.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        return;
      }
      for (final namespace in ['products', 'invoices', 'company']) {
        final directory = Directory(p.join(photosRoot.path, namespace));
        if (await FileSystemEntity.type(directory.path, followLinks: false) !=
            FileSystemEntityType.directory) {
          continue;
        }
        await for (final file in directory.list(followLinks: false)) {
          if (file is! File) continue;
          final relative = '$namespace/${p.basename(file.path)}';
          final partial = relative.endsWith('.part');
          final asset = partial
              ? relative.substring(0, relative.length - 5)
              : relative;
          if (_isManaged(asset) && (partial || !referenced.contains(asset))) {
            try {
              await file.delete();
            } on FileSystemException {
              // Retry after the next write or startup.
            }
          }
        }
      }
    } on Exception {
      // Cleanup is best effort and must not report a committed write as failed.
    }
  }
}
