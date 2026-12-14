import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'design.dart';
import 'models.dart';
import 'photo_processing.dart';
import 'store.dart';

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

class ProductPhoto extends StatelessWidget {
  const ProductPhoto({
    super.key,
    this.file,
    this.bytes,
    required this.kind,
    this.fit = BoxFit.cover,
  });

  final File? file;
  final Uint8List? bytes;
  final ProductKind kind;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final tone = kind == ProductKind.product
        ? FacturaTone.cobalt
        : FacturaTone.plum;
    final placeholder = Semantics(
      label: 'Sans photo',
      child: ColoredBox(
        color: tone.tint(context),
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface
                  .withValues(alpha: .68),
              borderRadius: BorderRadius.circular(16),
            ),
            child: SizedBox.square(
              dimension: 48,
              child: Icon(
                kind == ProductKind.product
                    ? Icons.inventory_2_outlined
                    : Icons.handyman_outlined,
                color: tone.foreground(context),
              ),
            ),
          ),
        ),
      ),
    );
    final memory = bytes;
    final stored = file;
    if (memory != null) {
      return Image.memory(
        memory,
        fit: fit,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    if (stored != null) {
      return Image.file(
        stored,
        fit: fit,
        errorBuilder: (_, _, _) => placeholder,
      );
    }
    return placeholder;
  }
}

class CatalogueView extends StatelessWidget {
  const CatalogueView({
    super.key,
    required this.store,
    required this.items,
    required this.grid,
    required this.onLayout,
    required this.onEdit,
  });

  final FacturaStore store;
  final List<Product> items;
  final bool grid;
  final ValueChanged<bool> onLayout;
  final ValueChanged<Product?> onEdit;

  @override
  Widget build(BuildContext context) {
    final photos = items.where((product) => product.imagePath != null).length;
    final articles = items.length == 1
        ? '1 article'
        : '${items.length} articles';
    final photoLabel = photos == 1 ? '1 photo' : '$photos photos';
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return CustomScrollView(
      key: const PageStorageKey('catalogue'),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverToBoxAdapter(
            child: MotionIn(
              child: WorkspaceBanner(
                title: 'Catalogue',
                description: '$articles · $photoLabel',
                icon: Icons.inventory_2_outlined,
                tone: FacturaTone.cobalt,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          sliver: SliverToBoxAdapter(
            child: MotionIn(
              order: 1,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Articles',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: false,
                        icon: Icon(Icons.view_list_outlined),
                        tooltip: 'Liste',
                      ),
                      ButtonSegment(
                        value: true,
                        icon: Icon(Icons.grid_view_rounded),
                        tooltip: 'Grille',
                      ),
                    ],
                    selected: {grid},
                    onSelectionChanged: items.isEmpty
                        ? null
                        : (value) => onLayout(value.single),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (items.isEmpty)
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 100),
            sliver: SliverToBoxAdapter(
              child: MotionIn(
                order: 2,
                child: EmptyPanel(
                  title: 'Votre catalogue est vide',
                  description: 'Ajoutez un produit ou un service pour l’utiliser dans vos factures.',
                  icon: Icons.widgets_outlined,
                  tone: FacturaTone.cobalt,
                ),
              ),
            ),
          )
        else if (grid &&
            (MediaQuery.sizeOf(context).width >= 350 || textScale <= 1.35))
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 270,
                mainAxisExtent:
                    226 + 70 * (textScale - 1).clamp(0, 2).toDouble(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
              ),
              itemCount: items.length,
              itemBuilder: (_, index) =>
                  _card(items[index], index, tiled: true),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            sliver: SliverList.separated(
              itemCount: items.length,
              itemBuilder: (_, index) =>
                  _card(items[index], index, tiled: false),
              separatorBuilder: (_, _) => const SizedBox(height: 10),
            ),
          ),
      ],
    );
  }

  Widget _card(Product item, int index, {required bool tiled}) => MotionIn(
    key: ValueKey((tiled, item.id)),
    order: index + 2,
    child: _ProductCard(
      item: item,
      file: store.thumbnail(item.imagePath),
      tiled: tiled,
      onTap: () => onEdit(item),
    ),
  );
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.item,
    required this.file,
    required this.tiled,
    required this.onTap,
  });

  final Product item;
  final File? file;
  final bool tiled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = HeroMode(
      enabled: !MediaQuery.disableAnimationsOf(context),
      child: Hero(
        tag: 'catalog-photo-${item.id}',
        child: ProductPhoto(file: file, kind: item.kind),
      ),
    );
    final tone = item.kind == ProductKind.product
        ? FacturaTone.cobalt
        : FacturaTone.plum;
    final name = Text(
      item.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium,
    );
    final price = Text(
      amount(item.price),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleSmall?.copyWith(
        color: theme.colorScheme.primary,
      ),
    );
    final type = Text(
      item.kind.label,
      style: theme.textTheme.labelMedium?.copyWith(
        color: tone.foreground(context),
        fontWeight: FontWeight.w700,
      ),
    );

    return FacturaSurface(
      onTap: onTap,
      child: tiled
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: photo),
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      type,
                      const SizedBox(height: 2),
                      name,
                      const SizedBox(height: 4),
                      price,
                    ],
                  ),
                ),
              ],
            )
          : Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 60,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: photo,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [type, name, const SizedBox(height: 3), price],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
    );
  }
}

class ProductEditor extends StatefulWidget {
  const ProductEditor({
    super.key,
    required this.store,
    this.product,
    this.draft,
    this.recoveredImage,
  });

  static const pendingKey = 'pending_photo';
  final FacturaStore store;
  final Product? product;
  final Map<String, Object?>? draft;
  final XFile? recoveredImage;

  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.draft?['name'] as String? ?? widget.product?.name,
  );
  late final _price = TextEditingController(
    text: widget.draft?['price'] as String? ?? widget.product?.price.toString(),
  );
  late var _kind = ProductKind.values.byName(
    widget.draft?['kind'] as String? ?? widget.product?.kind.name ?? 'product',
  );
  late String? _path = widget.draft?['removed'] == true
      ? null
      : widget.product?.imagePath;
  PreparedPhoto? _newPhoto;
  PhotoSource? _source;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final recovered = widget.recoveredImage;
    if (recovered != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editPhoto(() => _load(recovered));
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<PhotoSource> _load(XFile file) async {
    if (await file.length() > PhotoSource.maxInputBytes) {
      throw const FormatException('La photo est trop volumineuse.');
    }
    return PhotoSource.read(await file.readAsBytes());
  }

  Future<void> _pick(ImageSource source) => _editPhoto(() async {
    if (Platform.isAndroid) {
      await widget.store.setSetting(
        ProductEditor.pendingKey,
        jsonEncode({
          'id': widget.product?.id,
          'name': _name.text,
          'price': _price.text,
          'kind': _kind.name,
          'removed': _path == null,
        }),
      );
    }
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 2000,
        maxHeight: 2000,
        imageQuality: 95,
        requestFullMetadata: false,
      );
      return file == null ? null : await _load(file);
    } finally {
      if (Platform.isAndroid) {
        await widget.store.setSetting(ProductEditor.pendingKey, null);
      }
    }
  });

  Future<void> _editPhoto(Future<PhotoSource?> Function() load) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final source = await load();
      if (!mounted || source == null) return;
      final cropped = await Navigator.of(context).push<PreparedPhoto>(
        MaterialPageRoute(builder: (_) => CropPhotoPage(source: source)),
      );
      if (mounted && cropped != null) {
        setState(() {
          _source = source;
          _newPhoto = cropped;
        });
      }
    } catch (error) {
      if (mounted) {
        showMessage(
          context,
          error is FormatException ? error.message : 'Impossible d’ouvrir la photo. Vérifiez les autorisations et le fichier.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _actions() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final hasPhoto = _path != null || _newPhoto != null;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(
                hasPhoto
                    ? 'Remplacer depuis la galerie'
                    : 'Importer depuis la galerie',
              ),
              onTap: () => Navigator.pop(sheet, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Prendre une photo'),
              onTap: () => Navigator.pop(sheet, 'camera'),
            ),
            if (hasPhoto) ...[
              ListTile(
                leading: const Icon(Icons.crop),
                title: const Text('Recadrer'),
                onTap: () => Navigator.pop(sheet, 'crop'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Retirer la photo'),
                onTap: () => Navigator.pop(sheet, 'remove'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'gallery':
        await _pick(ImageSource.gallery);
      case 'camera':
        await _pick(ImageSource.camera);
      case 'crop':
        await _editPhoto(() async {
          if (_source case final source?) return source;
          final file = widget.store.source(_path);
          return file == null
              ? null
              : PhotoSource.saved(await file.readAsBytes());
        });
      case 'remove':
        setState(() {
          _path = null;
          _source = null;
          _newPhoto = null;
        });
    }
  }

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.store.saveProduct(
        Product(
          id: widget.product?.id,
          name: _name.text.trim(),
          price: int.parse(_price.text),
          kind: _kind,
          imagePath: _path,
        ),
        newPhoto: _newPhoto,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Impossible d’enregistrer cet article.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirmAction(
          context,
          title: 'Supprimer cet article ?',
          message: 'Il sera retiré du catalogue.',
          action: 'Supprimer',
        ) ||
        !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.store.deleteProduct(widget.product!.id!);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) showMessage(context, 'Impossible de supprimer cet article.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.product != null;
    final hasPhoto = _path != null || _newPhoto != null;
    final theme = Theme.of(context);
    final image = AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 240),
      child: SizedBox.expand(
        key: ValueKey(_newPhoto ?? _path),
        child: ProductPhoto(
          file: widget.store.photo(_path),
          bytes: _newPhoto?.image,
          kind: _kind,
          fit: BoxFit.contain,
        ),
      ),
    );
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(editing ? 'Modifier l’article' : 'Nouvel article'),
          actions: [
            if (editing)
              IconButton(
                onPressed: _busy ? null : _delete,
                tooltip: 'Supprimer l’article',
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        body: ContentWidth(
          width: 640,
          child: Form(
            key: _form,
            child: ListView(
              padding: pagePadding,
              children: [
                MotionIn(
                  child: FacturaSurface(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ColoredBox(
                          color: FacturaTone.cobalt.tint(context),
                          child: SizedBox(
                            height: 190,
                            child:
                                editing &&
                                    !MediaQuery.disableAnimationsOf(context)
                                ? Hero(
                                    tag: 'catalog-photo-${widget.product!.id}',
                                    child: image,
                                  )
                                : image,
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Photo facultative',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 9),
                              OutlinedButton.icon(
                                onPressed: _busy ? null : _actions,
                                icon: Icon(
                                  hasPhoto
                                      ? Icons.edit_outlined
                                      : Icons.add_a_photo_outlined,
                                ),
                                label: Text(
                                  hasPhoto
                                      ? 'Gérer la photo'
                                      : 'Ajouter une photo',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_busy) const LinearProgressIndicator(),
                const SizedBox(height: 24),
                MotionIn(
                  order: 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Informations', style: theme.textTheme.titleLarge),
                      const SizedBox(height: 12),
                      SegmentedButton<ProductKind>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ProductKind.product,
                            icon: Icon(Icons.inventory_2_outlined),
                            label: Text('Produit'),
                          ),
                          ButtonSegment(
                            value: ProductKind.service,
                            icon: Icon(Icons.handyman_outlined),
                            label: Text('Service'),
                          ),
                        ],
                        selected: {_kind},
                        onSelectionChanged: _busy
                            ? null
                            : (value) => setState(() => _kind = value.single),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _name,
                        enabled: !_busy,
                        decoration: const InputDecoration(labelText: 'Nom'),
                        maxLength: 120,
                        textInputAction: TextInputAction.next,
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? 'Saisissez un nom.'
                            : null,
                      ),
                      TextFormField(
                        controller: _price,
                        enabled: !_busy,
                        decoration: const InputDecoration(
                          labelText: 'Prix unitaire',
                          suffixText: 'F CFA',
                        ),
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(9),
                        ],
                        validator: (value) => int.tryParse(value ?? '') == null
                            ? 'Saisissez un prix.'
                            : null,
                      ),
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _busy ? null : _save,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Enregistrer l’article'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CropPhotoPage extends StatefulWidget {
  const CropPhotoPage({
    super.key,
    required this.source,
    this.title = 'Recadrer la photo',
  });
  final PhotoSource source;
  final String title;

  @override
  State<CropPhotoPage> createState() => _CropPhotoPageState();
}

class _CropPhotoPageState extends State<CropPhotoPage> {
  double _zoom = 1;
  late double _x = widget.source.width / 2;
  late double _y = widget.source.height / 2;
  bool _busy = false;
  double get _side =>
      math.min(widget.source.width, widget.source.height) / _zoom;

  void _reposition(double x, double y) {
    final half = _side / 2;
    _x = x.clamp(half, widget.source.width - half);
    _y = y.clamp(half, widget.source.height - half);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final side = math.max(1, _side.round());
      final left = (_x - side / 2).round().clamp(0, widget.source.width - side);
      final top = (_y - side / 2).round().clamp(0, widget.source.height - side);
      final photo = await widget.source.crop(left, top, side);
      if (mounted) Navigator.pop(context, photo);
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        showMessage(context, 'Le recadrage a échoué.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: ContentWidth(
        width: 580,
        child: ListView(
          padding: pagePadding,
          children: [
            const Text('Déplacez la photo dans le cadre et ajustez le zoom.'),
            const SizedBox(height: 16),
            MotionIn(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, bounds) {
                        final scale = bounds.maxWidth / _side;
                        return ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: GestureDetector(
                            onPanUpdate: _busy
                                ? null
                                : (event) => setState(() {
                                    _reposition(
                                      _x - event.delta.dx / scale,
                                      _y - event.delta.dy / scale,
                                    );
                                  }),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Positioned(
                                  left: bounds.maxWidth / 2 - _x * scale,
                                  top: bounds.maxHeight / 2 - _y * scale,
                                  width: widget.source.width * scale,
                                  height: widget.source.height * scale,
                                  child: Image.memory(
                                    widget.source.bytes,
                                    fit: BoxFit.fill,
                                  ),
                                ),
                                const IgnorePointer(
                                  child: CustomPaint(painter: _CropGuides()),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            MotionIn(
              order: 1,
              child: FacturaSurface(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.zoom_in_rounded),
                        const SizedBox(width: 8),
                        const Text('Zoom'),
                        Expanded(
                          child: Slider(
                            value: _zoom,
                            min: 1,
                            max: 4,
                            semanticFormatterCallback: (value) =>
                                '${(value * 100).round()} %',
                            onChanged: _busy
                                ? null
                                : (value) => setState(() {
                                    _zoom = value;
                                    _reposition(_x, _y);
                                  }),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      children: [
                        for (final (icon, label, x, y) in [
                          (
                            Icons.arrow_back_rounded,
                            'Déplacer la photo à gauche',
                            1,
                            0,
                          ),
                          (
                            Icons.arrow_upward_rounded,
                            'Déplacer la photo vers le haut',
                            0,
                            1,
                          ),
                          (
                            Icons.arrow_downward_rounded,
                            'Déplacer la photo vers le bas',
                            0,
                            -1,
                          ),
                          (
                            Icons.arrow_forward_rounded,
                            'Déplacer la photo à droite',
                            -1,
                            0,
                          ),
                        ])
                          IconButton(
                            tooltip: label,
                            onPressed: _busy
                                ? null
                                : () => setState(() {
                                    _reposition(
                                      _x + x * _side * .08,
                                      _y + y * _side * .08,
                                    );
                                  }),
                            icon: Icon(icon),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: const Icon(Icons.crop_rounded),
              label: Text(_busy ? 'Recadrage…' : 'Utiliser ce cadrage'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CropGuides extends CustomPainter {
  const _CropGuides();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white70
      ..strokeWidth = 1;
    for (final ratio in [1 / 3, 2 / 3]) {
      canvas.drawLine(
        Offset(size.width * ratio, 0),
        Offset(size.width * ratio, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, size.height * ratio),
        Offset(size.width, size.height * ratio),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_CropGuides oldDelegate) => false;
}
