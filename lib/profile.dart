import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import 'catalog.dart';
import 'design.dart';
import 'models.dart';
import 'photo_processing.dart';
import 'store.dart';

class CompanyLogo extends StatelessWidget {
  const CompanyLogo({
    super.key,
    this.file,
    this.bytes,
    this.size = 72,
  });

  final File? file;
  final Uint8List? bytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    final placeholder = ToneIcon(
      icon: Icons.storefront_outlined,
      tone: FacturaTone.navy,
      size: size,
    );
    final radius = BorderRadius.circular(size * .26);
    if (bytes != null) {
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox.square(
          dimension: size,
          child: Image.memory(
            bytes!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          ),
        ),
      );
    }
    if (file != null) {
      return ClipRRect(
        borderRadius: radius,
        child: SizedBox.square(
          dimension: size,
          child: Image.file(
            file!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          ),
        ),
      );
    }
    return placeholder;
  }
}

class ProfileView extends StatefulWidget {
  const ProfileView({
    super.key,
    required this.store,
    required this.profile,
    required this.onSaved,
  });

  final FacturaStore store;
  final CompanyProfile profile;
  final ValueChanged<CompanyProfile> onSaved;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.name);
  late final _tagline = TextEditingController(text: widget.profile.tagline);
  late final _taxId = TextEditingController(text: widget.profile.taxId);
  late final _phone = TextEditingController(text: widget.profile.phone);
  late final _email = TextEditingController(text: widget.profile.email);
  late final _address = TextEditingController(text: widget.profile.address);
  late final _website = TextEditingController(text: widget.profile.website);
  late final _footerNote = TextEditingController(
    text: widget.profile.footerNote,
  );

  late String? _logoPath = widget.profile.logoPath;
  PreparedPhoto? _newLogo;
  PhotoSource? _logoSource;
  bool _busy = false;
  bool _dirty = false;

  List<TextEditingController> get _controllers => [
    _name,
    _tagline,
    _taxId,
    _phone,
    _email,
    _address,
    _website,
    _footerNote,
  ];

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers) {
      controller.addListener(_handleFieldChange);
    }
  }

  @override
  void didUpdateWidget(covariant ProfileView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dirty && !_sameProfile(oldWidget.profile, widget.profile)) {
      _syncFromProfile(widget.profile);
    }
  }

  bool _sameProfile(CompanyProfile a, CompanyProfile b) =>
      a.name == b.name &&
      a.tagline == b.tagline &&
      a.taxId == b.taxId &&
      a.phone == b.phone &&
      a.email == b.email &&
      a.address == b.address &&
      a.website == b.website &&
      a.footerNote == b.footerNote &&
      a.logoPath == b.logoPath;

  void _syncFromProfile(CompanyProfile profile) {
    _name.text = profile.name;
    _tagline.text = profile.tagline;
    _taxId.text = profile.taxId;
    _phone.text = profile.phone;
    _email.text = profile.email;
    _address.text = profile.address;
    _website.text = profile.website;
    _footerNote.text = profile.footerNote;
    _logoPath = profile.logoPath;
    _newLogo = null;
    _logoSource = null;
    _dirty = false;
  }

  void _handleFieldChange() {
    final changed = _hasChanges();
    if (changed != _dirty && mounted) {
      setState(() => _dirty = changed);
    }
  }

  bool _hasChanges() {
    final p = widget.profile;
    return _newLogo != null ||
        _logoPath != p.logoPath ||
        _name.text.trim() != p.name ||
        _tagline.text.trim() != p.tagline ||
        _taxId.text.trim() != p.taxId ||
        _phone.text.trim() != p.phone ||
        _email.text.trim() != p.email ||
        _address.text.trim() != p.address ||
        _website.text.trim() != p.website ||
        _footerNote.text.trim() != p.footerNote;
  }

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.removeListener(_handleFieldChange);
      controller.dispose();
    }
    super.dispose();
  }

  Future<PhotoSource> _loadImage(XFile file) async {
    if (await file.length() > PhotoSource.maxInputBytes) {
      throw const FormatException('L’image est trop volumineuse.');
    }
    return PhotoSource.read(await file.readAsBytes());
  }

  Future<void> _editLogo(Future<PhotoSource?> Function() load) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final source = await load();
      if (!mounted || source == null) return;
      final cropped = await Navigator.of(context).push<PreparedPhoto>(
        MaterialPageRoute(
          builder: (_) =>
              CropPhotoPage(source: source, title: 'Recadrer le logo'),
        ),
      );
      if (mounted && cropped != null) {
        setState(() {
          _logoSource = source;
          _newLogo = cropped;
          _dirty = _hasChanges();
        });
      }
    } catch (error) {
      if (mounted) {
        showMessage(
          context,
          error is FormatException
              ? error.message
              : 'Impossible d’ouvrir le logo. Vérifiez les autorisations et le fichier.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickLogo(ImageSource source) => _editLogo(() async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 95,
      requestFullMetadata: false,
    );
    return file == null ? null : await _loadImage(file);
  });

  Future<void> _recropLogo() => _editLogo(() async {
    final cached = _logoSource;
    if (cached != null) return cached;
    final file = widget.store.logoSource(_logoPath);
    if (file == null || !await file.exists()) {
      throw const FormatException('Logo d’origine introuvable.');
    }
    return PhotoSource.saved(await file.readAsBytes());
  });

  Future<void> _logoActions() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final hasLogo = _logoPath != null || _newLogo != null;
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
                hasLogo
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
            if (hasLogo) ...[
              ListTile(
                leading: const Icon(Icons.crop_rounded),
                title: const Text('Recadrer le logo'),
                onTap: () => Navigator.pop(sheet, 'crop'),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('Supprimer le logo'),
                onTap: () => Navigator.pop(sheet, 'remove'),
              ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'gallery':
        await _pickLogo(ImageSource.gallery);
      case 'camera':
        await _pickLogo(ImageSource.camera);
      case 'crop':
        await _recropLogo();
      case 'remove':
        setState(() {
          _logoPath = null;
          _newLogo = null;
          _logoSource = null;
          _dirty = _hasChanges();
        });
    }
  }

  Future<void> _save() async {
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final updated = await widget.store.saveCompanyProfile(
        CompanyProfile(
          name: _name.text.trim(),
          tagline: _tagline.text.trim(),
          taxId: _taxId.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          address: _address.text.trim(),
          website: _website.text.trim(),
          footerNote: _footerNote.text.trim(),
          logoPath: _logoPath,
        ),
        newLogo: _newLogo,
      );
      if (!mounted) return;
      setState(() {
        _logoPath = updated.logoPath;
        _newLogo = null;
        _logoSource = null;
        _dirty = false;
      });
      widget.onSaved(updated);
      showMessage(context, 'Profil entreprise enregistré.');
    } catch (_) {
      if (mounted) {
        showMessage(context, 'Impossible d’enregistrer le profil entreprise.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasLogo = _newLogo != null || _logoPath != null;
    final bannerTitle = widget.profile.name.isNotEmpty
        ? widget.profile.name
        : 'Profil entreprise';
    final bannerDesc = widget.profile.tagline.isNotEmpty
        ? widget.profile.tagline
        : 'Renseignez les informations de votre entreprise pour vos factures PDF et PNG.';

    return Form(
      key: _form,
      child: ListView(
        key: const PageStorageKey('profil'),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 36),
        children: [
          MotionIn(
            child: WorkspaceBanner(
              title: bannerTitle,
              description: bannerDesc,
              icon: Icons.storefront_outlined,
              tone: FacturaTone.navy,
            ),
          ),
          const SizedBox(height: 18),
          MotionIn(
            order: 1,
            child: FacturaSurface(
              padding: const EdgeInsets.all(16),
              onTap: _busy ? null : _logoActions,
              child: Row(
                children: [
                  CompanyLogo(
                    bytes: _newLogo?.image,
                    file: _newLogo == null
                        ? widget.store.logo(_logoPath)
                        : null,
                    size: 72,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Logo de l’entreprise',
                          style: theme.textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          hasLogo
                              ? 'Appuyez pour remplacer, recadrer ou supprimer.'
                              : 'Ajoutez un logo qui figurera en haut de vos factures.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    hasLogo
                        ? Icons.edit_outlined
                        : Icons.add_photo_alternate_outlined,
                    color: colors.primary,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          MotionIn(
            order: 2,
            child: _ProfileSection(
              title: 'Identité',
              icon: Icons.badge_outlined,
              tone: FacturaTone.cobalt,
              children: [
                TextFormField(
                  controller: _name,
                  enabled: !_busy,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Nom de l’entreprise',
                    hintText: 'Ex. Atelier Koffi SARL',
                    prefixIcon: Icon(Icons.business_outlined),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _tagline,
                  enabled: !_busy,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Activité ou slogan',
                    hintText: 'Ex. Commerce général & services',
                    prefixIcon: Icon(Icons.work_outline_rounded),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _taxId,
                  enabled: !_busy,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'N° fiscal / RCCM / NINEA / IFU',
                    hintText: 'Ex. RCCM CI-ABJ-2026-B-01234',
                    prefixIcon: Icon(Icons.verified_outlined),
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          MotionIn(
            order: 3,
            child: _ProfileSection(
              title: 'Coordonnées',
              icon: Icons.contact_phone_outlined,
              tone: FacturaTone.jade,
              children: [
                TextFormField(
                  controller: _phone,
                  enabled: !_busy,
                  maxLength: 60,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Téléphone',
                    hintText: 'Ex. +225 07 00 00 00 00',
                    prefixIcon: Icon(Icons.phone_outlined),
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  maxLength: 120,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Adresse e-mail',
                    hintText: 'Ex. contact@entreprise.com',
                    prefixIcon: Icon(Icons.mail_outline_rounded),
                    counterText: '',
                  ),
                  validator: (value) {
                    final trimmed = (value ?? '').trim();
                    if (trimmed.isEmpty) return null;
                    if (!trimmed.contains('@') || trimmed.contains(' ')) {
                      return 'Saisissez une adresse e-mail valide.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _address,
                  enabled: !_busy,
                  maxLength: 240,
                  minLines: 2,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Adresse',
                    hintText: 'Quartier, rue, ville, pays',
                    prefixIcon: Icon(Icons.location_on_outlined),
                    alignLabelWithHint: true,
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _website,
                  enabled: !_busy,
                  maxLength: 120,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Site web ou réseau social',
                    hintText: 'Ex. www.entreprise.com',
                    prefixIcon: Icon(Icons.language_rounded),
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          MotionIn(
            order: 4,
            child: _ProfileSection(
              title: 'Pied de facture',
              icon: Icons.notes_rounded,
              tone: FacturaTone.plum,
              children: [
                TextFormField(
                  controller: _footerNote,
                  enabled: !_busy,
                  maxLength: 240,
                  minLines: 2,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Mention légale ou remerciement',
                    hintText:
                        'Ex. Merci pour votre confiance · Paiement à réception',
                    prefixIcon: Icon(Icons.short_text_rounded),
                    alignLabelWithHint: true,
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_busy) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 14),
          ],
          FilledButton.icon(
            onPressed: _busy || !_dirty ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(
              _busy
                  ? 'Enregistrement…'
                  : _dirty
                  ? 'Enregistrer le profil'
                  : 'Profil à jour',
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    required this.title,
    required this.icon,
    required this.tone,
    required this.children,
  });

  final String title;
  final IconData icon;
  final FacturaTone tone;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FacturaSurface(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ToneIcon(icon: icon, tone: tone, size: 36),
              const SizedBox(width: 12),
              Text(title, style: theme.textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}
