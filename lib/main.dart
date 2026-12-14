import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'catalog.dart';
import 'design.dart';
import 'invoices.dart';
import 'models.dart';
import 'profile.dart';
import 'store.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Factura',
      debugShowCheckedModeBanner: false,
      theme: facturaTheme(Brightness.light),
      darkTheme: facturaTheme(Brightness.dark),
      home: const _Home(),
    );
  }
}

class _Home extends StatefulWidget {
  const _Home();

  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  FacturaStore? _store;
  List<Product> _products = [];
  List<Invoice> _invoices = [];
  CompanyProfile _profile = CompanyProfile.empty;
  int _tab = 0;
  bool _grid = false;
  bool _loading = true;
  bool _failed = false;
  bool _backupBusy = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    setState(() {
      _failed = false;
      _loading = true;
    });
    try {
      final store = _store ?? await FacturaStore.open();
      if (!mounted) {
        await store.close();
        return;
      }
      _store = store;
      final grid = await store.setting('catalogue_grid') == 'true';
      await _refresh();
      if (!mounted) return;
      setState(() => _grid = grid);
      if (Platform.isAndroid) await _recoverPhoto();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _recoverPhoto() async {
    final store = _store!;
    try {
      final pending = await store.setting(ProductEditor.pendingKey);
      final result = await ImagePicker().retrieveLostData();
      if (pending == null) return;
      await store.setSetting(ProductEditor.pendingKey, null);
      final draft = (jsonDecode(pending) as Map).cast<String, Object?>();
      if (!mounted) return;
      Product? product;
      for (final candidate in _products) {
        if (candidate.id == draft['id']) product = candidate;
      }
      if (draft['id'] != null && product == null) return;
      final images = result.files;
      if (result.exception != null) {
        showMessage(context, 'La photo précédente n’a pas pu être récupérée.');
      }
      setState(() => _loading = false);
      final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ProductEditor(
            store: store,
            product: product,
            draft: draft,
            recoveredImage: images == null || images.isEmpty
                ? null
                : images.first,
          ),
        ),
      );
      if (changed == true) await _refresh();
    } catch (_) {
      if (mounted) {
        showMessage(
          context,
          'La sélection de photo précédente a été interrompue.',
        );
      }
    }
  }

  Future<void> _refresh() async {
    final products = await _store!.products();
    final invoices = await _store!.invoices();
    final profile = await _store!.companyProfile();
    if (mounted) {
      setState(() {
        _products = products;
        _invoices = invoices;
        _profile = profile;
      });
    }
  }

  Future<void> _changeLayout(bool grid) async {
    setState(() => _grid = grid);
    try {
      await _store!.setSetting('catalogue_grid', '$grid');
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Impossible de mémoriser cette présentation.');
      }
    }
  }

  Future<void> _editProduct(Product? item) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ProductEditor(store: _store!, product: item),
      ),
    );
    if (changed == true) await _refresh();
  }

  Future<void> _newInvoice() async {
    final invoice = await Navigator.push<Invoice>(
      context,
      MaterialPageRoute(
        builder: (_) => InvoiceEditor(store: _store!, products: _products),
      ),
    );
    if (invoice == null) return;
    await _refresh();
    if (mounted) await _openInvoice(invoice);
  }

  Future<void> _openInvoice(Invoice invoice) async {
    final deleted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => InvoiceDetails(store: _store!, invoice: invoice),
      ),
    );
    if (deleted == true) await _refresh();
  }

  Future<void> _backup({required bool restore}) async {
    setState(() => _backupBusy = true);
    try {
      if (restore) {
        final file = await FilePicker.pickFile(
          type: FileType.custom,
          allowedExtensions: ['json'],
        );
        if (file == null || !mounted) return;
        final size = await file.length();
        if (size != null && size > maxBackupBytes) {
          throw const FormatException('La sauvegarde dépasse 64 Mio.');
        }
        if (!mounted) return;
        final confirmed = await confirmAction(
          context,
          title: 'Restaurer la sauvegarde ?',
          message:
              'Le catalogue, les factures et le profil entreprise présents sur cet appareil seront remplacés par le contenu du fichier.',
          action: 'Restaurer',
        );
        if (!confirmed) return;
        final buffer = BytesBuilder(copy: false);
        await for (final chunk in file.readAsByteStream()) {
          if (buffer.length + chunk.length > maxBackupBytes) {
            throw const FormatException('La sauvegarde dépasse 64 Mio.');
          }
          buffer.add(chunk);
        }
        await _store!.restoreBackup(buffer.takeBytes());
        await _refresh();
        if (mounted) showMessage(context, 'Sauvegarde restaurée.');
      } else {
        final bytes = await _store!.createBackup();
        final date = DateTime.now().toIso8601String().split('T').first;
        if (mounted &&
            await saveFile(
              'factura-sauvegarde-$date.json',
              bytes,
              'application/json',
            )) {
          if (mounted) showMessage(context, 'Sauvegarde enregistrée.');
        }
      }
    } catch (error) {
      if (mounted) {
        showMessage(
          context,
          error is FormatException
              ? error.message
              : 'Impossible de terminer cette opération.',
        );
      }
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = !_loading && !_failed;
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const FacturaBrand()),
      body: !ready
          ? Center(
              child: _failed
                  ? FilledButton.tonal(
                      onPressed: _open,
                      child: const Text('Réessayer l’ouverture de Factura'),
                    )
                  : const CircularProgressIndicator(),
            )
          : ContentWidth(
              child: ContentTransition(
                child: KeyedSubtree(
                  key: ValueKey(_tab),
                  child: switch (_tab) {
                    0 => CatalogueView(
                      store: _store!,
                      items: _products,
                      grid: _grid,
                      onLayout: _changeLayout,
                      onEdit: _editProduct,
                    ),
                    1 => InvoicesView(invoices: _invoices, open: _openInvoice),
                    2 => _BackupView(busy: _backupBusy, onBackup: _backup),
                    _ => ProfileView(
                      store: _store!,
                      profile: _profile,
                      onSaved: (profile) => setState(() => _profile = profile),
                    ),
                  },
                ),
              ),
            ),
      floatingActionButton: !ready || _tab > 1
          ? null
          : FloatingActionButton.extended(
              onPressed: _tab == 0 ? () => _editProduct(null) : _newInvoice,
              icon: const Icon(Icons.add_rounded),
              label: Text(_tab == 0 ? 'Nouvel article' : 'Nouvelle facture'),
            ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: colors.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _backupBusy
              ? null
              : (value) => setState(() => _tab = value),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.inventory_2_outlined),
              selectedIcon: Icon(Icons.inventory_2_rounded),
              label: 'Catalogue',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Factures',
            ),
            NavigationDestination(
              icon: Icon(Icons.folder_copy_outlined),
              selectedIcon: Icon(Icons.folder_copy_rounded),
              label: 'Sauvegardes',
            ),
            NavigationDestination(
              icon: Icon(Icons.storefront_outlined),
              selectedIcon: Icon(Icons.storefront_rounded),
              label: 'Profil',
            ),
          ],
        ),
      ),
    );
  }
}

class _BackupView extends StatelessWidget {
  const _BackupView({required this.busy, required this.onBackup});

  final bool busy;
  final Future<void> Function({required bool restore}) onBackup;

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const PageStorageKey('sauvegardes'),
      padding: pagePadding,
      children: [
        const MotionIn(
          child: WorkspaceBanner(
            title: 'Sauvegardes',
            description:
                'Conservez une copie locale de vos articles, factures, photos et profil entreprise.',
            icon: Icons.folder_copy_outlined,
            tone: FacturaTone.plum,
          ),
        ),
        const SizedBox(height: 20),
        MotionIn(
          order: 1,
          child: _BackupAction(
            icon: Icons.download_rounded,
            title: 'Créer une sauvegarde',
            detail: 'Enregistrer un fichier sur cet appareil',
            tone: FacturaTone.cobalt,
            onTap: busy ? null : () => onBackup(restore: false),
          ),
        ),
        const SizedBox(height: 12),
        MotionIn(
          order: 2,
          child: _BackupAction(
            icon: Icons.restore_rounded,
            title: 'Restaurer une sauvegarde',
            detail: 'Importer un fichier Factura',
            tone: FacturaTone.plum,
            onTap: busy ? null : () => onBackup(restore: true),
          ),
        ),
        if (busy) ...[
          const SizedBox(height: 18),
          const LinearProgressIndicator(),
        ],
      ],
    );
  }
}

class _BackupAction extends StatelessWidget {
  const _BackupAction({
    required this.icon,
    required this.title,
    required this.detail,
    required this.tone,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String detail;
  final FacturaTone tone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return FacturaSurface(
      child: ListTile(
        enabled: onTap != null,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        leading: ToneIcon(icon: icon, tone: tone),
        title: Text(title),
        subtitle: Text(detail),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}
