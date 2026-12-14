import 'package:material_ui/material_ui.dart';

const _motionEase = Cubic(.22, 1, .36, 1);
const pagePadding = EdgeInsets.fromLTRB(20, 8, 20, 24);

enum FacturaTone {
  cobalt(Color(0xff253bb4), Color(0xffa9f4d9)),
  jade(Color(0xff095346), Color(0xffd7f2a0)),
  plum(Color(0xff663569), Color(0xffffc8a5)),
  navy(Color(0xff1b3358), Color(0xffb8e0ff));

  const FacturaTone(this.ink, this.accent);
  final Color ink;
  final Color accent;

  Color tint(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return dark
        ? Color.alphaBlend(
            accent.withValues(alpha: .12),
            const Color(0xff1b2034),
          )
        : Color.alphaBlend(accent.withValues(alpha: .48), Colors.white);
  }

  Color foreground(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? accent : ink;
}

ThemeData facturaTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final background = dark ? const Color(0xff121625) : const Color(0xfff4f6fc);
  final surface = dark ? const Color(0xff1b2034) : Colors.white;
  final muted = dark ? const Color(0xff262d45) : const Color(0xffeef1fc);
  final border = dark ? const Color(0xff3c4562) : const Color(0xffdce2f3);
  final text = dark ? const Color(0xfff1f3ff) : const Color(0xff151f40);
  final primary = dark ? const Color(0xffbfc7ff) : const Color(0xff3048cc);
  final colors =
      ColorScheme.fromSeed(
        seedColor: const Color(0xff3048cc),
        brightness: brightness,
      ).copyWith(
        primary: primary,
        onPrimary: dark ? const Color(0xff172362) : Colors.white,
        primaryContainer: dark
            ? const Color(0xff303d7a)
            : const Color(0xffe0e6ff),
        onPrimaryContainer: dark
            ? const Color(0xffecedff)
            : const Color(0xff253696),
        surface: surface,
        surfaceContainerLow: surface,
        surfaceContainer: muted,
        surfaceContainerHigh: muted,
        onSurface: text,
        onSurfaceVariant: dark
            ? const Color(0xffc7cde3)
            : const Color(0xff4a5779),
        outline: dark ? const Color(0xff7985a7) : const Color(0xff7886a9),
        outlineVariant: border,
      );
  final base = ThemeData(colorScheme: colors);
  final type = base.textTheme;
  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: background,
    textTheme: type.copyWith(
      headlineLarge: type.headlineLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1.3,
      ),
      headlineMedium: type.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.9,
      ),
      headlineSmall: type.headlineSmall?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.6,
      ),
      titleLarge: type.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.4,
      ),
      titleMedium: type.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      labelLarge: type.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: type.titleLarge?.copyWith(
        color: text,
        fontWeight: FontWeight.w800,
        letterSpacing: -.6,
      ),
      toolbarHeight: 64,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: inputBorder(border),
      enabledBorder: inputBorder(border),
      focusedBorder: inputBorder(primary, 2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: colors.onPrimary,
      extendedTextStyle: type.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 3,
      highlightElevation: 5,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        side: BorderSide(color: border),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: colors.primaryContainer,
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => type.labelMedium?.copyWith(
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? primary
              : colors.onSurfaceVariant,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? primary
              : colors.onSurfaceVariant,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: border, space: 1),
  );
}

class FacturaBrand extends StatelessWidget {
  const FacturaBrand({super.key});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: FacturaTone.cobalt.ink,
          borderRadius: BorderRadius.circular(13),
        ),
        child: const SizedBox.square(
          dimension: 38,
          child: Icon(
            Icons.receipt_long_rounded,
            color: Color(0xffc8f9e7),
            size: 22,
          ),
        ),
      ),
      const SizedBox(width: 11),
      const Text('Factura'),
    ],
  );
}

class ContentWidth extends StatelessWidget {
  const ContentWidth({super.key, required this.child, this.width = 900});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class FacturaSurface extends StatefulWidget {
  const FacturaSurface({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  State<FacturaSurface> createState() => _FacturaSurfaceState();
}

class _FacturaSurfaceState extends State<FacturaSurface> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final content = Padding(padding: widget.padding, child: widget.child);
    final motion = !MediaQuery.disableAnimationsOf(context);
    final surface = Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: widget.onTap == null
          ? content
          : InkWell(
              onTap: widget.onTap,
              onHighlightChanged: motion
                  ? (value) {
                      if (mounted && _pressed != value) {
                        setState(() => _pressed = value);
                      }
                    }
                  : null,
              child: content,
            ),
    );
    if (!motion || widget.onTap == null) return surface;
    return AnimatedScale(
      scale: _pressed ? .985 : 1,
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      child: surface,
    );
  }
}

class ToneIcon extends StatelessWidget {
  const ToneIcon({
    super.key,
    required this.icon,
    required this.tone,
    this.size = 48,
  });

  final IconData icon;
  final FacturaTone tone;
  final double size;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: tone.tint(context),
      borderRadius: BorderRadius.circular(size * .31),
    ),
    child: SizedBox.square(
      dimension: size,
      child: Icon(icon, color: tone.foreground(context), size: size * .49),
    ),
  );
}

class WorkspaceBanner extends StatelessWidget {
  const WorkspaceBanner({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.tone,
  });

  final String title;
  final String description;
  final IconData icon;
  final FacturaTone tone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: ColoredBox(
        color: tone.ink,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final scaled = MediaQuery.textScalerOf(context).scale(16) / 16;
            final artWidth = constraints.maxWidth >= 500 ? 176.0 : 116.0;
            final showArt = constraints.maxWidth > 305 && scaled < 1.45;
            return Stack(
              children: [
                if (showArt)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    width: artWidth,
                    child: ExcludeSemantics(
                      child: MotionIn(
                        order: 2,
                        child: _BannerArt(icon: icon, tone: tone),
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    22,
                    24,
                    showArt ? artWidth + 4 : 22,
                    23,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: text.headlineMedium?.copyWith(
                          color: Colors.white,
                          height: 1.08,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        description,
                        style: text.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: .90),
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BannerArt extends StatelessWidget {
  const _BannerArt({required this.icon, required this.tone});
  final IconData icon;
  final FacturaTone tone;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    alignment: Alignment.center,
    children: [
      Positioned(
        right: -52,
        top: -40,
        child: Container(
          width: 183,
          height: 183,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: .18),
              width: 22,
            ),
          ),
        ),
      ),
      Positioned(
        top: 18,
        right: 22,
        child: Transform.rotate(
          angle: -.19,
          child: Container(
            width: 65,
            height: 76,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .16),
              border: Border.all(color: Colors.white.withValues(alpha: .48)),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
        ),
      ),
      Positioned(
        top: 65,
        right: 14,
        child: Transform.rotate(
          angle: .28,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: tone.accent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Center(
              child: Transform.rotate(
                angle: .78,
                child: SizedBox.square(
                  dimension: 11,
                  child: ColoredBox(color: tone.ink),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class EmptyPanel extends StatelessWidget {
  const EmptyPanel({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
    required this.tone,
  });

  final String title;
  final String description;
  final IconData icon;
  final FacturaTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return FacturaSurface(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 30),
      child: Column(
        children: [
          ToneIcon(icon: icon, tone: tone, size: 64),
          const SizedBox(height: 15),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          Text(
            description,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class MotionIn extends StatelessWidget {
  const MotionIn({super.key, this.order = 0, required this.child});
  final int order;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delay = order.clamp(0, 5) * 42;
    final total = 380 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      child: child,
      builder: (_, value, child) {
        final progress = Interval(
          delay / total,
          1,
          curve: _motionEase,
        ).transform(value);
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, 13 * (1 - progress)),
            child: child,
          ),
        );
      },
    );
  }
}

class ContentTransition extends StatelessWidget {
  const ContentTransition({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      reverseDuration: const Duration(milliseconds: 140),
      switchInCurve: _motionEase,
      switchOutCurve: Curves.easeIn,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        fit: StackFit.expand,
        children: [
          for (final item in previous)
            HeroMode(
              enabled: false,
              child: IgnorePointer(child: ExcludeSemantics(child: item)),
            ),
          ?current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0, .022),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
