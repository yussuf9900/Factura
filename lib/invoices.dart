import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import 'catalog.dart';
import 'design.dart';
import 'invoice_export.dart';
import 'models.dart';
import 'profile.dart';
import 'store.dart';

Future<bool> saveFile(String name, Uint8List bytes, String mimeType) async =>
    await FilePicker.saveFile(
      dialogTitle: 'Enregistrer le fichier',
      fileName: name,
      mimeType: mimeType,
      bytes: bytes,
    ) !=
    null;

class InvoicesView extends StatelessWidget {
  const InvoicesView({super.key, required this.invoices, required this.open});
  final List<Invoice> invoices;
  final ValueChanged<Invoice> open;

  @override
  Widget build(BuildContext context) {
    final count = invoices.length == 1
        ? '1 facture'
        : '${invoices.length} factures';
    return CustomScrollView(
      key: const PageStorageKey('factures'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          sliver: SliverToBoxAdapter(
            child: MotionIn(
              child: WorkspaceBanner(
                title: 'Factures',
                description: '$count dans votre historique',
                icon: Icons.receipt_long_outlined,
                tone: FacturaTone.jade,
              ),
            ),
          ),
        ),
        if (invoices.isEmpty)
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 100),
            sliver: SliverToBoxAdapter(
              child: MotionIn(
                order: 1,
                child: EmptyPanel(
                  title: 'Aucune facture',
                  description: 'Créez une facture à partir de votre catalogue.',
                  icon: Icons.receipt_outlined,
                  tone: FacturaTone.jade,
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            sliver: SliverList.separated(
              itemCount: invoices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, index) {
                final invoice = invoices[index];
                return MotionIn(
                  key: ValueKey(invoice.id),
                  order: index + 1,
                  child: FacturaSurface(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      leading: const ToneIcon(
                        icon: Icons.receipt_long_outlined,
                        tone: FacturaTone.jade,
                      ),
                      title: Text('Facture ${invoice.number}'),
                      subtitle: Text(
                        '${invoice.customer} · ${invoiceDate(invoice.date)}',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => open(invoice),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class InvoiceEditor extends StatefulWidget {
  const InvoiceEditor({super.key, required this.store, required this.products});
  final FacturaStore store;
  final List<Product> products;

  @override
  State<InvoiceEditor> createState() => _InvoiceEditorState();
}

class _InvoiceEditorState extends State<InvoiceEditor> {
  final _key = GlobalKey<FormState>();
  final _customer = TextEditingController();
  final _selection = <Product, int>{};
  bool _includePhotos = false;
  bool _busy = false;

  int get _total => _selection.entries.fold(
    0,
    (sum, line) => sum + line.key.price * line.value,
  );

  @override
  void dispose() {
    _customer.dispose();
    super.dispose();
  }

  void _adjust(Product product, int delta) {
    final next = (_selection[product] ?? 0) + delta;
    if (next > 999) return;
    setState(
      () => next <= 0 ? _selection.remove(product) : _selection[product] = next,
    );
  }

  Future<void> _select() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final product = await showModalBottomSheet<Product>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .65,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Text(
                  'Choisir un article',
                  style: Theme.of(sheet).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: widget.products.length,
                  itemBuilder: (_, index) {
                    final product = widget.products[index];
                    return ListTile(
                      leading: _thumb(product),
                      title: Text(product.name),
                      subtitle: Text(
                        '${product.kind.label} · ${amount(product.price)}',
                      ),
                      trailing: const Icon(Icons.add_circle_outline),
                      onTap: () => Navigator.pop(sheet, product),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted && product != null) _adjust(product, 1);
  }

  Widget _thumb(Product product) => SizedBox.square(
    dimension: 48,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: ProductPhoto(
        file: widget.store.thumbnail(product.imagePath),
        kind: product.kind,
      ),
    ),
  );

  Future<void> _save() async {
    if (!_key.currentState!.validate() || _selection.isEmpty) return;
    setState(() => _busy = true);
    try {
      final invoice = await widget.store.createInvoice(
        customer: _customer.text.trim(),
        selection: [
          for (final line in _selection.entries)
            InvoiceSelection(line.key.id!, line.value),
        ],
        includePhotos: _includePhotos,
      );
      if (mounted) Navigator.pop(context, invoice);
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          'Impossible de créer la facture. Vérifiez les articles et leurs photos.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Nouvelle facture')),
        body: ContentWidth(
          width: 680,
          child: Form(
            key: _key,
            child: ListView(
              padding: pagePadding,
              children: [
                MotionIn(
                  child: TextFormField(
                    controller: _customer,
                    enabled: !_busy,
                    maxLength: 120,
                    textInputAction: TextInputAction.done,
                    decoration: const InputDecoration(
                      labelText: 'Nom du client',
                      prefixIcon: Icon(Icons.person_outline_rounded),
                    ),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Saisissez le nom du client.'
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                Text('Articles', style: theme.textTheme.titleLarge),
                const SizedBox(height: 10),
                if (widget.products.isEmpty)
                  const EmptyPanel(
                    title: 'Catalogue vide',
                    description: 'Ajoutez d’abord un article au catalogue.',
                    icon: Icons.inventory_2_outlined,
                    tone: FacturaTone.cobalt,
                  ),
                for (final item in _selection.entries)
                  Padding(
                    key: ValueKey(item.key.id),
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MotionIn(
                      child: FacturaSurface(
                        padding: const EdgeInsets.fromLTRB(14, 9, 14, 4),
                        child: Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: _thumb(item.key),
                              title: Text(item.key.name),
                              subtitle: Text(amount(item.key.price)),
                            ),
                            const Divider(),
                            Wrap(
                              spacing: 4,
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Text(
                                    amount(item.key.price * item.value),
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip:
                                          'Retirer une unité de ${item.key.name}',
                                      onPressed: _busy
                                          ? null
                                          : () => _adjust(item.key, -1),
                                      icon: const Icon(
                                        Icons.remove_circle_outline_rounded,
                                      ),
                                    ),
                                    Text(
                                      '${item.value}',
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    IconButton(
                                      tooltip:
                                          'Ajouter une unité de ${item.key.name}',
                                      onPressed: _busy || item.value == 999
                                          ? null
                                          : () => _adjust(item.key, 1),
                                      icon: const Icon(
                                        Icons.add_circle_outline_rounded,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _busy || widget.products.isEmpty ? null : _select,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Ajouter un article'),
                ),
                const SizedBox(height: 16),
                MotionIn(
                  order: 2,
                  child: FacturaSurface(
                    child: SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      title: const Text(
                        'Inclure les photos dans le PDF et le PNG',
                      ),
                      subtitle: const Text(
                        'Les copies seront conservées avec la facture.',
                      ),
                      value: _includePhotos,
                      onChanged: _busy
                          ? null
                          : (enabled) =>
                                setState(() => _includePhotos = enabled),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: keyboardOpen
            ? null
            : Material(
                color: theme.colorScheme.surface,
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: ContentWidth(
                    width: 640,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Total',
                                style: theme.textTheme.labelLarge,
                              ),
                            ),
                            Flexible(
                              flex: 3,
                              child: AnimatedSwitcher(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 190),
                                child: Text(
                                  amount(_total),
                                  key: ValueKey(_total),
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                  textAlign: TextAlign.end,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        FilledButton.icon(
                          onPressed: _busy || _selection.isEmpty ? null : _save,
                          icon: const Icon(Icons.check_rounded),
                          label: Text(
                            _busy ? 'Enregistrement…' : 'Créer la facture',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

class InvoiceDetails extends StatefulWidget {
  const InvoiceDetails({super.key, required this.store, required this.invoice});

  final FacturaStore store;
  final Invoice invoice;

  @override
  State<InvoiceDetails> createState() => _InvoiceDetailsState();
}

class _InvoiceDetailsState extends State<InvoiceDetails> {
  late final _content = _load();
  late bool _includePhotos = widget.invoice.includePhotos;
  bool _busy = false;

  Future<(List<InvoiceLine>, CompanyProfile)> _load() async {
    final (lines, _) = await widget.store.invoiceContent(
      widget.invoice.id,
      loadPhotos: false,
    );
    final profile = await widget.store.companyProfile();
    return (lines, profile);
  }

  Future<void> _export({required bool png}) async {
    setState(() => _busy = true);
    try {
      final (lines, photos) = await widget.store.invoiceContent(
        widget.invoice.id,
        loadPhotos: _includePhotos,
      );
      final profile = await widget.store.companyProfile();
      final logo = await widget.store.companyLogoBytes(profile);
      final pdf = await buildInvoicePdf(
        widget.invoice,
        lines,
        photos,
        company: profile,
        companyLogo: logo,
      );
      final name = 'facture-${widget.invoice.number}';
      if (png) {
        var page = 0;
        await for (final raster in Printing.raster(pdf, dpi: 144)) {
          if (!mounted) return;
          final bytes = await raster.toPng();
          page++;
          if (!await saveFile('$name-page-$page.png', bytes, 'image/png')) {
            return;
          }
        }
        if (page == 0) throw StateError('Aucune page à exporter.');
      } else {
        if (!await saveFile('$name.pdf', pdf, 'application/pdf')) return;
      }
      if (mounted) showMessage(context, 'Export enregistré.');
    } catch (_) {
      if (mounted) showMessage(context, 'Impossible d’exporter la facture.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirmAction(
          context,
          title: 'Supprimer cette facture ?',
          message: 'Les données et les copies de photos de cette facture seront supprimées de Factura.',
          action: 'Supprimer',
        ) ||
        !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.store.deleteInvoice(widget.invoice.id);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Impossible de supprimer cette facture.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text('Facture ${widget.invoice.number}'),
        actions: [
          IconButton(
            onPressed: _busy ? null : _delete,
            tooltip: 'Supprimer la facture',
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _content,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Impossible de charger la facture.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (lines, profile) = snapshot.requireData;
          final total = lines.fold(0, (sum, line) => sum + line.total);
          final largeText = MediaQuery.textScalerOf(context).scale(16) >= 22;
          final companyContact = [
            if (profile.phone.isNotEmpty) profile.phone,
            if (profile.email.isNotEmpty) profile.email,
            if (profile.address.isNotEmpty) profile.address,
          ].join(' · ');
          return ContentWidth(
            width: 680,
            child: ListView(
              padding: pagePadding,
              children: [
                MotionIn(
                  child: WorkspaceBanner(
                    title: amount(total),
                    description:
                        '${widget.invoice.customer} · ${invoiceDate(widget.invoice.date)}',
                    icon: Icons.receipt_long_outlined,
                    tone: FacturaTone.jade,
                  ),
                ),
                if (profile.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  MotionIn(
                    order: 1,
                    child: FacturaSurface(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          CompanyLogo(
                            file: widget.store.logoThumbnail(profile.logoPath),
                            size: 46,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  profile.name.isNotEmpty
                                      ? profile.name
                                      : 'Émetteur',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                if (companyContact.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    companyContact,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                Text(
                  'Articles facturés',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 10),
                for (final (index, line) in lines.indexed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: MotionIn(
                      order: index + 1,
                      child: FacturaSurface(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          leading: !_includePhotos || line.imagePath == null
                              ? null
                              : SizedBox.square(
                                  dimension: 49,
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: ProductPhoto(
                                      file: widget.store.photo(line.imagePath),
                                      kind: ProductKind.product,
                                    ),
                                  ),
                                ),
                          title: Text(line.name),
                          subtitle: Text(
                            largeText
                                ? '${line.quantity} × ${amount(line.price)}\n${amount(line.total)}'
                                : '${line.quantity} × ${amount(line.price)}',
                          ),
                          trailing:
                              MediaQuery.textScalerOf(context).scale(16) < 22
                              ? Text(
                                  amount(line.total),
                                  style: Theme.of(context).textTheme.labelLarge,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 14),
                MotionIn(
                  order: 2,
                  child: FacturaSurface(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Exports',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        if (lines.any((line) => line.imagePath != null))
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Afficher les photos dans cet export',
                            ),
                            value: _includePhotos,
                            onChanged: _busy
                                ? null
                                : (value) =>
                                      setState(() => _includePhotos = value),
                          ),
                        if (_busy) const LinearProgressIndicator(),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            FilledButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _export(png: false),
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              label: const Text('Exporter en PDF'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _export(png: true),
                              icon: const Icon(Icons.image_outlined),
                              label: const Text('Exporter les pages PNG'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}
