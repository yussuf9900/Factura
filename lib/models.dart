typedef RowData = Map<String, Object?>;

enum ProductKind {
  product('Produit'),
  service('Service');

  const ProductKind(this.label);
  final String label;
}

class Product {
  const Product({
    required this.name,
    required this.price,
    required this.kind,
    this.id,
    this.imagePath,
  });

  Product.fromRow(RowData row)
    : id = row['id'] as int,
      name = row['name'] as String,
      price = row['price'] as int,
      kind = ProductKind.values.byName(row['kind'] as String),
      imagePath = row['image_path'] as String?;

  final int? id;
  final String name;
  final int price;
  final ProductKind kind;
  final String? imagePath;
}

class Invoice {
  Invoice.fromRow(RowData row)
    : id = row['id'] as int,
      customer = row['customer'] as String,
      date = DateTime.fromMillisecondsSinceEpoch(row['created_at'] as int),
      includePhotos = row['include_photos'] == 1;

  final int id;
  final String customer;
  final DateTime date;
  final bool includePhotos;
  String get number => id.toString().padLeft(4, '0');
}

class InvoiceLine {
  InvoiceLine.fromRow(RowData row)
    : name = row['name'] as String,
      price = row['price'] as int,
      quantity = row['quantity'] as int,
      imagePath = row['image_path'] as String?;

  final String name;
  final int price;
  final int quantity;
  final String? imagePath;
  int get total => price * quantity;
}

class InvoiceSelection {
  const InvoiceSelection(this.productId, this.quantity);

  final int productId;
  final int quantity;
}

class CompanyProfile {
  const CompanyProfile({
    this.name = '',
    this.tagline = '',
    this.phone = '',
    this.email = '',
    this.address = '',
    this.website = '',
    this.taxId = '',
    this.footerNote = '',
    this.logoPath,
  });

  factory CompanyProfile.fromJson(Map<String, Object?> json) => CompanyProfile(
    name: (json['name'] as String? ?? '').trim(),
    tagline: (json['tagline'] as String? ?? '').trim(),
    phone: (json['phone'] as String? ?? '').trim(),
    email: (json['email'] as String? ?? '').trim(),
    address: (json['address'] as String? ?? '').trim(),
    website: (json['website'] as String? ?? '').trim(),
    taxId: (json['tax_id'] as String? ?? '').trim(),
    footerNote: (json['footer_note'] as String? ?? '').trim(),
    logoPath: json['logo_path'] as String?,
  );

  static const empty = CompanyProfile();

  final String name;
  final String tagline;
  final String phone;
  final String email;
  final String address;
  final String website;
  final String taxId;
  final String footerNote;
  final String? logoPath;

  bool get isEmpty =>
      name.isEmpty &&
      tagline.isEmpty &&
      phone.isEmpty &&
      email.isEmpty &&
      address.isEmpty &&
      website.isEmpty &&
      taxId.isEmpty &&
      footerNote.isEmpty &&
      logoPath == null;

  bool get isNotEmpty => !isEmpty;

  CompanyProfile copyWith({
    String? name,
    String? tagline,
    String? phone,
    String? email,
    String? address,
    String? website,
    String? taxId,
    String? footerNote,
    String? logoPath,
    bool clearLogo = false,
  }) => CompanyProfile(
    name: name ?? this.name,
    tagline: tagline ?? this.tagline,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    address: address ?? this.address,
    website: website ?? this.website,
    taxId: taxId ?? this.taxId,
    footerNote: footerNote ?? this.footerNote,
    logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'tagline': tagline,
    'phone': phone,
    'email': email,
    'address': address,
    'website': website,
    'tax_id': taxId,
    'footer_note': footerNote,
    'logo_path': logoPath,
  };
}

String amount(int value) {
  final digits = value.toString();
  final formatted = digits.replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ' ',
  );
  return '$formatted F CFA';
}

String invoiceDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  return '$day/$month/${date.year}';
}
