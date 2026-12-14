part of 'store.dart';

const maxBackupBytes = 64 * 1024 * 1024;
const _tableFields = {
  'products': ['id', 'name', 'price', 'kind', 'image_path'],
  'invoices': ['id', 'customer', 'created_at', 'include_photos'],
  'invoice_lines': [
    'id',
    'invoice_id',
    'name',
    'price',
    'quantity',
    'image_path',
  ],
};

extension FacturaBackups on FacturaStore {
  Future<Uint8List> createBackup() => _lock.synchronized(() async {
    final tables = {
      for (final table in _tableFields.keys) table: await _db.query(table),
    };
    final profile = await _readCompanyProfile();
    final photos = <String, Uint8List>{};
    var photoBytes = 0;
    for (final path in FacturaStore._photoPaths(
      tables['products']!,
      tables['invoice_lines']!,
      companyLogoPath: profile.logoPath,
    )) {
      final file = _file(path);
      photoBytes += await file.length();
      if (photoBytes > maxBackupBytes * 3 ~/ 4) {
        throw const FormatException('La sauvegarde dépasse 64 Mio.');
      }
      photos[path] = await file.readAsBytes();
    }
    return compute(_encodeBackup, (
      tables,
      photos,
      profile.isEmpty ? null : profile.toJson(),
    ));
  });

  Future<void> restoreBackup(Uint8List bytes) async {
    if (bytes.length > maxBackupBytes) {
      throw const FormatException('La sauvegarde dépasse 64 Mio.');
    }
    final (tables, photos, rawCompany) = await compute(_decodeBackup, bytes);
    await _lock.synchronized(() async {
      try {
        // Use fresh names so SQLite rollback always leaves the old files intact.
        final replacements = <String, String>{};
        for (final table in ['products', 'invoice_lines']) {
          for (final row in tables[table]!) {
            final oldPath = row['image_path'];
            if (oldPath is! String) continue;
            var newPath = replacements[oldPath];
            if (newPath == null) {
              final namespace = oldPath.split('/').first;
              newPath = '$namespace/${_id()}.jpg';
              await _write(newPath, photos[oldPath]!);
              if (table == 'products') {
                for (final type in ['source', 'thumb']) {
                  await _write(
                    FacturaStore._variant(newPath, type),
                    photos[FacturaStore._variant(oldPath, type)]!,
                  );
                }
              }
              replacements[oldPath] = newPath;
            }
            row['image_path'] = newPath;
          }
        }
        Map<String, Object?>? restoredCompany = rawCompany == null
            ? null
            : Map<String, Object?>.from(rawCompany);
        if (restoredCompany != null) {
          final oldLogo = restoredCompany['logo_path'];
          if (oldLogo is String) {
            final newLogo = 'company/${_id()}.jpg';
            await _write(newLogo, photos[oldLogo]!);
            for (final type in ['source', 'thumb']) {
              await _write(
                FacturaStore._variant(newLogo, type),
                photos[FacturaStore._variant(oldLogo, type)]!,
              );
            }
            restoredCompany['logo_path'] = newLogo;
          }
        }
        await _db.transaction((txn) async {
          await txn.delete('invoice_lines');
          await txn.delete('invoices');
          await txn.delete('products');
          for (final table in _tableFields.keys) {
            for (final row in tables[table]!) {
              await txn.insert(table, row);
            }
          }
          if (restoredCompany == null) {
            await txn.delete(
              'settings',
              where: 'key = ?',
              whereArgs: [FacturaStore.companyProfileKey],
            );
          } else {
            await txn.insert('settings', {
              'key': FacturaStore.companyProfileKey,
              'value': jsonEncode(restoredCompany),
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await txn.delete(
            'settings',
            where: 'key = ?',
            whereArgs: ['pending_photo'],
          );
        });
      } finally {
        await _cleanup();
      }
    });
  }
}

typedef _BackupData = (
  Map<String, List<RowData>>,
  Map<String, Uint8List>,
  Map<String, Object?>?,
);

const _companyFieldLimits = {
  'name': 120,
  'tagline': 120,
  'phone': 60,
  'email': 120,
  'address': 240,
  'website': 120,
  'tax_id': 120,
  'footer_note': 240,
};

Uint8List _encodeBackup(_BackupData data) {
  final (tables, photos, company) = data;
  final payload = <String, Object?>{
    'format': 'factura',
    'version': 1,
    'tables': tables,
    'photos': photos.map((path, bytes) => MapEntry(path, base64Encode(bytes))),
    'company': ?company,
  };
  final bytes = utf8.encode(jsonEncode(payload));
  if (bytes.length > maxBackupBytes) {
    throw const FormatException('La sauvegarde dépasse 64 Mio.');
  }
  return bytes;
}

_BackupData _decodeBackup(Uint8List bytes) {
  final root = jsonDecode(utf8.decode(bytes));
  const invalid = FormatException('Sauvegarde Factura incomplète ou invalide.');
  if (root is! Map<String, dynamic> ||
      root['format'] != 'factura' ||
      root['version'] != 1 ||
      root['tables'] is! Map<String, dynamic> ||
      root['photos'] is! Map<String, dynamic>) {
    throw invalid;
  }
  final tables = <String, List<RowData>>{};
  final ids = <String, Set<int>>{};
  final rawTables = root['tables'] as Map<String, dynamic>;
  final storedPhotos = root['photos'] as Map<String, dynamic>;

  for (final entry in _tableFields.entries) {
    final raw = rawTables[entry.key];
    if (raw is! List) throw invalid;
    final rows = <RowData>[];
    final seen = <int>{};
    for (final value in raw) {
      if (value is! Map<String, dynamic> ||
          value.length != entry.value.length ||
          !entry.value.every(value.containsKey)) {
        throw invalid;
      }
      final row = <String, Object?>{
        for (final key in entry.value) key: value[key],
      };
      final id = row['id'];
      if (id is! int || id <= 0 || !seen.add(id)) throw invalid;
      rows.add(row);
    }
    ids[entry.key] = seen;
    tables[entry.key] = rows;
  }

  bool integer(Object? value, int min, int max) =>
      value is int && value >= min && value <= max;
  bool text(Object? value) =>
      value is String && value.trim().isNotEmpty && value.length <= 120;
  bool validPath(Object? value, String namespace) =>
      value is String &&
      FacturaStore._isManaged(value) &&
      value.startsWith('$namespace/') &&
      value.split('.').length == 2;

  Map<String, Object?>? company;
  String? companyLogoPath;
  if (root.containsKey('company') && root['company'] != null) {
    final rawCompany = root['company'];
    if (rawCompany is! Map<String, dynamic>) throw invalid;
    final allowedKeys = {..._companyFieldLimits.keys, 'logo_path'};
    if (!rawCompany.keys.every(allowedKeys.contains)) throw invalid;
    final parsed = <String, Object?>{};
    for (final entry in _companyFieldLimits.entries) {
      final value = rawCompany[entry.key] ?? '';
      if (value is! String || value.length > entry.value) throw invalid;
      parsed[entry.key] = value.trim();
    }
    final logoPath = rawCompany['logo_path'];
    if (logoPath != null && !validPath(logoPath, 'company')) throw invalid;
    parsed['logo_path'] = logoPath;
    companyLogoPath = logoPath as String?;
    final profile = CompanyProfile.fromJson(parsed);
    if (profile.isNotEmpty) company = profile.toJson();
  }

  final invoicePhotos = <int, bool>{};
  for (final row in tables['invoices']!) {
    if (!text(row['customer']) ||
        !integer(row['created_at'], -8640000000000000, 8640000000000000) ||
        !integer(row['include_photos'], 0, 1)) {
      throw invalid;
    }
    invoicePhotos[row['id'] as int] = row['include_photos'] == 1;
  }
  for (final row in tables['products']!) {
    final path = row['image_path'];
    if (!text(row['name']) ||
        !integer(row['price'], 0, 999999999) ||
        !['product', 'service'].contains(row['kind']) ||
        (path != null && !validPath(path, 'products'))) {
      throw invalid;
    }
  }
  final nonemptyInvoices = <int>{};
  for (final row in tables['invoice_lines']!) {
    final invoiceId = row['invoice_id'];
    final path = row['image_path'];
    if (invoiceId is! int ||
        !ids['invoices']!.contains(invoiceId) ||
        !text(row['name']) ||
        !integer(row['price'], 0, 999999999) ||
        !integer(row['quantity'], 1, 999) ||
        (path != null &&
            (!validPath(path, 'invoices') ||
                invoicePhotos[invoiceId] != true))) {
      throw invalid;
    }
    nonemptyInvoices.add(invoiceId);
  }
  if (nonemptyInvoices.length != invoicePhotos.length) throw invalid;

  final paths = FacturaStore._photoPaths(
    tables['products']!,
    tables['invoice_lines']!,
    companyLogoPath: companyLogoPath,
  );
  if (storedPhotos.length != paths.length) throw invalid;
  final photos = <String, Uint8List>{};
  for (final path in paths) {
    final text = storedPhotos[path];
    if (text is! String || text.length > 6 * 1024 * 1024) throw invalid;
    final bytes = base64Decode(text);
    final decoder = img.JpegDecoder();
    final info = decoder.startDecode(bytes);
    final limit = path.endsWith('.source.jpg')
        ? 1600
        : (path.endsWith('.thumb.jpg') || path.startsWith('invoices/')
              ? 320
              : 960);
    if (info == null ||
        info.width <= 0 ||
        info.height <= 0 ||
        info.width > limit ||
        info.height > limit ||
        (!path.endsWith('.source.jpg') && info.width != info.height) ||
        decoder.decodeFrame(0) == null) {
      throw invalid;
    }
    photos[path] = bytes;
  }
  return (tables, photos, company);
}
