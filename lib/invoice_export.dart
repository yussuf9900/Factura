import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';

Future<Uint8List> buildInvoicePdf(
  Invoice invoice,
  List<InvoiceLine> lines,
  Map<String, Uint8List> images, {
  CompanyProfile? company,
  Uint8List? companyLogo,
}) async {
  final regular = await rootBundle.load('assets/fonts/DejaVuSans.ttf');
  final bold = await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf');
  final pdf = pw.Document(
    title: 'Facture ${invoice.number}',
    theme: pw.ThemeData.withFont(
      base: pw.Font.ttf(regular),
      bold: pw.Font.ttf(bold),
    ),
  );
  const ink = PdfColor.fromInt(0xff173a33);
  const muted = PdfColor.fromInt(0xff4a5779);
  const fineLine = PdfColor.fromInt(0xffd7e1dd);
  final showPhotos = images.isNotEmpty;
  final photos = images.map(
    (path, bytes) => MapEntry(path, pw.MemoryImage(bytes)),
  );
  final logoImage = companyLogo == null ? null : pw.MemoryImage(companyLogo);
  final total = lines.fold(0, (sum, line) => sum + line.total);
  final hasCompany =
      (company != null && company.isNotEmpty) || logoImage != null;

  pw.Widget cell(String text, {bool header = false, bool numeric = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: pw.Text(
          text,
          textAlign: numeric ? pw.TextAlign.right : pw.TextAlign.left,
          style: pw.TextStyle(
            fontSize: header ? 9 : 10,
            color: header ? PdfColors.white : PdfColors.black,
            fontWeight: header ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
        ),
      );

  final companyDetails = <String>[
    if (company != null) ...[
      if (company.address.isNotEmpty) company.address,
      if (company.phone.isNotEmpty && company.email.isNotEmpty)
        '${company.phone}  ·  ${company.email}'
      else if (company.phone.isNotEmpty)
        company.phone
      else if (company.email.isNotEmpty)
        company.email,
      if (company.website.isNotEmpty) company.website,
      if (company.taxId.isNotEmpty) company.taxId,
    ],
  ];

  final footerNote = company?.footerNote ?? '';

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(42),
      maxPages: lines.length + 3,
      footer: (context) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 10),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: fineLine, width: .5)),
        ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: footerNote.isEmpty
                  ? pw.SizedBox()
                  : pw.Text(
                      footerNote,
                      style: const pw.TextStyle(fontSize: 8.5, color: muted),
                    ),
            ),
            pw.SizedBox(width: 12),
            pw.Text(
              '${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 9, color: ink),
            ),
          ],
        ),
      ),
      build: (_) => [
        if (hasCompany) ...[
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                flex: 3,
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    if (logoImage != null) ...[
                      pw.ClipRRect(
                        horizontalRadius: 8,
                        verticalRadius: 8,
                        child: pw.SizedBox(
                          width: 54,
                          height: 54,
                          child: pw.Image(logoImage, fit: pw.BoxFit.cover),
                        ),
                      ),
                      pw.SizedBox(width: 12),
                    ],
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          if (company != null && company.name.isNotEmpty)
                            pw.Text(
                              company.name,
                              style: pw.TextStyle(
                                fontSize: 16,
                                fontWeight: pw.FontWeight.bold,
                                color: ink,
                              ),
                            ),
                          if (company != null && company.tagline.isNotEmpty) ...[
                            pw.SizedBox(height: 2),
                            pw.Text(
                              company.tagline,
                              style: const pw.TextStyle(
                                fontSize: 9.5,
                                color: muted,
                              ),
                            ),
                          ],
                          if (companyDetails.isNotEmpty) ...[
                            pw.SizedBox(height: 6),
                            for (final detail in companyDetails)
                              pw.Padding(
                                padding: const pw.EdgeInsets.only(bottom: 2),
                                child: pw.Text(
                                  detail,
                                  style: const pw.TextStyle(
                                    fontSize: 9,
                                    color: muted,
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 18),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'Facture ${invoice.number}',
                    style: pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: ink,
                    ),
                  ),
                  pw.SizedBox(height: 5),
                  pw.Text(
                    invoiceDate(invoice.date),
                    style: const pw.TextStyle(fontSize: 10.5, color: muted),
                  ),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Divider(color: fineLine, thickness: .8),
          pw.SizedBox(height: 14),
        ] else ...[
          pw.Text(
            'Facture ${invoice.number}',
            style: pw.TextStyle(
              fontSize: 28,
              fontWeight: pw.FontWeight.bold,
              color: ink,
            ),
          ),
          pw.SizedBox(height: 7),
          pw.Text(
            invoiceDate(invoice.date),
            style: const pw.TextStyle(fontSize: 11),
          ),
          pw.SizedBox(height: 22),
        ],
        pw.Text('Client', style: const pw.TextStyle(fontSize: 9, color: ink)),
        pw.Text(
          invoice.customer,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 20),
        pw.Table(
          columnWidths: {
            0: const pw.FlexColumnWidth(4.1),
            1: const pw.FlexColumnWidth(.7),
            2: const pw.FlexColumnWidth(2),
            3: const pw.FlexColumnWidth(2.1),
          },
          defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
          border: const pw.TableBorder(
            horizontalInside: pw.BorderSide(color: fineLine, width: .5),
          ),
          children: [
            pw.TableRow(
              repeat: true,
              decoration: const pw.BoxDecoration(color: ink),
              children: [
                cell('Article', header: true),
                cell('Qté', header: true, numeric: true),
                cell('Prix unitaire', header: true, numeric: true),
                cell('Montant', header: true, numeric: true),
              ],
            ),
            for (final line in lines)
              pw.TableRow(
                children: [
                  if (showPhotos)
                    pw.Row(
                      children: [
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(
                            vertical: 5,
                            horizontal: 8,
                          ),
                          child: pw.SizedBox(
                            width: 34,
                            height: 34,
                            child: photos.containsKey(line.imagePath)
                                ? pw.Image(
                                    photos[line.imagePath]!,
                                    fit: pw.BoxFit.cover,
                                  )
                                : null,
                          ),
                        ),
                        pw.Expanded(child: cell(line.name)),
                      ],
                    )
                  else
                    cell(line.name),
                  cell('${line.quantity}', numeric: true),
                  cell(amount(line.price), numeric: true),
                  cell(amount(line.total), numeric: true),
                ],
              ),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: const pw.BoxDecoration(color: ink),
            child: pw.Text(
              'Total  ${amount(total)}',
              style: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
          ),
        ),
      ],
    ),
  );
  return pdf.save();
}
