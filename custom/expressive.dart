// AlexLMP Revived: Material 3 Expressive UI.
//
// Colours come from what's playing (dynamic colour), bold shapes that morph,
// squishy springy buttons, wavy progress, and a bunch of player styles.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import 'main.dart';
import 'revived_shell.dart';

// ═══════════════════════════════ Dynamic colour ═══════════════════════════════

const Color kXpDefaultSeed = Color(0xFFFF5722);

String get xpLayout => 'stream';
const _revivedAppLooks = <(String, String, String, IconData)>[
  ('studio', 'Studio', 'Editorial home, docked navigation and collection cards', Icons.auto_awesome_rounded),
  ('nothing', 'Nothing OS', 'Monochrome modules, red accents and technical typography', Icons.grid_view_rounded),
  ('classic', 'Classic', 'The original Revived interface', Icons.home_outlined),
];
String get _revivedLook {
  final v = appState.str('revived_app_look', 'studio');
  return _revivedAppLooks.any((x) => x.$1 == v) ? v : 'studio';
}
bool get _nothingLook => _revivedLook == 'nothing';
bool get _newLook => _revivedLook != 'classic';
double get _revivedRadius => _nothingLook ? 28 : 18;

/// Stream layout is dark by default, Play Music is light by default.
bool get xpLightMode => appState.str('xp_theme', xpLayout == 'stream' ? 'dark' : 'light') == 'light';

final Map<String, ColorScheme> _xpSchemes = {};
ColorScheme _xpSchemeFor(Color seed) {
  final light = xpLightMode;
  final dyn = appState.b('xp_dynamic', false);
  final stream = xpLayout == 'stream';
  return _xpSchemes.putIfAbsent('${seed.value}_${light}_${dyn}_${stream}_${_revivedLook}_${appState.intOf('xp_accent', 0)}', () {
    var cs = ColorScheme.fromSeed(seedColor: seed, brightness: light ? Brightness.light : Brightness.dark);
    if (stream) {
      // Neutral greys like a normal streaming app; colour only as accent.
      final pick = Color(appState.intOf('xp_accent', 0xFFFF6B3D));
      final accent = dyn ? cs.primary : (light ? Color.lerp(pick, Colors.black, 0.12)! : pick);
      cs = light
          ? cs.copyWith(
              primary: accent, onPrimary: Colors.white,
              surface: Colors.white, onSurface: const Color(0xFF121212), onSurfaceVariant: const Color(0xFF6A6A6A),
              surfaceContainerLowest: Colors.white, surfaceContainerLow: const Color(0xFFF7F7F7),
              surfaceContainer: const Color(0xFFF0F0F0), surfaceContainerHigh: const Color(0xFFE9E9E9),
              surfaceContainerHighest: const Color(0xFFDEDEDE), outline: const Color(0xFFAAAAAA),
              primaryContainer: const Color(0xFFFFE3D8), onPrimaryContainer: const Color(0xFF5A1C05),
              secondaryContainer: const Color(0xFFEDEDED), onSecondaryContainer: const Color(0xFF121212),
              tertiaryContainer: const Color(0xFFEDEDED), onTertiaryContainer: const Color(0xFF121212),
              outlineVariant: const Color(0xFFE4E4E4))
          : cs.copyWith(
              primary: accent, onPrimary: Colors.black,
              primaryContainer: const Color(0xFF2B1A12), onPrimaryContainer: const Color(0xFFFFB59A),
              secondaryContainer: const Color(0xFF1C1C1C), onSecondaryContainer: Colors.white,
              tertiaryContainer: const Color(0xFF1C1C1C), onTertiaryContainer: Colors.white,
              surface: Colors.black, onSurface: Colors.white, onSurfaceVariant: const Color(0xFF9A9A9A),
              surfaceContainerLowest: Colors.black, surfaceContainerLow: const Color(0xFF0B0B0B),
              surfaceContainer: const Color(0xFF121212), surfaceContainerHigh: const Color(0xFF1C1C1C),
              surfaceContainerHighest: const Color(0xFF282828), outline: const Color(0xFF5A5A5A),
              outlineVariant: const Color(0xFF222222));
      if (_nothingLook) {
        return cs.copyWith(
          primary: light ? const Color(0xFFC51D2A) : const Color(0xFFFF454E),
          onPrimary: light ? Colors.white : Colors.black,
          primaryContainer: light ? const Color(0xFFF7D6D8) : const Color(0xFF38191B),
          onPrimaryContainer: light ? const Color(0xFF4A0C11) : const Color(0xFFFFC4C6),
          surface: light ? const Color(0xFFF4F3F0) : Colors.black,
          surfaceContainerLow: light ? Colors.white : const Color(0xFF111111),
          surfaceContainer: light ? const Color(0xFFEAE9E6) : const Color(0xFF171717),
          surfaceContainerHigh: light ? const Color(0xFFE2E1DE) : const Color(0xFF202020),
          surfaceContainerHighest: light ? const Color(0xFFD8D7D3) : const Color(0xFF2C2C2C),
        );
      }
      if (_revivedLook == 'studio') {
        return cs.copyWith(
          surface: light ? const Color(0xFFF8F6F3) : const Color(0xFF111012),
          surfaceContainerLow: light ? Colors.white : const Color(0xFF19181B),
          surfaceContainer: light ? const Color(0xFFF0EDE9) : const Color(0xFF201E23),
          surfaceContainerHigh: light ? const Color(0xFFE9E5E1) : const Color(0xFF28252C),
          surfaceContainerHighest: light ? const Color(0xFFDFDAD5) : const Color(0xFF353139),
        );
      }
      return cs;
    }
    if (!dyn && seed.value == kXpDefaultSeed.value) {
      // The classic Play Music orange.
      cs = light
          ? cs.copyWith(primary: const Color(0xFFF4511E), onPrimary: Colors.white,
              primaryContainer: const Color(0xFFFFDBCF), onPrimaryContainer: const Color(0xFF3A0B00))
          : cs.copyWith(primary: const Color(0xFFFF8A65), onPrimary: const Color(0xFF3E1000));
    }
    return cs;
  });
}

final ValueNotifier<ColorScheme> xpScheme =
    ValueNotifier<ColorScheme>(_xpSchemeFor(kXpDefaultSeed));

bool _xpInited = false;
int _xpSeq = 0;

/// Call once at start-up. Keeps [xpScheme] in step with the playing song.
/// Bumps whenever the playing song changes, even when the queue index doesn't
/// (e.g. starting a new list at position 0).
final ValueNotifier<String?> xpNowId = ValueNotifier<String?>(null);
final Listenable xpNowPlaying = Listenable.merge([audioHandler.currentIndex, xpNowId]);

void xpInit() {
  if (_xpInited) return;
  _xpInited = true;
  unawaited(Tidal.init());
  // AI DJ and AI chat were removed; stop a session left running from before.
  unawaited(stopAiDjSession());
  audioHandler.mediaItem.listen((m) => xpNowId.value = m?.id);
  xpNowId.addListener(xpRefreshColors);
  if (!appState.b('sp_v1')) {
    appState.setB('sp_v1', true);
    appState.setB('pm_player_v1', true);
    appState.setStr('xp_layout', 'stream');
    appState.setStr('xp_player', 'stream');
  }
  audioHandler.currentIndex.addListener(xpRefreshColors);
  appState.addListener(_xpSettingsChanged);
  xpRefreshColors();
  unawaited(xpEqRestore());
}

String _xpLastColorKey = '';
void _xpSettingsChanged() {
  final k = '${appState.b('xp_dynamic', false)}_${appState.str('xp_seed', '')}_${appState.str('xp_theme', '')}_${xpLayout}_${_revivedLook}_${appState.intOf('xp_accent', 0)}';
  if (k != _xpLastColorKey) {
    _xpLastColorKey = k;
    xpRefreshColors();
  }
}

Color xpFixedSeed() {
  final s = appState.str('xp_seed', '');
  final v = int.tryParse(s, radix: 16);
  return v == null ? kXpDefaultSeed : Color(v);
}

Future<void> xpRefreshColors() async {
  final my = ++_xpSeq;
  if (!appState.b('xp_dynamic', false)) {
    xpScheme.value = _xpSchemeFor(xpFixedSeed());
    return;
  }
  final t = audioHandler.currentTrack;
  if (t == null) {
    xpScheme.value = _xpSchemeFor(xpFixedSeed());
    return;
  }
  final now = artSeedNow(t);
  if (now != null) {
    xpScheme.value = _xpSchemeFor(now);
    return;
  }
  try {
    final c = await artSeedFor(t);
    if (my == _xpSeq) xpScheme.value = _xpSchemeFor(c);
  } catch (_) {}
}

ThemeData xpThemeData(ColorScheme cs) => ThemeData(
      useMaterial3: true,
      brightness: cs.brightness,
      colorScheme: cs,
      scaffoldBackgroundColor: cs.surface,
      splashFactory: InkSparkle.splashFactory,
      textTheme: (cs.brightness == Brightness.light ? ThemeData.light() : ThemeData.dark()).textTheme.apply(
            bodyColor: cs.onSurface,
            displayColor: cs.onSurface,
          ),
      sliderTheme: SliderThemeData(
        activeTrackColor: cs.primary,
        inactiveTrackColor: cs.surfaceContainerHighest,
        thumbColor: cs.primary,
        overlayColor: cs.primary.withOpacity(0.12),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: cs.outline,
      ),
    );

/// Wraps a screen in the live, animated dynamic-colour theme.
class XpThemed extends StatelessWidget {
  final Widget child;
  const XpThemed({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ColorScheme>(
      valueListenable: xpScheme,
      builder: (context, cs, _) => AnimatedTheme(
        data: xpThemeData(cs),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        child: child,
      ),
    );
  }
}

extension XpCtx on BuildContext {
  ColorScheme get cs => Theme.of(this).colorScheme;
}

TextStyle xpT(double size,
        {FontWeight w = FontWeight.w600, Color? c, double? ls, double? h}) =>
    TextStyle(
      fontSize: size,
      fontWeight: w,
      color: c,
      letterSpacing: ls ?? (size >= 22 ? -0.6 : (size >= 16 ? -0.2 : 0)),
      height: h,
    );

// ═══════════════════════════════ Shapes ═══════════════════════════════
// Material 3 Expressive shapes, drawn as polar curves so any two can morph.

enum XpShape { circle, square, cookie4, cookie6, cookie9, cookie12, clover, burst, flower, ghost, pill }

const List<XpShape> kXpCardShapes = [
  XpShape.cookie9,
  XpShape.clover,
  XpShape.square,
  XpShape.flower,
  XpShape.cookie12,
  XpShape.ghost,
  XpShape.burst,
  XpShape.cookie6,
];

double _xpR(XpShape s, double t) {
  switch (s) {
    case XpShape.circle:
      return 1;
    case XpShape.square:
      // Rounded square (superellipse).
      final c = cos(t).abs(), sn = sin(t).abs();
      return pow(pow(c, 7) + pow(sn, 7), -1 / 7).toDouble() / 1.0;
    case XpShape.pill:
      final c = cos(t).abs(), sn = sin(t).abs();
      return pow(pow(c, 4) + pow(sn, 4), -0.25).toDouble();
    case XpShape.cookie4:
      return 0.88 + 0.12 * cos(4 * t);
    case XpShape.cookie6:
      return 0.9 + 0.1 * cos(6 * t);
    case XpShape.cookie9:
      return 0.91 + 0.09 * cos(9 * t);
    case XpShape.cookie12:
      return 0.94 + 0.06 * cos(12 * t);
    case XpShape.clover:
      return 0.74 + 0.26 * pow(cos(2 * t).abs(), 0.6).toDouble();
    case XpShape.burst:
      final v = cos(8 * t);
      return 0.84 + 0.16 * v * v * v;
    case XpShape.flower:
      return 0.8 + 0.2 * cos(6 * t);
    case XpShape.ghost:
      return 0.89 + 0.11 * cos(5 * t);
  }
}

XpShape _xpSimple(XpShape s) => s == XpShape.circle || s == XpShape.pill ? s : XpShape.square;

Path xpShapePath(Size size, XpShape a, XpShape b, double mix, {double rot = 0}) {
  // Plain shapes only: circles and softly rounded squares.
  a = _xpSimple(a);
  b = _xpSimple(b);
  if (a == XpShape.square && b == XpShape.square) {
    return Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(min(size.width, size.height) * 0.06 + 2)));
  }
  final p = Path();
  final cx = size.width / 2, cy = size.height / 2;
  const n = 180;
  // Normalise so each shape just fills the box.
  double norm(XpShape s, double t) {
    final r = _xpR(s, t);
    if (s == XpShape.square || s == XpShape.pill) return r;
    return r;
  }

  for (var i = 0; i <= n; i++) {
    final t = 2 * pi * i / n;
    final tt = t + rot;
    final ra = norm(a, tt), rb = norm(b, tt);
    var r = ra + (rb - ra) * mix;
    var x = cos(t) * r, y = sin(t) * r;
    // Superellipse radii can exceed 1 on the diagonal; keep in box.
    x = x.clamp(-1.0, 1.0);
    y = y.clamp(-1.0, 1.0);
    final px = cx + size.width / 2 * x;
    final py = cy + size.height / 2 * y;
    if (i == 0) {
      p.moveTo(px, py);
    } else {
      p.lineTo(px, py);
    }
  }
  return p..close();
}

class XpShapeClipper extends CustomClipper<Path> {
  final XpShape a;
  final XpShape b;
  final double mix;
  final double rot;
  XpShapeClipper(this.a, [XpShape? b, this.mix = 0, this.rot = 0]) : b = b ?? a;
  @override
  Path getClip(Size size) {
    if (a == b && a == XpShape.circle) return Path()..addOval(Offset.zero & size);
    return xpShapePath(size, a, b, mix, rot: rot);
  }

  @override
  bool shouldReclip(XpShapeClipper o) =>
      o.a != a || o.b != b || o.mix != mix || o.rot != rot;
}

class XpShaped extends StatelessWidget {
  final XpShape shape;
  final Widget child;
  final double? size;
  final double rot;
  const XpShaped(
      {super.key, required this.shape, required this.child, this.size, this.rot = 0});
  @override
  Widget build(BuildContext context) {
    final c = ClipPath(clipper: XpShapeClipper(shape, shape, 0, rot), child: child);
    return size == null ? c : SizedBox(width: size, height: size, child: c);
  }
}

/// A shape that morphs (with a springy overshoot) whenever [shape] changes.
class XpMorph extends StatefulWidget {
  final XpShape shape;
  final Widget child;
  final double rot;
  final Duration duration;
  const XpMorph({
    super.key,
    required this.shape,
    required this.child,
    this.rot = 0,
    this.duration = const Duration(milliseconds: 520),
  });
  @override
  State<XpMorph> createState() => _XpMorphState();
}

class _XpMorphState extends State<XpMorph> with SingleTickerProviderStateMixin {
  late XpShape _from = widget.shape;
  late XpShape _to = widget.shape;
  late final AnimationController _c =
      AnimationController(vsync: this, duration: widget.duration, value: 1);

  @override
  void didUpdateWidget(XpMorph old) {
    super.didUpdateWidget(old);
    if (old.shape != widget.shape) {
      _from = _to;
      _to = widget.shape;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final m = Curves.easeOutBack.transform(_c.value);
        return ClipPath(
          clipper: XpShapeClipper(_from, _to, m, widget.rot),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ═══════════════════════════════ Squish ═══════════════════════════════

/// Squishes on press (wider, shorter) then springs back with a wobble.
class XpPress extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double amount;
  final bool haptic;
  const XpPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.amount = 1,
    this.haptic = true,
  });
  @override
  State<XpPress> createState() => _XpPressState();
}

class _XpPressState extends State<XpPress> with SingleTickerProviderStateMixin {
  late final AnimationController _p = AnimationController.unbounded(vsync: this, value: 0);
  static const _spring = SpringDescription(mass: 1, stiffness: 520, damping: 14);

  bool _held = false;

  void _down() {
    _held = true;
    _p.animateTo(1, duration: const Duration(milliseconds: 90), curve: Curves.easeOut);
  }

  /// Always plays the full squish, even for a quick tap.
  Future<void> _up() async {
    _held = false;
    if (_p.value < 0.95) {
      await _p.animateTo(1, duration: Duration(milliseconds: (90 * (1 - _p.value)).round() + 10), curve: Curves.easeOut);
    }
    if (!mounted || _held) return;
    _p.animateWith(SpringSimulation(_spring, _p.value, 0, -4));
  }

  @override
  void dispose() {
    _p.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return Listener(
      onPointerDown: enabled ? (_) => _down() : null,
      onPointerUp: enabled ? (_) => _up() : null,
      onPointerCancel: enabled ? (_) => _up() : null,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.lightImpact();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress == null
          ? null
          : () {
              HapticFeedback.mediumImpact();
              _up();
              widget.onLongPress!();
            },
      child: AnimatedBuilder(
        animation: _p,
        builder: (context, child) {
          final v = _p.value * widget.amount;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.diagonal3Values(1 - 0.05 * v, 1 - 0.11 * v, 1),
            child: child,
          );
        },
        child: widget.child,
      ),
      ),
    );
  }
}

/// Pops in with a little spring when first shown (lists, cards).
class XpPopIn extends StatefulWidget {
  final Widget child;
  final int index;
  const XpPopIn({super.key, required this.child, this.index = 0});
  @override
  State<XpPopIn> createState() => _XpPopInState();
}

class _XpPopInState extends State<XpPopIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 520));
  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 30 * min(widget.index, 10)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = Curves.easeOutBack.transform(_c.value);
        return Opacity(
          opacity: _c.value.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 18 * (1 - v)),
            child: Transform.scale(scale: 0.94 + 0.06 * v, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Round/square tonal icon button with squish.
class XpIconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? bg;
  final Color? fg;
  final double? radius;
  final String? tip;
  const XpIconBtn(this.icon,
      {super.key, this.onTap, this.size = 44, this.bg, this.fg, this.radius, this.tip});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final b = XpPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: bg ?? cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(radius ?? size / 2),
        ),
        child: Icon(icon, size: size * 0.48, color: fg ?? cs.onSurface),
      ),
    );
    return tip == null ? b : Tooltip(message: tip!, child: b);
  }
}

// ═══════════════════════════════ Art ═══════════════════════════════

String? xpHiRes(String? url) {
  if (url == null) return null;
  // YouTube Music thumbnails: ask for a big version.
  final m = RegExp(r'=w\d+-h\d+').firstMatch(url);
  if (m != null) return url.replaceFirst(m.group(0)!, '=w720-h720');
  if (url.contains('i.ytimg.com') && url.contains('/default')) {
    return url.replaceFirst(RegExp(r'/(mq|hq|sd)?default'), '/hqdefault');
  }
  return url;
}

Widget xpTrackArt(TrackItem t, {bool hiRes = false}) {
  final url = hiRes ? xpHiRes(t.artworkUrl) : t.artworkUrl;
  final fallback = FittedBox(
    fit: BoxFit.cover,
    clipBehavior: Clip.hardEdge,
    child: SizedBox(width: 200, height: 200, child: CustomAlbumArtwork(track: t)),
  );
  if (url == null || url.isEmpty) return fallback;
  return Image.network(
    url,
    fit: BoxFit.cover,
    width: double.infinity,
    height: double.infinity,
    gaplessPlayback: true,
    errorBuilder: (_, __, ___) => hiRes && t.artworkUrl != null
        ? Image.network(t.artworkUrl!, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback)
        : fallback,
  );
}

Widget xpUrlArt(String? url, {IconData icon = Icons.music_note_rounded}) {
  return Builder(builder: (context) {
    final cs = context.cs;
    final fb = Container(
      color: cs.surfaceContainerHighest,
      child: Icon(icon, color: cs.onSurfaceVariant, size: 28),
    );
    if (url == null || url.isEmpty) return fb;
    return Image.network(url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => fb);
  });
}

// ═══════════════════════════════ Wavy progress ═══════════════════════════════

class _XpWavePainter extends CustomPainter {
  final double frac;
  final double phase;
  final double amp;
  final Color active;
  final Color rest;
  final double stroke;
  final double wavelength;
  final bool thumb;
  _XpWavePainter({
    required this.frac,
    required this.phase,
    required this.amp,
    required this.active,
    required this.rest,
    required this.stroke,
    this.wavelength = 30,
    this.thumb = true,
  });

  @override
  void paint(Canvas canvas, Size s) {
    final y = s.height / 2;
    final x1 = (s.width * frac.clamp(0.0, 1.0));
    final gap = thumb ? 6.0 : 3.0;
    final pa = Paint()
      ..color = active
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final path = Path();
    final endWave = max(0.0, x1 - gap);
    for (double x = stroke / 2; x <= endWave; x += 1) {
      final yy = y + amp * sin(2 * pi * x / wavelength - phase);
      if (x <= stroke / 2) {
        path.moveTo(x, yy);
      } else {
        path.lineTo(x, yy);
      }
    }
    if (endWave > stroke / 2) canvas.drawPath(path, pa);
    final pr = Paint()
      ..color = rest
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    if (x1 + gap < s.width - stroke / 2) {
      canvas.drawLine(Offset(x1 + gap, y), Offset(s.width - stroke / 2, y), pr);
    }
    // Stop dot at the end.
    canvas.drawCircle(Offset(s.width - stroke / 2, y), stroke / 2, Paint()..color = active);
    if (thumb) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x1, y), width: stroke * 0.9, height: s.height * 0.9),
              Radius.circular(stroke)),
          Paint()..color = active);
    }
  }

  @override
  bool shouldRepaint(_XpWavePainter o) =>
      o.frac != frac || o.phase != phase || o.amp != amp || o.active != active || o.rest != rest;
}

/// Material 3 Expressive wavy seek bar: wiggles while playing, flattens on
/// pause, drag to seek.
class XpWaveSeek extends StatefulWidget {
  final double height;
  final double stroke;
  final bool showTimes;
  final bool interactive;
  final Color? active;
  final Color? rest;
  const XpWaveSeek({
    super.key,
    this.height = 30,
    this.stroke = 5,
    this.showTimes = true,
    this.interactive = true,
    this.active,
    this.rest,
  });
  @override
  State<XpWaveSeek> createState() => _XpWaveSeekState();
}

class _XpWaveSeekState extends State<XpWaveSeek> with TickerProviderStateMixin {
  late final AnimationController _phase =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final AnimationController _amp =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  StreamSubscription<bool>? _sub;
  double? _drag;

  @override
  void initState() {
    super.initState();
    _sync(audioHandler.player.playing);
    _sub = audioHandler.player.playingStream.listen(_sync);
  }

  void _sync(bool playing) {
    if (!mounted) return;
    if (playing) {
      if (!_phase.isAnimating) _phase.repeat();
      _amp.animateTo(1, curve: Curves.easeOutBack);
    } else {
      _amp.animateTo(0, curve: Curves.easeOut).whenComplete(() {
        if (mounted && !audioHandler.player.playing) _phase.stop();
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _phase.dispose();
    _amp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return StreamBuilder<Duration>(
      stream: audioHandler.player.positionStream,
      builder: (context, snap) {
        final pos = snap.data ?? audioHandler.player.position;
        final t = audioHandler.currentTrack;
        final dur = audioHandler.player.duration ??
            Duration(seconds: max(1, t?.durationSeconds ?? 1));
        final total = max(1, dur.inMilliseconds);
        final frac = _drag ?? (pos.inMilliseconds / total).clamp(0.0, 1.0);
        final shown = Duration(milliseconds: (frac * total).round());
        return LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth;
          double at(double x) => (x / w).clamp(0.0, 1.0);
          void commit() {
            final d = _drag;
            if (d != null) audioHandler.seek(Duration(milliseconds: (d * total).round()));
            setState(() => _drag = null);
          }

          final bar = AnimatedBuilder(
            animation: Listenable.merge([_phase, _amp]),
            builder: (context, _) => CustomPaint(
              size: Size(w, widget.height),
              painter: _XpWavePainter(
                frac: frac,
                phase: _phase.value * 2 * pi,
                amp: (widget.height * 0.14) * _amp.value * (_drag != null ? 0.4 : 1),
                active: widget.active ?? cs.primary,
                rest: widget.rest ?? cs.surfaceContainerHighest,
                stroke: _drag != null ? widget.stroke + 2 : widget.stroke,
                wavelength: widget.height * 1.2,
                thumb: widget.interactive,
              ),
            ),
          );
          final body = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: widget.height, width: w, child: bar),
              if (widget.showTimes)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(children: [
                    Text(formatDuration(shown),
                        style: xpT(12, c: cs.onSurfaceVariant, w: FontWeight.w600)),
                    const Spacer(),
                    Text(formatDuration(dur),
                        style: xpT(12, c: cs.onSurfaceVariant, w: FontWeight.w600)),
                  ]),
                ),
            ],
          );
          if (!widget.interactive) return body;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) {
              HapticFeedback.selectionClick();
              setState(() => _drag = at(d.localPosition.dx));
            },
            onHorizontalDragUpdate: (d) => setState(() => _drag = at(d.localPosition.dx)),
            onHorizontalDragEnd: (_) => commit(),
            onTapUp: (d) {
              _drag = at(d.localPosition.dx);
              commit();
            },
            child: body,
          );
        });
      },
    );
  }
}

// ═══════════════════════════════ Shared helpers ═══════════════════════════════

Route<T> xpRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 420),
      reverseTransitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (_, __, ___) => XpThemed(child: page),
      transitionsBuilder: (_, a, __, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return FadeTransition(
          opacity: c,
          child: SlideTransition(
            position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(c),
            child: child,
          ),
        );
      },
    );

void xpOpenShelf(BuildContext context, YtShelfItem it) {
  HapticFeedback.selectionClick();
  if (it.kind == 'album') {
    Navigator.of(context).push(xpRoute(XpCollectionPage.album(url: it.id, title: it.title, thumbnail: it.thumbnail)));
  } else if (it.kind == 'artist') {
    Navigator.of(context).push(xpRoute(XpArtistPage(url: it.id, name: it.title, thumbnail: it.thumbnail)));
  } else if (it.kind == 'playlist') {
    Navigator.of(context).push(xpRoute(it.id == 'LM'
        ? const XpCollectionPage.liked()
        : XpCollectionPage.youtube(playlistId: it.id, title: it.title, thumbnail: it.thumbnail)));
  } else {
    final t = YouTubeMusic.trackFromShelf(it, it.subtitle);
    audioHandler.playYouTubeTrack(t);
  }
}

void xpPlay(List<TrackItem> list, int i, {bool shuffle = false}) {
  if (list.isEmpty) return;
  audioHandler.setShuffleMode(shuffle ? AudioServiceShuffleMode.all : AudioServiceShuffleMode.none);
  audioHandler.playYouTubeList(list, shuffle ? Random().nextInt(list.length) : i);
}

List<TrackItem> xpLikedTracks() {
  final yt = YouTubeMusic.cachedPlaylistPage('LM', title: 'Liked Music')?.tracks ?? const <TrackItem>[];
  final local = audioHandler.tracks.where((t) => appState.isLiked(t.id)).toList();
  final seen = <String>{};
  return [
    for (final t in [...yt, ...local])
      if (seen.add(t.id)) t
  ];
}

void xpSnack(BuildContext context, String msg) {
  final cs = context.cs;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
    content: Text(msg, style: xpT(14, c: cs.onInverseSurface)),
    backgroundColor: cs.inverseSurface,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    duration: const Duration(seconds: 2),
  ));
}

/// A list row for a song.
class XpSongRow extends StatelessWidget {
  final TrackItem track;
  final VoidCallback onTap;
  final String? subtitle;
  final Widget? leading;
  final XpShape shape;
  final Playlist? inPlaylist;
  const XpSongRow({
    super.key,
    required this.track,
    required this.onTap,
    this.subtitle,
    this.leading,
    this.shape = XpShape.square,
    this.inPlaylist,
  });
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final playing = audioHandler.currentTrack?.id == track.id;
    return XpPress(
      amount: 0.5,
      onTap: onTap,
      onLongPress: () => showXpTrackMenu(context, track, inPlaylist: inPlaylist),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          if (leading != null) ...[leading!, const SizedBox(width: 10)],
          XpShaped(shape: shape, size: 52, child: xpTrackArt(track)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: xpT(15.5, c: playing ? cs.primary : cs.onSurface)),
                const SizedBox(height: 2),
                Text(subtitle ?? track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
              ],
            ),
          ),
          if (playing) ...[
            XpEqBars(color: cs.primary),
            const SizedBox(width: 4),
          ],
          IconButton(
            icon: Icon(Icons.more_vert_rounded, color: cs.onSurfaceVariant),
            onPressed: () => showXpTrackMenu(context, track, inPlaylist: inPlaylist),
          ),
        ]),
      ),
    );
  }
}

/// Little bouncing bars for the playing song.
class XpEqBars extends StatefulWidget {
  final Color color;
  const XpEqBars({super.key, required this.color});
  @override
  State<XpEqBars> createState() => _XpEqBarsState();
}

class _XpEqBarsState extends State<XpEqBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<bool>(
      stream: audioHandler.player.playingStream,
      initialData: audioHandler.player.playing,
      builder: (context, s) => AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final on = s.data ?? false;
          return SizedBox(
            width: 18,
            height: 16,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 3; i++)
                  Container(
                    width: 4,
                    height: on ? 4 + 12 * (0.5 + 0.5 * sin(2 * pi * _c.value + i * 2.1)).abs() : 4,
                    decoration: BoxDecoration(
                        color: widget.color, borderRadius: BorderRadius.circular(2)),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Section header: title + optional action.
Widget xpSection(BuildContext context, String title, {String? action, VoidCallback? onAction}) {
  final cs = context.cs;
  return Padding(
    padding: const EdgeInsets.fromLTRB(20, 22, 12, 10),
    child: Row(children: [
      Expanded(child: Text(title, style: xpT(19, w: FontWeight.w700))),
      if (action != null)
        XpPress(
          onTap: onAction,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Text(action, style: xpT(13, c: cs.onSurfaceVariant, w: FontWeight.w600)),
          ),
        ),
    ]),
  );
}

/// Filter chip with a check that pops in.
class XpChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  const XpChip({super.key, required this.label, required this.selected, required this.onTap, this.icon});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return XpPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutBack,
        height: 36,
        padding: EdgeInsets.symmetric(horizontal: selected ? 12 : 15),
        decoration: BoxDecoration(
          color: selected ? cs.secondaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(selected ? 18 : 10),
          border: Border.all(color: selected ? cs.secondaryContainer : cs.outlineVariant),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutBack,
            child: selected
                ? Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(Icons.check_rounded, size: 18, color: cs.onSecondaryContainer),
                  )
                : (icon != null
                    ? Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(icon, size: 18, color: cs.onSurfaceVariant),
                      )
                    : const SizedBox.shrink()),
          ),
          Text(label,
              style: xpT(13.5,
                  c: selected ? cs.onSecondaryContainer : cs.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

// ═══════════════════════════════ Shell ═══════════════════════════════

double xpBottomPad(BuildContext context) =>
    MediaQuery.of(context).padding.bottom + 80 + (audioHandler.currentTrack != null ? 82 : 0) + 16;

class _XpTabIn extends StatefulWidget {
  final bool active;
  final double dir;
  final Widget child;
  const _XpTabIn({required this.active, required this.dir, required this.child});
  @override
  State<_XpTabIn> createState() => _XpTabInState();
}

class _XpTabInState extends State<_XpTabIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 380), value: 1);
  @override
  void didUpdateWidget(_XpTabIn old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = Curves.easeOutCubic.transform(_c.value);
        final s = Curves.easeOutBack.transform(_c.value);
        return Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(28 * widget.dir * (1 - s), 0),
            child: Transform.scale(scale: 0.97 + 0.03 * v, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}

// ── Floating mini player ──
class XpMiniPlayer extends StatefulWidget {
  const XpMiniPlayer({super.key});
  @override
  State<XpMiniPlayer> createState() => _XpMiniPlayerState();
}

class _XpMiniPlayerState extends State<XpMiniPlayer> with TickerProviderStateMixin {
  late final AnimationController _dx = AnimationController.unbounded(vsync: this, value: 0);
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(seconds: 14));
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = audioHandler.player.playingStream.listen((p) {
      if (!mounted) return;
      if (p) {
        _spin.repeat();
      } else {
        _spin.stop();
      }
    });
    if (audioHandler.player.playing) _spin.repeat();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _dx.dispose();
    _spin.dispose();
    super.dispose();
  }

  void _end(double v) {
    final x = _dx.value;
    if (x < -70 || v < -600) {
      HapticFeedback.lightImpact();
      audioHandler.skipToNext();
    } else if (x > 70 || v > 600) {
      HapticFeedback.lightImpact();
      audioHandler.skipToPrevious();
    }
    _dx.animateWith(SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 380, damping: 18), x, 0, v / 400));
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListenableBuilder(
      listenable: xpNowPlaying,
      builder: (context, _) {
        final t = audioHandler.currentTrack;
        return AnimatedSize(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutBack,
          child: t == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                  child: GestureDetector(
                    onTap: () => openPlayer(context),
                    onVerticalDragEnd: (d) {
                      if ((d.primaryVelocity ?? 0) < -250) openPlayer(context);
                    },
                    onHorizontalDragUpdate: (d) => _dx.value += d.delta.dx,
                    onHorizontalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
                    child: AnimatedBuilder(
                      animation: _dx,
                      builder: (context, child) {
                        final k = (_dx.value.abs() / 300).clamp(0.0, 0.2);
                        return Transform.translate(
                          offset: Offset(_dx.value * 0.6, 0),
                          child: Transform(
                            alignment: Alignment.center,
                            transform: Matrix4.diagonal3Values(1 - k * 0.3, 1 - k * 0.5, 1),
                            child: child,
                          ),
                        );
                      },
                      child: Container(
                        height: 70,
                        decoration: BoxDecoration(
                          color: cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 24, offset: const Offset(0, 8)),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
                            Row(
                              children: [
                                const SizedBox(width: 10),
                                AnimatedBuilder(
                                  animation: _spin,
                                  builder: (context, child) => XpShaped(
                                    shape: XpShape.cookie9,
                                    rot: _spin.value * 2 * pi,
                                    size: 48,
                                    child: child!,
                                  ),
                                  child: xpTrackArt(t),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 380),
                                    transitionBuilder: (c, a) => FadeTransition(
                                      opacity: a,
                                      child: SlideTransition(
                                        position: Tween(begin: const Offset(0, 0.5), end: Offset.zero)
                                            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
                                        child: c,
                                      ),
                                    ),
                                    child: Column(
                                      key: ValueKey(t.id),
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15)),
                                        Text(t.artist,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: xpT(12.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                                      ],
                                    ),
                                  ),
                                ),
                                XpPlayButton(size: 48),
                                const SizedBox(width: 2),
                                IconButton(
                                  icon: Icon(Icons.skip_next_rounded, color: cs.onSurface, size: 28),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    audioHandler.skipToNext();
                                  },
                                ),
                                const SizedBox(width: 4),
                              ],
                            ),
                            const Positioned(
                              left: 16,
                              right: 16,
                              bottom: 3,
                              child: XpWaveSeek(height: 8, stroke: 2.6, showTimes: false, interactive: false),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

/// Play / pause button that morphs between a cookie (paused) and a rounded
/// square (playing), squishing when pressed.
class XpPlayButton extends StatelessWidget {
  final double size;
  final double? width;
  final Color? bg;
  final Color? fg;
  final XpShape playingShape;
  final XpShape pausedShape;
  const XpPlayButton({
    super.key,
    this.size = 64,
    this.width,
    this.bg,
    this.fg,
    this.playingShape = XpShape.square,
    this.pausedShape = XpShape.cookie9,
  });
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return StreamBuilder<PlaybackState>(
      stream: audioHandler.playbackState,
      builder: (context, snap) {
        final st = snap.data;
        final playing = st?.playing ?? audioHandler.player.playing;
        final loading = st?.processingState == AudioProcessingState.loading ||
            st?.processingState == AudioProcessingState.buffering;
        return XpPress(
          onTap: () => playing ? audioHandler.pause() : audioHandler.play(),
          child: XpMorph(
            shape: playing ? playingShape : pausedShape,
            child: Container(
              width: width ?? size,
              height: size,
              color: bg ?? cs.primary,
              alignment: Alignment.center,
              child: loading
                  ? SizedBox(
                      width: size * 0.36,
                      height: size * 0.36,
                      child: CircularProgressIndicator(strokeWidth: 3, color: fg ?? cs.onPrimary))
                  : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      transitionBuilder: (c, a) => ScaleTransition(
                          scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: c),
                      child: Icon(
                        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        key: ValueKey(playing),
                        size: size * 0.5,
                        color: fg ?? cs.onPrimary,
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════ Home ═══════════════════════════════

Widget _cardRow(List<Widget> cards, {double height = 196}) => SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, i) => XpPopIn(index: i, child: cards[i]),
      ),
    );

/// One YouTube Music home shelf: songs as a list, everything else as cards.
class XpShelf extends StatelessWidget {
  final YtShelf shelf;
  final int shapeIndex;
  final bool compact;
  const XpShelf({super.key, required this.shelf, required this.shapeIndex, this.compact = false});
  @override
  Widget build(BuildContext context) {
    final songs = shelf.kind == 'song' || shelf.items.every((i) => i.kind == 'video');
    if (songs) {
      final list = [for (final it in shelf.items) YouTubeMusic.trackFromShelf(it, it.subtitle)];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          xpSection(context, shelf.title.isEmpty ? 'For you' : shelf.title,
              action: list.length > 4 ? 'Play all' : null, onAction: () {
            xpPlay(list, 0);
            openPlayer(context);
          }),
          for (var i = 0; i < min(4, list.length); i++)
            XpPopIn(
              index: i,
              child: XpSongRow(
                track: list[i],
                shape: i.isEven ? XpShape.square : XpShape.cookie12,
                onTap: () => xpPlay(list, i),
              ),
            ),
        ],
      );
    }
    final shape = kXpCardShapes[shapeIndex % kXpCardShapes.length];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        xpSection(context, shelf.title.isEmpty ? 'For you' : shelf.title),
        _cardRow([
          for (final it in shelf.items)
            XpCard(
              art: xpUrlArt(it.thumbnail),
              title: it.title,
              sub: it.subtitle,
              size: compact ? 108 : 136,
              shape: it.kind == 'artist' ? XpShape.circle : shape,
              onTap: () => xpOpenShelf(context, it),
            ),
        ], height: compact ? 166 : 196),
      ],
    );
  }
}

class XpCard extends StatelessWidget {
  final Widget art;
  final String title;
  final String sub;
  final XpShape shape;
  final VoidCallback onTap;
  final double size;
  const XpCard({
    super.key,
    required this.art,
    required this.title,
    required this.sub,
    required this.shape,
    required this.onTap,
    this.size = 136,
  });
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return XpPress(
      onTap: onTap,
      amount: 0.7,
      child: SizedBox(
        width: size,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            XpShaped(shape: shape, size: size, child: art),
            const SizedBox(height: 8),
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(14)),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: xpT(12.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

/// Connected button group: the pressed button grows, its neighbours make room.
class XpGroupItem {
  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;
  final double weight;
  const XpGroupItem(this.icon, this.label, this.bg, this.fg, this.onTap, {this.weight = 1});
}

class XpButtonGroup extends StatefulWidget {
  final List<XpGroupItem> items;
  final double height;
  final bool showLabels;
  const XpButtonGroup({super.key, required this.items, this.height = 58, this.showLabels = true});
  @override
  State<XpButtonGroup> createState() => _XpButtonGroupState();
}

class _XpButtonGroupState extends State<XpButtonGroup> with TickerProviderStateMixin {
  late List<AnimationController> _p = _make();

  List<AnimationController> _make() => [
        for (final _ in widget.items) AnimationController.unbounded(vsync: this, value: 0),
      ];

  @override
  void didUpdateWidget(XpButtonGroup old) {
    super.didUpdateWidget(old);
    if (old.items.length != widget.items.length) {
      for (final c in _p) {
        c.dispose();
      }
      _p = _make();
    }
  }

  @override
  void dispose() {
    for (final c in _p) {
      c.dispose();
    }
    super.dispose();
  }

  void _down(int i) =>
      _p[i].animateTo(1, duration: const Duration(milliseconds: 110), curve: Curves.easeOut);
  Future<void> _up(int i) async {
    if (_p[i].value < 0.9) {
      await _p[i].animateTo(1, duration: const Duration(milliseconds: 80), curve: Curves.easeOut);
    }
    if (!mounted) return;
    _p[i].animateWith(SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 420, damping: 13), _p[i].value, 0, -3));
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    return SizedBox(
      height: widget.height,
      child: LayoutBuilder(builder: (context, c) {
        return AnimatedBuilder(
          animation: Listenable.merge(_p),
          builder: (context, _) {
            const gap = 4.0;
            final avail = c.maxWidth - gap * (n - 1);
            final ws = [for (var i = 0; i < n; i++) widget.items[i].weight + 0.35 * _p[i].value];
            final sum = ws.fold<double>(0, (a, b) => a + b);
            final h = widget.height;
            return Row(
              children: [
                for (var i = 0; i < n; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (_) => _down(i),
                    onTapUp: (_) => _up(i),
                    onTapCancel: () => _up(i),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      widget.items[i].onTap();
                    },
                    child: Container(
                      width: avail * ws[i] / sum,
                      height: h,
                      decoration: BoxDecoration(
                        color: widget.items[i].bg,
                        borderRadius: BorderRadius.horizontal(
                          left: Radius.circular(i == 0 ? h / 2 : 10 + (h / 2 - 10) * _p[i].value.clamp(0.0, 1.0)),
                          right: Radius.circular(i == n - 1 ? h / 2 : 10 + (h / 2 - 10) * _p[i].value.clamp(0.0, 1.0)),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(widget.items[i].icon, color: widget.items[i].fg, size: widget.height * 0.38),
                            if (widget.showLabels && widget.items[i].label.isNotEmpty) ...[
                              const SizedBox(width: 7),
                              Text(widget.items[i].label, style: xpT(14.5, c: widget.items[i].fg, w: FontWeight.w700)),
                            ],
                          ]),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );
          },
        );
      }),
    );
  }
}

class _XpSegmented extends StatelessWidget {
  final List<String> options;
  final int index;
  final ValueChanged<int> onChanged;
  const _XpSegmented({required this.options, required this.index, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(22)),
      child: LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth / options.length;
        return Stack(children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            left: w * index,
            top: 0,
            bottom: 0,
            width: w,
            child: Container(
              decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(18)),
            ),
          ),
          Row(children: [
            for (var i = 0; i < options.length; i++)
              Expanded(
                child: XpPress(
                  onTap: () => onChanged(i),
                  child: Center(
                    child: Text(options[i],
                        style: xpT(14,
                            w: i == index ? FontWeight.w800 : FontWeight.w600,
                            c: i == index ? cs.onSecondaryContainer : cs.onSurfaceVariant)),
                  ),
                ),
              ),
          ]),
        ]);
      }),
    );
  }
}

class _XpEmpty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final (String, VoidCallback)? action;
  const _XpEmpty({required this.icon, required this.title, required this.sub, this.action});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 40, 32, 20),
      child: Column(children: [
        XpShaped(
          shape: XpShape.clover,
          size: 84,
          child: Container(color: cs.secondaryContainer, child: Icon(icon, size: 36, color: cs.onSecondaryContainer)),
        ),
        const SizedBox(height: 16),
        Text(title, textAlign: TextAlign.center, style: xpT(18, w: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(sub, textAlign: TextAlign.center, style: xpT(14, w: FontWeight.w500, c: cs.onSurfaceVariant)),
        if (action != null) ...[
          const SizedBox(height: 16),
          XpPress(
            onTap: action!.$2,
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(23)),
              child: Text(action!.$1, style: xpT(15, c: cs.onPrimary, w: FontWeight.w700)),
            ),
          ),
        ],
      ]),
    );
  }
}

/// Material 3 Expressive loading indicator: a shape that morphs and spins.
class XpLoading extends StatefulWidget {
  final double size;
  const XpLoading({super.key, this.size = 48});
  @override
  State<XpLoading> createState() => _XpLoadingState();
}

class _XpLoadingState extends State<XpLoading> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  static const _seq = [XpShape.cookie9, XpShape.clover, XpShape.burst, XpShape.flower, XpShape.pill];
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final f = _c.value * _seq.length;
        final i = f.floor() % _seq.length;
        final m = Curves.easeInOutBack.transform((f - f.floor()).clamp(0.0, 1.0));
        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: ClipPath(
            clipper: XpShapeClipper(_seq[i], _seq[(i + 1) % _seq.length], m.clamp(0.0, 1.0), _c.value * 4 * pi),
            child: ColoredBox(color: cs.primary),
          ),
        );
      },
    );
  }
}

String xpHoursLabel(int secs) {
  if (secs >= 3600) return '${(secs / 3600).toStringAsFixed(secs >= 36000 ? 0 : 1)}h';
  return '${(secs / 60).round()}m';
}

/// Top tracks over the given days, by plays then seconds.
List<(String, int)> xpTopTracks(Set<String> days, int n) {
  final s = ListenStats.i;
  final plays = <String, int>{};
  for (final d in days) {
    s.plays[d]?.forEach((id, p) => plays[id] = (plays[id] ?? 0) + p);
  }
  if (plays.isEmpty) {
    for (final d in days) {
      s.days[d]?.forEach((id, secs) => plays[id] = (plays[id] ?? 0) + (secs ~/ 60));
    }
  }
  final l = plays.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return [for (final e in l.take(n)) (e.key, e.value)];
}

// ═══════════════════════════════ Search ═══════════════════════════════

class XpSearchPage extends StatefulWidget {
  final bool back;
  final String? initialQuery;
  final int initialFilter;
  const XpSearchPage({super.key, this.back = false, this.initialQuery, this.initialFilter = 0});
  @override
  State<XpSearchPage> createState() => _XpSearchPageState();
}

class _XpSearchPageState extends State<XpSearchPage> {
  final TextEditingController _q = TextEditingController();
  final FocusNode _focus = FocusNode();
  Timer? _debounce;
  int _filter = 0;
  bool _busy = false;
  String _last = '';
  List<TrackItem> _songs = [];
  List<YtArtist> _artists = [];
  List<YtAlbum> _albums = [];
  List<YtPlaylistRef> _playlists = [];
  List<YtVideoResult> _videos = [];

  static const _filters = ['All', 'Songs', 'Artists', 'Albums', 'Playlists', 'Videos'];
  static const _genres = [
    ('Hip-Hop', Icons.mic_external_on_rounded, XpShape.clover),
    ('Chill', Icons.spa_rounded, XpShape.cookie9),
    ('Workout', Icons.fitness_center_rounded, XpShape.burst),
    ('Focus', Icons.center_focus_strong_rounded, XpShape.pill),
    ('Throwback', Icons.history_rounded, XpShape.flower),
    ('Sad', Icons.water_drop_rounded, XpShape.ghost),
    ('Party', Icons.celebration_rounded, XpShape.cookie12),
    ('R&B', Icons.favorite_rounded, XpShape.cookie6),
  ];

  @override
  void initState() {
    super.initState();
    _filter = widget.initialFilter;
    final q = widget.initialQuery;
    if (q != null && q.isNotEmpty) {
      _q.text = q;
      WidgetsBinding.instance.addPostFrameCallback((_) => _run(q));
    } else if (widget.back) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    _focus.dispose();
    super.dispose();
  }

  List<String> get _history {
    try {
      return YouTubeMusic.prefs?.getStringList('search_history') ?? const [];
    } catch (_) {
      return const [];
    }
  }

  void _remember(String q) {
    final list = [q, ..._history.where((x) => x.toLowerCase() != q.toLowerCase())].take(12).toList();
    YouTubeMusic.prefs?.setStringList('search_history', list);
  }

  void _changed(String v) {
    _debounce?.cancel();
    setState(() {});
    if (v.trim().isEmpty) {
      setState(() => _last = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 380), () => _run(v.trim()));
  }

  Future<void> _run(String q, {bool save = false}) async {
    if (q.isEmpty) return;
    if (save) _remember(q);
    setState(() {
      _busy = true;
      _last = q;
    });
    try {
      switch (_filter) {
        case 0:
          final r = await Future.wait([
            YouTubeMusic.searchArtists(q).catchError((_) => <YtArtist>[]),
            YouTubeMusic.search(q).catchError((_) => <TrackItem>[]),
            YouTubeMusic.searchAlbums(q).catchError((_) => <YtAlbum>[]),
            YouTubeMusic.searchPlaylists(q).catchError((_) => <YtPlaylistRef>[]),
          ]);
          if (!mounted || q != _last) return;
          setState(() {
            _artists = r[0] as List<YtArtist>;
            _songs = r[1] as List<TrackItem>;
            _albums = r[2] as List<YtAlbum>;
            _playlists = r[3] as List<YtPlaylistRef>;
          });
          break;
        case 1:
          final r = await YouTubeMusic.search(q);
          if (mounted && q == _last) setState(() => _songs = r);
          break;
        case 2:
          final r = await YouTubeMusic.searchArtists(q);
          if (mounted && q == _last) setState(() => _artists = r);
          break;
        case 3:
          final r = await YouTubeMusic.searchAlbums(q);
          if (mounted && q == _last) setState(() => _albums = r);
          break;
        case 4:
          final r = await YouTubeMusic.searchPlaylists(q);
          if (mounted && q == _last) setState(() => _playlists = r);
          break;
        default:
          final r = await YouTubeMusic.searchVideos(q);
          if (mounted && q == _last) setState(() => _videos = r);
      }
    } catch (_) {}
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _voice() async {
    try {
      final t = await const MethodChannel('com.alexlmp.app/media')
          .invokeMethod<String>('listen', {'prompt': 'Search music'});
      if (t != null && t.trim().isNotEmpty) {
        _q.text = t.trim();
        _run(t.trim(), save: true);
      }
    } catch (_) {
      if (mounted) xpSnack(context, "Voice search isn't available");
    }
  }

  void _openArtist(YtArtist a) => Navigator.of(context)
      .push(xpRoute(XpArtistPage(url: a.url, name: a.name, thumbnail: a.thumbnail)));
  void _openAlbum(YtAlbum a) => Navigator.of(context)
      .push(xpRoute(XpCollectionPage.album(url: a.url, title: a.title, thumbnail: a.thumbnail)));
  void _openPlaylist(YtPlaylistRef p) => Navigator.of(context)
      .push(xpRoute(XpCollectionPage.youtube(playlistId: p.playlistId, title: p.title, thumbnail: p.thumbnail)));

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final top = MediaQuery.of(context).padding.top;
    final kb = MediaQuery.of(context).viewInsets.bottom;
    final bottom = max(xpBottomPad(context), kb + 20);
    return Column(
      children: [
        SizedBox(height: top + 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            height: 58,
            decoration: BoxDecoration(
              color: _focus.hasFocus ? cs.surfaceContainerHighest : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(29),
            ),
            child: Row(children: [
              if (widget.back)
                IconButton(icon: Icon(Icons.arrow_back_rounded, color: cs.onSurface), onPressed: () => Navigator.maybePop(context))
              else ...[
                const SizedBox(width: 18),
                Icon(Icons.search_rounded, color: cs.onSurface),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: Focus(
                  onFocusChange: (_) => setState(() {}),
                  child: TextField(
                    controller: _q,
                    focusNode: _focus,
                    textInputAction: TextInputAction.search,
                    style: xpT(16.5, w: FontWeight.w500),
                    cursorColor: cs.primary,
                    decoration: InputDecoration(
                      hintText: 'Search music',
                      hintStyle: xpT(16.5, w: FontWeight.w500, c: cs.onSurfaceVariant),
                      border: InputBorder.none,
                      isCollapsed: true,
                    ),
                    onChanged: _changed,
                    onSubmitted: (v) => _run(v.trim(), save: true),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                child: _q.text.isNotEmpty
                    ? IconButton(
                        key: const ValueKey('x'),
                        icon: Icon(Icons.close_rounded, color: cs.onSurfaceVariant),
                        onPressed: () {
                          _q.clear();
                          _changed('');
                        },
                      )
                    : IconButton(
                        key: const ValueKey('mic'),
                        icon: Icon(Icons.mic_rounded, color: cs.onSurfaceVariant),
                        onPressed: _voice,
                      ),
              ),
              const SizedBox(width: 6),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 380),
          curve: Curves.easeOutBack,
          child: _q.text.trim().isEmpty
              ? const SizedBox(width: double.infinity, height: 8)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _filters.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, i) => XpChip(
              label: _filters[i],
              selected: _filter == i,
              onTap: () {
                setState(() => _filter = i);
                if (_q.text.trim().isNotEmpty) _run(_q.text.trim());
              },
            ),
          ),
                  ),
                ),
        ),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            child: _q.text.trim().isEmpty
                ? _idle(context, bottom)
                : (_busy && _songs.isEmpty && _artists.isEmpty && _albums.isEmpty && _playlists.isEmpty && _videos.isEmpty
                    ? const Center(child: XpLoading())
                    : _results(context, bottom)),
          ),
        ),
      ],
    );
  }

  Widget _idle(BuildContext context, double bottom) {
    final cs = context.cs;
    final h = _history;
    final tones = [
      (cs.primaryContainer, cs.onPrimaryContainer),
      (cs.tertiaryContainer, cs.onTertiaryContainer),
      (cs.secondaryContainer, cs.onSecondaryContainer),
    ];
    return ListView(
      key: const ValueKey('idle'),
      padding: EdgeInsets.only(bottom: bottom),
      children: [
        if (h.isNotEmpty) ...[
          xpSection(context, 'Recent', action: 'Clear', onAction: () {
            YouTubeMusic.prefs?.setStringList('search_history', []);
            setState(() {});
          }),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final q in h)
                XpChip(
                  label: q,
                  icon: Icons.history_rounded,
                  selected: false,
                  onTap: () {
                    _q.text = q;
                    _run(q, save: true);
                  },
                ),
            ]),
          ),
        ],
        xpSection(context, 'Browse'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.65,
            children: [
              for (var i = 0; i < _genres.length; i++)
                XpPopIn(
                  index: i,
                  child: XpPress(
                    onTap: () {
                      final q = '${_genres[i].$1} music';
                      _q.text = q;
                      setState(() => _filter = 4);
                      _run(q, save: true);
                    },
                    child: Container(
                      decoration: BoxDecoration(color: tones[i % 3].$1, borderRadius: BorderRadius.circular(24)),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(children: [
                        Positioned(
                          left: 16,
                          top: 14,
                          child: Text(_genres[i].$1, style: xpT(18, c: tones[i % 3].$2, w: FontWeight.w800)),
                        ),
                        Positioned(
                          right: -14,
                          bottom: -14,
                          child: Transform.rotate(
                            angle: 0.3,
                            child: XpShaped(
                              shape: _genres[i].$3,
                              size: 78,
                              child: Container(
                                color: tones[i % 3].$2.withOpacity(0.18),
                                alignment: const Alignment(-0.2, -0.2),
                                child: Icon(_genres[i].$2, color: tones[i % 3].$2, size: 28),
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _results(BuildContext context, double bottom) {
    final cs = context.cs;
    final kids = <Widget>[];
    void songs(List<TrackItem> list, int limit) {
      for (var i = 0; i < min(limit, list.length); i++) {
        kids.add(XpPopIn(index: i, child: XpSongRow(track: list[i], onTap: () => xpPlay(list, i))));
      }
    }

    Widget artistRow(YtArtist a) => XpPress(
          amount: 0.5,
          onTap: () => _openArtist(a),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              XpShaped(shape: XpShape.cookie12, size: 56, child: xpUrlArt(a.thumbnail, icon: Icons.person_rounded)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(16)),
                  Text('Artist', style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                ]),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
            ]),
          ),
        );
    Widget albumRow(String? thumb, String t, String s, VoidCallback tap) => XpPress(
          amount: 0.5,
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              XpShaped(shape: XpShape.square, size: 56, child: xpUrlArt(thumb)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15.5)),
                  Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                ]),
              ),
            ]),
          ),
        );

    switch (_filter) {
      case 0:
        if (_artists.isNotEmpty) {
          final a = _artists.first;
          kids.add(Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: XpPress(
              amount: 0.5,
              onTap: () => _openArtist(a),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(32)),
                child: Row(children: [
                  XpShaped(shape: XpShape.cookie9, size: 86, child: xpUrlArt(xpHiRes(a.thumbnail), icon: Icons.person_rounded)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('TOP RESULT', style: xpT(11.5, c: cs.onPrimaryContainer.withOpacity(0.8), ls: 0.8, w: FontWeight.w800)),
                      Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: xpT(24, c: cs.onPrimaryContainer, w: FontWeight.w800)),
                      Text('Artist', style: xpT(13, c: cs.onPrimaryContainer.withOpacity(0.8))),
                    ]),
                  ),
                  XpIconBtn(Icons.arrow_forward_rounded, bg: cs.primary, fg: cs.onPrimary, radius: 16,
                      onTap: () => _openArtist(a)),
                ]),
              ),
            ),
          ));
        }
        if (_songs.isNotEmpty) {
          kids.add(xpSection(context, 'Songs', action: 'See all', onAction: () {
            setState(() => _filter = 1);
          }));
          songs(_songs, 5);
        }
        if (_albums.isNotEmpty) {
          kids.add(xpSection(context, 'Albums'));
          kids.add(_cardRow([
            for (final a in _albums)
              XpCard(art: xpUrlArt(a.thumbnail), title: a.title, sub: a.artist, shape: XpShape.square, onTap: () => _openAlbum(a)),
          ]));
        }
        if (_artists.length > 1) {
          kids.add(xpSection(context, 'Artists'));
          kids.add(_cardRow([
            for (final a in _artists.skip(1))
              XpCard(art: xpUrlArt(a.thumbnail, icon: Icons.person_rounded), title: a.name, sub: 'Artist', shape: XpShape.circle, onTap: () => _openArtist(a)),
          ]));
        }
        if (_playlists.isNotEmpty) {
          kids.add(xpSection(context, 'Playlists'));
          kids.add(_cardRow([
            for (var i = 0; i < _playlists.length; i++)
              XpCard(
                  art: xpUrlArt(_playlists[i].thumbnail),
                  title: _playlists[i].title,
                  sub: _playlists[i].subtitle,
                  shape: kXpCardShapes[i % kXpCardShapes.length],
                  onTap: () => _openPlaylist(_playlists[i])),
          ]));
        }
        break;
      case 1:
        songs(_songs, 60);
        break;
      case 2:
        for (final a in _artists) {
          kids.add(artistRow(a));
        }
        break;
      case 3:
        for (final a in _albums) {
          kids.add(albumRow(a.thumbnail, a.title, a.artist, () => _openAlbum(a)));
        }
        break;
      case 4:
        for (final p in _playlists) {
          kids.add(albumRow(p.thumbnail, p.title, p.subtitle, () => _openPlaylist(p)));
        }
        break;
      default:
        for (var i = 0; i < _videos.length; i++) {
          final v = _videos[i];
          kids.add(XpSongRow(
            track: v.track,
            subtitle: '${v.track.artist}${v.uploaded == null ? '' : ' · ${v.uploaded}'}',
            onTap: () => xpPlay([for (final x in _videos) x.track], i),
          ));
        }
    }
    if (kids.isEmpty) {
      return _XpEmpty(icon: Icons.search_off_rounded, title: 'Nothing found', sub: 'Try another search.');
    }
    return ListView(
      key: ValueKey('res$_filter$_last'),
      padding: EdgeInsets.only(bottom: bottom),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: kids,
    );
  }
}

// ═══════════════════════════════ Library ═══════════════════════════════

class XpStatsPage extends StatefulWidget {
  final bool inTab;
  const XpStatsPage({super.key, this.inTab = false});
  @override
  State<XpStatsPage> createState() => _XpStatsPageState();
}

class _XpStatsPageState extends State<XpStatsPage> {
  int _range = 1; // 0 week, 1 month, 2 all time

  Set<String> _days() {
    final s = ListenStats.i;
    final today = ListenStats.today();
    if (_range == 2) return s.days.keys.toSet();
    final n = _range == 0 ? 7 : 30;
    return {for (var i = 0; i < n; i++) ListenStats.dayKey(today.subtract(Duration(days: i)))};
  }

  int _streak() {
    final s = ListenStats.i;
    var d = ListenStats.today();
    var n = 0;
    if (s.dayTotal(ListenStats.dayKey(d)) == 0) d = d.subtract(const Duration(days: 1));
    while (s.dayTotal(ListenStats.dayKey(d)) > 0) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final s = ListenStats.i;
    final days = _days();
    final secs = days.fold<int>(0, (a, d) => a + s.dayTotal(d));
    final hours = List<int>.filled(24, 0);
    for (final d in days) {
      final h = s.hours[d];
      if (h == null) continue;
      for (var i = 0; i < min(24, h.length); i++) {
        hours[i] += h[i];
      }
    }
    final peakH = hours.fold<int>(1, (a, b) => max(a, b));
    final top = xpTopTracks(days, 10);
    final artists = <String, int>{};
    final allTop = xpTopTracks(days, 300);
    for (final (id, p) in allTop) {
      final a = s.artistOf(id);
      artists[a] = (artists[a] ?? 0) + p;
    }
    final topArtists = artists.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final streak = _streak();
    final bestHour = hours.indexOf(peakH);
    String hourName(int h) => h == 0 ? '12 AM' : (h < 12 ? '$h AM' : (h == 12 ? '12 PM' : '${h - 12} PM'));

    return Scaffold(
      backgroundColor: cs.surface,
      body: CustomScrollView(
        slivers: [
          SliverAppBar.large(
            backgroundColor: cs.surface,
            surfaceTintColor: Colors.transparent,
            title: Text('Your stats', style: xpT(30, w: FontWeight.w800)),
            automaticallyImplyLeading: false,
            leading: widget.inTab
                ? null
                : IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _XpSegmented(
                options: const ['Week', 'Month', 'All time'],
                index: _range,
                onChanged: (i) => setState(() => _range = i),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Expanded(
                  flex: 6,
                  child: Container(
                    height: 168,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(32)),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(children: [
                      Positioned(
                        right: -30,
                        bottom: -34,
                        child: XpShaped(shape: XpShape.burst, size: 120, child: ColoredBox(color: cs.primary.withOpacity(0.5))),
                      ),
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('MINUTES', style: xpT(11.5, c: cs.onPrimaryContainer, ls: 0.8, w: FontWeight.w800)),
                        const SizedBox(height: 6),
                        TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: secs / 60),
                          duration: const Duration(milliseconds: 1100),
                          curve: Curves.easeOutCubic,
                          builder: (_, v, __) => FittedBox(
                            child: Text(v.round().toString(), style: xpT(46, c: cs.onPrimaryContainer, w: FontWeight.w900)),
                          ),
                        ),
                        Text(xpHoursLabel(secs), style: xpT(13.5, c: cs.onPrimaryContainer.withOpacity(0.85))),
                      ]),
                    ]),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 5,
                  child: Column(children: [
                    _mini(context, 'STREAK', '$streak ${streak == 1 ? 'day' : 'days'}', Icons.local_fire_department_rounded,
                        cs.surfaceContainerHigh, cs.onSurface),
                    const SizedBox(height: 10),
                    _mini(context, 'PEAK HOUR', secs == 0 ? '—' : hourName(bestHour), Icons.schedule_rounded,
                        cs.tertiaryContainer, cs.onTertiaryContainer),
                  ]),
                ),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(28)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('LISTENING BY HOUR', style: xpT(11.5, c: cs.onSurfaceVariant, ls: 0.8, w: FontWeight.w800)),
                const SizedBox(height: 12),
                SizedBox(
                  height: 80,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    for (var i = 0; i < 24; i++) ...[
                      if (i > 0) const SizedBox(width: 3),
                      Expanded(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: hours[i] / peakH),
                          duration: Duration(milliseconds: 400 + 25 * i),
                          curve: Curves.easeOutBack,
                          builder: (_, v, __) => Container(
                            height: max(4.0, 80 * v.clamp(0.0, 1.1)),
                            decoration: BoxDecoration(
                              color: hours[i] == peakH && peakH > 1 ? cs.primary : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  for (final l in ['12a', '6a', '12p', '6p', '12a'])
                    Expanded(child: Text(l, textAlign: TextAlign.center, style: xpT(11, c: cs.onSurfaceVariant))),
                ]),
              ]),
            ),
          ),
          if (topArtists.isNotEmpty) ...[
            SliverToBoxAdapter(child: xpSection(context, 'Top artists')),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 150,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: min(10, topArtists.length),
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (_, i) {
                    final name = topArtists[i].key;
                    final id = allTop.firstWhere((e) => s.artistOf(e.$1) == name, orElse: () => allTop.first).$1;
                    final t = s.trackFor(id);
                    return XpPopIn(
                      index: i,
                      child: SizedBox(
                        width: 100,
                        child: Column(children: [
                          XpShaped(
                            shape: i == 0 ? XpShape.burst : XpShape.cookie12,
                            size: 96,
                            child: t == null ? Container(color: cs.secondaryContainer) : xpTrackArt(t),
                          ),
                          const SizedBox(height: 8),
                          Text('${i + 1}. $name', maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(13.5)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(child: xpSection(context, 'Top songs')),
          if (top.isEmpty)
            SliverToBoxAdapter(
              child: _XpEmpty(icon: Icons.insights_rounded, title: 'No listening yet', sub: 'Play some music and come back.'),
            )
          else
            SliverList.builder(
              itemCount: top.length,
              itemBuilder: (_, i) {
                final t = s.trackFor(top[i].$1);
                if (t == null) return const SizedBox.shrink();
                return XpPopIn(
                  index: i,
                  child: XpSongRow(
                    track: t,
                    subtitle: '${t.artist} · ${top[i].$2} plays',
                    shape: i == 0 ? XpShape.cookie9 : XpShape.square,
                    leading: SizedBox(
                      width: 26,
                      child: Text('${i + 1}', style: xpT(18, c: cs.primary, w: FontWeight.w900)),
                    ),
                    onTap: () => audioHandler.playYouTubeTrack(t),
                  ),
                );
              },
            ),
          SliverToBoxAdapter(child: SizedBox(height: widget.inTab ? xpBottomPad(context) : 60)),
        ],
      ),
    );
  }

  Widget _mini(BuildContext context, String label, String value, IconData icon, Color bg, Color fg) {
    return Container(
      height: 79,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Row(children: [
          Icon(icon, size: 15, color: fg.withOpacity(0.8)),
          const SizedBox(width: 4),
          Text(label, style: xpT(11, c: fg.withOpacity(0.8), ls: 0.8, w: FontWeight.w800)),
        ]),
        const SizedBox(height: 2),
        FittedBox(child: Text(value, style: xpT(22, c: fg, w: FontWeight.w900))),
      ]),
    );
  }
}

// ═══════════════════════════════ Player ═══════════════════════════════

const List<(String, String, String, IconData)> kPmLayouts = [
  ('stream', 'Stream', 'Clean dark streaming look: Home, Search and Your Library', Icons.graphic_eq_rounded),
  ('playmusic', 'Play Music', 'Home, Recents, Library and Browse with a side menu', Icons.headphones_rounded),
  ('expressive', 'Expressive', 'The shape-heavy layout with Search and You tabs', Icons.auto_awesome_rounded),
];


// Optional visual treatments. The existing player remains the default.
const _xpPlayerLooks = <(String, String, String, IconData)>[
  ('follow', 'Match app style', 'Use the matching player layout', Icons.auto_awesome_rounded),
  ('studio', 'Studio', 'Artwork and playback console', Icons.album_outlined),
  ('nothing', 'Nothing OS', 'Monochrome control deck', Icons.grid_view_rounded),
  ('classic', 'Classic', 'The original minimal player', Icons.crop_square_rounded),
  ('afterglow', 'Afterglow', 'Soft gradients from your cover art', Icons.gradient_rounded),
  ('vinyl', 'Vinyl', 'Round artwork with a record-style frame', Icons.album_outlined),
];

String get _xpPlayerPreference {
  final v = appState.str('revived_player_look', 'follow');
  return _xpPlayerLooks.any((x) => x.$1 == v) ? v : 'follow';
}
String get _xpPlayerLook => _xpPlayerPreference == 'follow' ? _revivedLook : _xpPlayerPreference;

class _XpPlayerBackdrop extends StatefulWidget {
  final TrackItem track;
  const _XpPlayerBackdrop({required this.track});

  @override
  State<_XpPlayerBackdrop> createState() => _XpPlayerBackdropState();
}

class _XpPlayerBackdropState extends State<_XpPlayerBackdrop> {
  late Future<Color?> _color;

  @override
  void initState() {
    super.initState();
    _color = spArtColor(widget.track);
  }

  @override
  void didUpdateWidget(covariant _XpPlayerBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id ||
        oldWidget.track.artworkUrl != widget.track.artworkUrl) {
      _color = spArtColor(widget.track);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final dark = cs.brightness == Brightness.dark;
    return FutureBuilder<Color?>(
      future: _color,
      builder: (context, snapshot) {
        final seed = snapshot.data ?? cs.primary;
        final tint = Color.lerp(cs.surface, seed, dark ? 0.25 : 0.13)!;
        return AnimatedContainer(
          duration: MediaQuery.of(context).disableAnimations
              ? Duration.zero : const Duration(milliseconds: 550),
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0.0, -0.55),
              radius: 1.2,
              colors: [tint, Color.lerp(tint, cs.surface, 0.55)!, cs.surface],
              stops: const [0.0, 0.5, 1.0],
            ),
          ),
        );
      },
    );
  }
}

class XpPlayerScreen extends StatelessWidget {
  const XpPlayerScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return XpThemed(
      child: ListenableBuilder(
        listenable: Listenable.merge([appState, xpNowPlaying]),
        builder: (context, _) {
          final t = audioHandler.currentTrack;
          final cs = context.cs;
          if (t == null) {
            return Scaffold(
              backgroundColor: cs.surface,
              body: Center(child: Text('Nothing playing', style: xpT(18, c: cs.onSurfaceVariant))),
            );
          }
          final look = _xpPlayerLook;
          final body = look == 'studio' || look == 'nothing'
              ? _RevivedDeck(track: t, nothing: look == 'nothing')
              : _SpPlayer(track: t);
          return Scaffold(
            backgroundColor: cs.surface,
            body: _XpSwipeDown(
              child: Stack(children: [
                if (_xpPlayerLook == 'afterglow')
                  Positioned.fill(
                    child: IgnorePointer(child: _XpPlayerBackdrop(track: t)),
                  ),
                Positioned.fill(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 420),
                    switchInCurve: Curves.easeOutBack,
                    transitionBuilder: (c, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: c),
                    ),
                    child: SafeArea(child: body),
                  ),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }
}

/// Drag the whole player down to close it (with a squish as you pull).
class _XpSwipeDown extends StatefulWidget {
  final Widget child;
  const _XpSwipeDown({required this.child});
  @override
  State<_XpSwipeDown> createState() => _XpSwipeDownState();
}

class _XpSwipeDownState extends State<_XpSwipeDown> with SingleTickerProviderStateMixin {
  late final AnimationController _dy = AnimationController.unbounded(vsync: this, value: 0);
  @override
  void dispose() {
    _dy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.of(context).size.height;
    return GestureDetector(
      onVerticalDragUpdate: (d) => _dy.value = max(0.0, _dy.value + d.delta.dy),
      onVerticalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (_dy.value > h * 0.22 || v > 900) {
          Navigator.of(context).maybePop();
        } else {
          _dy.animateWith(SpringSimulation(
              const SpringDescription(mass: 1, stiffness: 400, damping: 22), _dy.value, 0, v / 500));
        }
      },
      child: AnimatedBuilder(
        animation: _dy,
        builder: (context, child) {
          final k = (_dy.value / h).clamp(0.0, 1.0);
          return Transform.translate(
            offset: Offset(0, _dy.value),
            child: Transform.scale(
              scale: 1 - k * 0.12,
              child: ClipRRect(borderRadius: BorderRadius.circular(40 * min(1.0, k * 6)), child: child),
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

void _xpMoreSheet(BuildContext context, TrackItem t) {
  showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => XpThemed(
      child: Builder(builder: (ctx) {
        Widget item(IconData i, String l, VoidCallback f) => ListTile(
              leading: Icon(i, color: ctx.cs.onSurface),
              title: Text(l, style: xpT(16, w: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                f();
              },
            );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            item(Icons.equalizer_rounded, 'Sound & tools', () => showXpToolsSheet(context)),
            item(Icons.playlist_add_rounded, 'Add to playlist',
                () => t.isYouTube ? showYtAddToPlaylist(context, t) : showAddToPlaylistSheet(context, t)),
            item(Icons.album_rounded, 'Go to album', () => goToAlbum(context, t)),
            item(Icons.person_rounded, 'Go to artist', () => goToArtist(context, t)),
            item(Icons.bedtime_rounded, 'Sleep timer', () => showXpToolsSheet(context, focusSleep: true)),
            item(Icons.share_rounded, 'Share', () => shareTrack(t)),
            const SizedBox(height: 8),
          ]),
        );
      }),
    ),
  );
}

class XpLyricsPage extends StatelessWidget {
  final TrackItem track;
  const XpLyricsPage({super.key, required this.track});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [cs.primaryContainer, Color.lerp(cs.primaryContainer, cs.surface, 0.6)!, cs.surface],
          ),
        ),
        child: SafeArea(
          child: ListenableBuilder(
            listenable: xpNowPlaying,
            builder: (context, _) {
              final t = audioHandler.currentTrack ?? track;
              return Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 16, 0),
                  child: Row(children: [
                    IconButton(
                      icon: Icon(Icons.keyboard_arrow_down_rounded, size: 32, color: cs.onPrimaryContainer),
                      onPressed: () => Navigator.pop(context),
                    ),
                    XpShaped(shape: XpShape.cookie9, size: 42, child: xpTrackArt(t)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15, c: cs.onPrimaryContainer)),
                        Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: xpT(13, w: FontWeight.w500, c: cs.onPrimaryContainer.withOpacity(0.75))),
                      ]),
                    ),
                  ]),
                ),
                Expanded(child: XpLyricsView(track: t)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 16, 16),
                  child: Row(children: [
                    const Expanded(child: XpWaveSeek(height: 22, stroke: 4)),
                    const SizedBox(width: 14),
                    XpPlayButton(size: 60),
                  ]),
                ),
              ]);
            },
          ),
        ),
      ),
    );
  }
}

/// Synced lyrics that scroll to the live line; the live line grows and glows.
/// Tap any line to jump there.
class XpLyricsView extends StatefulWidget {
  final TrackItem track;
  final bool compact;
  const XpLyricsView({super.key, required this.track, this.compact = false});
  @override
  State<XpLyricsView> createState() => _XpLyricsViewState();
}

class _XpLyricsViewState extends State<XpLyricsView> {
  final ScrollController _sc = ScrollController();
  final Map<int, GlobalKey> _keys = {};
  int _cur = -1;
  bool _userScrolling = false;
  Timer? _resume;

  @override
  void dispose() {
    _sc.dispose();
    _resume?.cancel();
    super.dispose();
  }

  void _scrollTo(int i) {
    if (_userScrolling) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[i]?.currentContext;
      if (ctx == null || !mounted) return;
      Scrollable.ensureVisible(ctx,
          alignment: 0.35, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final big = widget.compact ? 24.0 : 30.0;
    final small = widget.compact ? 20.0 : 25.0;
    return FutureBuilder<LyricsResult?>(
      future: fetchLyrics(widget.track),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: XpLoading());
        final r = snap.data;
        if (r == null || r.isEmpty) {
          return Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              XpShaped(
                shape: XpShape.flower,
                size: 70,
                child: Container(color: cs.secondaryContainer, child: Icon(Icons.lyrics_outlined, color: cs.onSecondaryContainer)),
              ),
              const SizedBox(height: 12),
              Text('No lyrics for this song', style: xpT(16, c: cs.onSurfaceVariant)),
            ]),
          );
        }
        if (r.synced.isEmpty) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
            children: [Text(r.plain!.trim(), style: xpT(small, w: FontWeight.w800, h: 1.35))],
          );
        }
        final lines = r.synced;
        return NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is UserScrollNotification) {
              _userScrolling = true;
              _resume?.cancel();
              _resume = Timer(const Duration(seconds: 3), () => _userScrolling = false);
            }
            return false;
          },
          child: StreamBuilder<Duration>(
            stream: audioHandler.player.positionStream,
            builder: (context, s) {
              final pos = (s.data ?? audioHandler.player.position) + const Duration(milliseconds: 250);
              var cur = -1;
              for (var i = 0; i < lines.length; i++) {
                if (lines[i].$1 <= pos) {
                  cur = i;
                } else {
                  break;
                }
              }
              if (cur != _cur) {
                _cur = cur;
                if (cur >= 0) _scrollTo(cur);
              }
              return ListView.builder(
                controller: _sc,
                padding: EdgeInsets.fromLTRB(24, widget.compact ? 20 : 80, 24, 240),
                itemCount: lines.length,
                itemBuilder: (context, i) {
                  final on = i == cur;
                  final past = i < cur;
                  final key = _keys.putIfAbsent(i, () => GlobalKey());
                  final txt = lines[i].$2.trim().isEmpty ? '♪' : lines[i].$2;
                  return GestureDetector(
                    key: key,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _userScrolling = false;
                      audioHandler.seek(lines[i].$1);
                    },
                    child: AnimatedScale(
                      scale: on ? 1.0 : 0.96,
                      alignment: Alignment.centerLeft,
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 380),
                        curve: Curves.easeOutCubic,
                        style: xpT(on ? big : small, w: FontWeight.w900, h: 1.2).copyWith(
                          color: on
                              ? cs.onSurface
                              : cs.onSurface.withOpacity(past ? 0.35 : 0.5),
                          shadows: on ? [Shadow(color: cs.primary.withOpacity(0.6), blurRadius: 22)] : const [],
                        ),
                        child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Text(txt)),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════ Sound & tools ═══════════════════════════════

/// Equalizer on the main player (created in main.dart).
Future<void> xpEqRestore() async {
  try {
    final on = appState.b('xp_eq_on');
    await xpEqualizer.setEnabled(on);
    if (!on) return;
    final p = await xpEqualizer.parameters.timeout(const Duration(seconds: 6));
    for (var i = 0; i < p.bands.length; i++) {
      await p.bands[i].setGain(appState.d('xp_eq_$i', 0));
    }
  } catch (_) {}
}

const Map<String, List<double>> kXpEqPresets = {
  'Flat': [0, 0, 0, 0, 0],
  'Bass boost': [0.75, 0.45, 0, 0, 0.1],
  'Vocal': [-0.2, 0, 0.45, 0.35, 0],
  'Treble': [0, 0, 0.1, 0.45, 0.75],
  'Loud': [0.5, 0.25, 0, 0.25, 0.5],
};

void showXpToolsSheet(BuildContext context, {bool focusSleep = false}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => XpThemed(child: _XpToolsSheet(focusSleep: focusSleep)),
  );
}

class _XpToolsSheet extends StatefulWidget {
  final bool focusSleep;
  const _XpToolsSheet({required this.focusSleep});
  @override
  State<_XpToolsSheet> createState() => _XpToolsSheetState();
}

class _XpToolsSheetState extends State<_XpToolsSheet> {
  AndroidEqualizerParameters? _eq;
  List<double> _gains = [];
  String _preset = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await xpEqualizer.parameters.timeout(const Duration(seconds: 4));
      if (!mounted) return;
      setState(() {
        _eq = p;
        _gains = [for (var i = 0; i < p.bands.length; i++) appState.d('xp_eq_$i', 0)];
        _preset = appState.str('xp_eq_preset', 'Flat');
      });
    } catch (_) {}
  }

  Future<void> _setGain(int i, double g) async {
    final p = _eq;
    if (p == null) return;
    final clamped = g.clamp(p.minDecibels, p.maxDecibels);
    setState(() {
      _gains[i] = clamped;
      _preset = 'Custom';
    });
    appState.setD('xp_eq_$i', clamped);
    appState.setStr('xp_eq_preset', 'Custom');
    if (!appState.b('xp_eq_on')) {
      appState.setB('xp_eq_on', true);
      await xpEqualizer.setEnabled(true);
    }
    try {
      await p.bands[i].setGain(clamped);
    } catch (_) {}
  }

  Future<void> _applyPreset(String name) async {
    final p = _eq;
    if (p == null) return;
    final shape = kXpEqPresets[name]!;
    final n = p.bands.length;
    for (var i = 0; i < n; i++) {
      final f = n == 1 ? 0.0 : i / (n - 1) * (shape.length - 1);
      final lo = f.floor(), hi = min(shape.length - 1, lo + 1);
      final v = shape[lo] + (shape[hi] - shape[lo]) * (f - lo);
      final g = v * p.maxDecibels;
      _gains[i] = g;
      appState.setD('xp_eq_$i', g);
      try {
        await p.bands[i].setGain(g);
      } catch (_) {}
    }
    appState.setStr('xp_eq_preset', name);
    final on = name != 'Flat';
    appState.setB('xp_eq_on', on);
    await xpEqualizer.setEnabled(on);
    if (mounted) setState(() => _preset = name);
  }

  String _hz(double f) => f >= 1000 ? '${(f / 1000).toStringAsFixed(f >= 10000 ? 0 : 1)}k' : f.round().toString();

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListenableBuilder(
      listenable: Listenable.merge([appState, audioHandler.sleepLabel]),
      builder: (context, _) {
        final crossOn = appState.b('crossfade_on');
        final cross = appState.d('crossfade_secs', 6.0);
        final speed = appState.speed;
        final sleep = audioHandler.sleepLabel.value;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: widget.focusSleep ? 0.6 : 0.85,
          maxChildSize: 0.95,
          minChildSize: 0.4,
          builder: (context, sc) => ListView(
            controller: sc,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 30),
            children: [
              Text('Sound & tools', style: xpT(26, w: FontWeight.w800)),
              const SizedBox(height: 14),
              // Sleep timer
              _card(context, 'SLEEP TIMER', sleep ?? 'Off', Icons.bedtime_rounded, child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final m in [15, 30, 45, 60, 90])
                  XpChip(
                    label: '$m min',
                    selected: false,
                    onTap: () {
                      audioHandler.setSleepTimer(Duration(minutes: m));
                      xpSnack(context, 'Stopping in $m minutes');
                    },
                  ),
                XpChip(label: 'End of song', selected: false, onTap: () => audioHandler.setSleepTimer(null, endOfSong: true)),
                if (sleep != null) XpChip(label: 'Turn off', selected: false, onTap: () => audioHandler.setSleepTimer(null)),
              ])),
              const SizedBox(height: 10),
              const SizedBox(height: 10),
              _card(context, 'CROSSFADE', crossOn ? '${cross.round()} s' : 'Off', Icons.compare_arrows_rounded,
                  child: Row(children: [
                    Switch(value: crossOn, onChanged: (v) => appState.setB('crossfade_on', v)),
                    Expanded(
                      child: Slider(
                        value: cross.clamp(1, 12),
                        min: 1,
                        max: 12,
                        divisions: 11,
                        onChanged: crossOn ? (v) => appState.setD('crossfade_secs', v) : null,
                      ),
                    ),
                  ])),
              const SizedBox(height: 10),
              _card(
                context,
                'SPEED & PITCH',
                currentSoundPreset()?.name ?? '${speed.toStringAsFixed(2)}× · pitch ${appState.pitch.toStringAsFixed(2)}',
                Icons.speed_rounded,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  XpPress(
                    onTap: () => applySoundPreset(kSoundPresets.first),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutBack,
                      height: 52,
                      decoration: BoxDecoration(
                        color: currentSoundPreset()?.name == 'Normal' ? cs.secondaryContainer : cs.primary,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.restart_alt_rounded,
                            color: currentSoundPreset()?.name == 'Normal' ? cs.onSecondaryContainer : cs.onPrimary),
                        const SizedBox(width: 8),
                        Text(currentSoundPreset()?.name == 'Normal' ? 'Normal speed & pitch' : 'Back to normal',
                            style: xpT(15.5,
                                w: FontWeight.w800,
                                c: currentSoundPreset()?.name == 'Normal' ? cs.onSecondaryContainer : cs.onPrimary)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final p in kSoundPresets.skip(1))
                      XpChip(
                        label: p.name,
                        icon: p.icon,
                        selected: currentSoundPreset()?.name == p.name,
                        onTap: () => applySoundPreset(p),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  XpPress(
                    onTap: () => appState.setLinkSpeedAndPitch(!appState.linkSpeedAndPitch),
                    child: Row(children: [
                      Icon(appState.linkSpeedAndPitch ? Icons.link_rounded : Icons.link_off_rounded, color: cs.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text('Sync speed and pitch',
                            style: xpT(15, w: FontWeight.w700)),
                      ),
                      Switch(
                        value: appState.linkSpeedAndPitch,
                        onChanged: (v) => appState.setLinkSpeedAndPitch(v),
                      ),
                    ]),
                  ),
                  _slider(context, 'Speed', speed, 0.5, 2.0, (v) {
                    appState.setSpeed(v);
                    audioHandler.setSpeed(v);
                    if (appState.linkSpeedAndPitch) {
                      appState.setPitch(v);
                      audioHandler.setPitch(v);
                    }
                  }),
                  _slider(context, 'Pitch', appState.pitch, 0.5, 2.0, (v) {
                    appState.setPitch(v);
                    audioHandler.setPitch(v);
                    if (appState.linkSpeedAndPitch) {
                      appState.setSpeed(v);
                      audioHandler.setSpeed(v);
                    }
                  }),
                  _slider(context, 'Reverb', appState.d('reverb', 0.0), 0, 1, (v) => setReverbLevel(v, quiet: true),
                      label: '${(appState.d('reverb', 0.0) * 100).round()}%'),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => applySoundPreset(kSoundPresets.first),
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Reset'),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: XpPress(
                    onTap: () => appState.setB('skip_silence', !appState.b('skip_silence')),
                    child: _pill(context, Icons.fast_forward_rounded, 'Skip silence', appState.b('skip_silence')),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              // Equalizer
              _card(
                context,
                'EQUALIZER',
                appState.b('xp_eq_on') ? _preset : 'Off',
                Icons.equalizer_rounded,
                child: _eq == null
                    ? Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text('Play a song to use the equalizer.', style: xpT(13.5, c: cs.onSurfaceVariant)),
                      )
                    : Column(children: [
                        SizedBox(
                          height: 38,
                          child: ListView(scrollDirection: Axis.horizontal, children: [
                            for (final name in kXpEqPresets.keys)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: XpChip(label: name, selected: _preset == name, onTap: () => _applyPreset(name)),
                              ),
                          ]),
                        ),
                        const SizedBox(height: 14),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _resetEq,
                            icon: const Icon(Icons.restart_alt_rounded),
                            label: const Text('Reset EQ'),
                          ),
                        ),
                        SizedBox(
                          height: 170,
                          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                            for (var i = 0; i < _eq!.bands.length; i++)
                              _XpEqBand(
                                value: (_gains[i] - _eq!.minDecibels) / (_eq!.maxDecibels - _eq!.minDecibels),
                                label: _hz(_eq!.bands[i].centerFrequency),
                                onChanged: (v) => _setGain(i, _eq!.minDecibels + v * (_eq!.maxDecibels - _eq!.minDecibels)),
                              ),
                          ]),
                        ),
                      ]),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _slider(BuildContext context, String name, double v, double lo, double hi, ValueChanged<double> onChanged,
      {String? label}) {
    final cs = context.cs;
    return Row(children: [
      SizedBox(width: 56, child: Text(name, style: xpT(13.5, c: cs.onSurfaceVariant))),
      Expanded(
        child: Slider(
          value: v.clamp(lo, hi),
          min: lo,
          max: hi,
          divisions: hi > 1.5 ? 30 : 20,
          onChanged: (x) {
            HapticFeedback.selectionClick();
            onChanged(double.parse(x.toStringAsFixed(2)));
          },
        ),
      ),
      SizedBox(
        width: 48,
        child: Text(label ?? '${v.toStringAsFixed(2)}×', textAlign: TextAlign.right, style: xpT(13, w: FontWeight.w700)),
      ),
    ]);
  }

  Future<void> _resetEq() async {
    await _applyPreset('Flat');
    HapticFeedback.mediumImpact();
  }

  Widget _pill(BuildContext context, IconData icon, String label, bool on, {bool tertiary = false}) {
    final cs = context.cs;
    final bg = tertiary ? cs.tertiaryContainer : (on ? cs.primaryContainer : cs.surfaceContainerHigh);
    final fg = tertiary ? cs.onTertiaryContainer : (on ? cs.onPrimaryContainer : cs.onSurface);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      height: 64,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(on ? 32 : 22)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: fg),
        const SizedBox(width: 8),
        Text(label, style: xpT(15, c: fg, w: FontWeight.w700)),
      ]),
    );
  }

  Widget _card(BuildContext context, String label, String value, IconData icon, {required Widget child}) {
    final cs = context.cs;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(28)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(child: Text(label, style: xpT(11.5, c: cs.onSurfaceVariant, ls: 0.8, w: FontWeight.w800))),
        ]),
        const SizedBox(height: 2),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          child: Text(value, key: ValueKey(value), style: xpT(22, w: FontWeight.w800)),
        ),
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}

/// A fat vertical EQ slider (pill track with a fill that squishes while dragged).
class _XpEqBand extends StatefulWidget {
  final double value;
  final String label;
  final ValueChanged<double> onChanged;
  const _XpEqBand({required this.value, required this.label, required this.onChanged});
  @override
  State<_XpEqBand> createState() => _XpEqBandState();
}

class _XpEqBandState extends State<_XpEqBand> {
  bool _drag = false;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Column(children: [
      Expanded(
        child: LayoutBuilder(builder: (context, c) {
          final h = c.maxHeight;
          void set(double y) => widget.onChanged((1 - y / h).clamp(0.0, 1.0));
          return GestureDetector(
            onVerticalDragStart: (d) {
              setState(() => _drag = true);
              HapticFeedback.selectionClick();
              set(d.localPosition.dy);
            },
            onVerticalDragUpdate: (d) => set(d.localPosition.dy),
            onVerticalDragEnd: (_) => setState(() => _drag = false),
            onTapDown: (d) => set(d.localPosition.dy),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutBack,
              width: _drag ? 40 : 32,
              decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.antiAlias,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: max(10.0, h * widget.value.clamp(0.0, 1.0)),
                decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(16)),
              ),
            ),
          );
        }),
      ),
      const SizedBox(height: 6),
      Text(widget.label, style: xpT(11, c: cs.onSurfaceVariant)),
    ]);
  }
}

// ═══════════════════════════════ Queue ═══════════════════════════════

void showXpQueueSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => XpThemed(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (ctx, sc) => ListenableBuilder(
          listenable: Listenable.merge([audioHandler.currentIndex, audioHandler.upNextRevision]),
          builder: (ctx, _) {
            final cs = ctx.cs;
            final queued = audioHandler.upNext;
            final all = audioHandler.tracks;
            final at = audioHandler.index;
            final cur = audioHandler.currentTrack;
            final after = [for (var i = at + 1; i < all.length && i < at + 80; i++) i];
            return ListView(
              controller: sc,
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
                  child: Row(children: [
                    Expanded(child: Text('Queue', style: xpT(26, w: FontWeight.w800))),
                    if (queued.isNotEmpty)
                      TextButton(onPressed: audioHandler.clearQueue, child: Text('Clear', style: xpT(14, c: cs.primary))),
                  ]),
                ),
                if (cur != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
                    child: Text('NOW PLAYING', style: xpT(11.5, c: cs.primary, ls: 0.8, w: FontWeight.w800)),
                  ),
                  XpSongRow(track: cur, shape: XpShape.cookie9, onTap: () {}),
                ],
                if (queued.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    child: Text('UP NEXT', style: xpT(11.5, c: cs.onSurfaceVariant, ls: 0.8, w: FontWeight.w800)),
                  ),
                  for (var q = 0; q < queued.length; q++)
                    Dismissible(
                      key: ValueKey('q${queued[q].id}_$q'),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: cs.errorContainer,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        child: Icon(Icons.delete_rounded, color: cs.onErrorContainer),
                      ),
                      onDismissed: (_) => audioHandler.removeFromQueue(q),
                      child: XpSongRow(track: queued[q], onTap: () {}),
                    ),
                ],
                if (after.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                    child: Text('LATER', style: xpT(11.5, c: cs.onSurfaceVariant, ls: 0.8, w: FontWeight.w800)),
                  ),
                for (final i in after) XpSongRow(track: all[i], onTap: () => audioHandler.playIndex(i)),
              ],
            );
          },
        ),
      ),
    ),
  );
}

// ═══════════════════════════════ Track menu ═══════════════════════════════

void showXpTrackMenu(BuildContext context, TrackItem t, {Playlist? inPlaylist}) {
  HapticFeedback.mediumImpact();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => XpThemed(
      child: Builder(builder: (ctx) {
        final cs = ctx.cs;
        Widget tile(IconData i, String l, VoidCallback f, {bool on = false}) => Expanded(
              child: XpPress(
                onTap: () {
                  Navigator.pop(ctx);
                  f();
                },
                child: Container(
                  height: 78,
                  margin: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: on ? cs.primaryContainer : cs.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(i, color: on ? cs.onPrimaryContainer : cs.onSurface),
                    const SizedBox(height: 6),
                    Text(l, textAlign: TextAlign.center, style: xpT(12.5, c: on ? cs.onPrimaryContainer : cs.onSurface)),
                  ]),
                ),
              ),
            );
        Widget row(IconData i, String l, VoidCallback f) => XpPress(
              amount: 0.4,
              onTap: () {
                Navigator.pop(ctx);
                f();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                child: Row(children: [
                  Icon(i, color: cs.onSurfaceVariant),
                  const SizedBox(width: 16),
                  Text(l, style: xpT(16)),
                ]),
              ),
            );
        final liked = appState.isLiked(t.id);
        final dl = OfflineStore.isDownloaded(t);
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(children: [
                  XpShaped(shape: XpShape.cookie9, size: 60, child: xpTrackArt(t)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: xpT(17, w: FontWeight.w800)),
                      Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: xpT(14, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                    ]),
                  ),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  tile(Icons.playlist_play_rounded, 'Play next', () {
                    audioHandler.addToQueue([t], next: true);
                    appNotice.value = 'Playing next';
                  }),
                  tile(Icons.queue_music_rounded, 'Add to queue', () {
                    audioHandler.addToQueue([t]);
                    appNotice.value = 'Added to queue';
                  }),
                  tile(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded, liked ? 'Liked' : 'Like',
                      () => appState.toggleLike(t.id), on: liked),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  tile(Icons.playlist_add_rounded, 'Add to\nplaylist',
                      () => showXpAddToPlaylist(context, t)),
                  if (t.isYouTube)
                    tile(dl ? Icons.download_done_rounded : Icons.download_rounded, dl ? 'Remove\ndownload' : 'Download',
                        () => dl ? OfflineStore.delete(t) : OfflineStore.downloadAll([t]), on: dl),
                  tile(Icons.share_rounded, 'Share', () => shareTrack(t)),
                ]),
              ),
              const SizedBox(height: 8),
              row(Icons.album_rounded, 'Go to album', () => goToAlbum(context, t)),
              row(Icons.person_rounded, 'Go to artist', () => goToArtist(context, t)),
              row(Icons.info_outline_rounded, 'Song info', () => showTrackInfoDialog(context, t)),
              if (inPlaylist != null)
                row(Icons.remove_circle_outline_rounded, 'Remove from this playlist',
                    () => appState.removeFromPlaylist(inPlaylist.id, t.id)),
              const SizedBox(height: 8),
            ]),
          ),
        );
      }),
    ),
  );
}

// ═══════════════════════════════ Album / playlist / liked page ═══════════════════════════════

enum XpCollKind { album, ytPlaylist, local, custom, liked, downloads, tidal }

class XpCollectionPage extends StatefulWidget {
  final XpCollKind kind;
  final String? id; // album url or playlist id
  final Playlist? playlist;
  final String? title;
  final String? subtitle;
  final String? thumbnail;
  final List<TrackItem>? tracks;

  const XpCollectionPage.album({super.key, required String url, this.title, this.thumbnail})
      : kind = XpCollKind.album, id = url, playlist = null, subtitle = null, tracks = null;
  const XpCollectionPage.youtube({super.key, required String playlistId, this.title, this.thumbnail})
      : kind = XpCollKind.ytPlaylist, id = playlistId, playlist = null, subtitle = null, tracks = null;
  const XpCollectionPage.local({super.key, required Playlist this.playlist})
      : kind = XpCollKind.local, id = null, title = null, subtitle = null, thumbnail = null, tracks = null;
  const XpCollectionPage.custom({super.key, required this.title, this.subtitle, required this.tracks, this.thumbnail})
      : kind = XpCollKind.custom, id = null, playlist = null;
  /// A TIDAL playlist / album / artist / favorites, loaded inside the page.
  /// [id] is "type:id", e.g. "playlist:uuid", "album:123", "artist:9", "favorites:".
  const XpCollectionPage.tidal({super.key, required String ref, this.title, this.subtitle, this.thumbnail})
      : kind = XpCollKind.tidal, id = ref, playlist = null, tracks = null;
  const XpCollectionPage.liked({super.key})
      : kind = XpCollKind.liked, id = 'LM', playlist = null, title = 'Liked songs', subtitle = null, thumbnail = null, tracks = null;
  const XpCollectionPage.downloads({super.key})
      : kind = XpCollKind.downloads, id = null, playlist = null, title = 'Downloads', subtitle = null, thumbnail = null, tracks = null;

  @override
  State<XpCollectionPage> createState() => _XpCollectionPageState();
}

class _XpCollectionPageState extends State<XpCollectionPage> {
  Future<YtAlbumPage>? _future;
  YtAlbumPage? _page;
  String _filter = '';
  int _sort = 0; // 0 default, 1 title, 2 artist
  final ScrollController _sc = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    switch (widget.kind) {
      case XpCollKind.album:
        _future = YouTubeMusic.album(widget.id!);
        break;
      case XpCollKind.ytPlaylist:
        _page = YouTubeMusic.cachedPlaylistPage(widget.id!, title: widget.title, thumbnail: widget.thumbnail);
        _future = YouTubeMusic.playlistPage(widget.id!, title: widget.title, thumbnail: widget.thumbnail);
        break;
      case XpCollKind.tidal:
        final ref = widget.id!;
        final type = ref.substring(0, ref.indexOf(':'));
        final id = ref.substring(ref.indexOf(':') + 1);
        final Future<List<TrackItem>> f = switch (type) {
          'album' => Tidal.albumTracks(id),
          'artist' => Tidal.artistTracks(id),
          'playlist' => Tidal.playlistTracks(id),
          _ => Tidal.favorites(),
        };
        _future = f.then((t) => YtAlbumPage(widget.title ?? 'TIDAL', widget.subtitle ?? 'TIDAL', widget.thumbnail, t));
        break;
      case XpCollKind.liked:
        if (ytAccount.value.signedIn) {
          _page = YouTubeMusic.cachedPlaylistPage('LM', title: 'Liked Music');
          _future = YouTubeMusic.playlistPage('LM', title: 'Liked Music');
        }
        break;
      default:
        break;
    }
    _future?.then((p) {
      if (mounted) setState(() => _page = p);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  List<TrackItem> get _tracks {
    switch (widget.kind) {
      case XpCollKind.local:
        final pl = appState.playlistById(widget.playlist!.id) ?? widget.playlist!;
        return [
          for (final id in pl.trackIds)
            if (audioHandler.trackById(id) case final t?) t
        ];
      case XpCollKind.custom:
        return widget.tracks ?? const [];
      case XpCollKind.downloads:
        return OfflineStore.tracks();
      case XpCollKind.liked:
        final local = audioHandler.tracks.where((t) => appState.isLiked(t.id)).toList();
        final yt = _page?.tracks ?? const <TrackItem>[];
        final seen = <String>{};
        return [
          for (final t in [...yt, ...local])
            if (seen.add(t.id)) t
        ];
      default:
        return _page?.tracks ?? const [];
    }
  }

  String get _title {
    switch (widget.kind) {
      case XpCollKind.local:
        return (appState.playlistById(widget.playlist!.id) ?? widget.playlist!).name;
      case XpCollKind.album:
      case XpCollKind.ytPlaylist:
        return _page?.title ?? widget.title ?? '';
      default:
        return widget.title ?? '';
    }
  }

  String get _tdType => widget.kind == XpCollKind.tidal ? widget.id!.substring(0, widget.id!.indexOf(':')) : '';
  String get _tdId => widget.kind == XpCollKind.tidal ? widget.id!.substring(widget.id!.indexOf(':') + 1) : '';

  /// TIDAL item that can be saved/followed (album, artist, someone else's playlist).
  bool get _tdSavable =>
      widget.kind == XpCollKind.tidal && (_tdType == 'album' || _tdType == 'artist' || (_tdType == 'playlist' && !Tidal.isMine(_tdId)));

  /// Playlists you can rename / reorder / remove songs from on the service itself.
  bool get _remoteEditable =>
      (widget.kind == XpCollKind.ytPlaylist && widget.id != 'LM' && ytAccount.value.signedIn && YouTubeMusic.isOwnPlaylist(widget.id!)) ||
      (widget.kind == XpCollKind.tidal && _tdType == 'playlist' && Tidal.isMine(_tdId));

  void _editRemote() {
    final list = _tracks;
    Navigator.of(context).push(xpRoute(XpPlaylistEditPage(
      title: _title,
      tracks: list,
      onSave: (title, order) async {
        if (widget.kind == XpCollKind.tidal) {
          await Tidal.editPlaylist(_tdId, title: title, order: [for (final t in order) Tidal.idOf(t)]);
        } else {
          await YouTubeMusic.editPlaylist(widget.id!, title: title, order: [for (final t in order) t.ytVideoId!]);
        }
        if (mounted) setState(_load);
      },
    )));
  }

  LibItem? get _libItem {
    if (widget.kind == XpCollKind.album) {
      return LibItem('album', widget.id!, _title, _page?.artist ?? '', _page?.thumbnail ?? widget.thumbnail);
    }
    if (widget.kind == XpCollKind.ytPlaylist && widget.id != 'LM') {
      return LibItem('playlist', widget.id!, _title, _page?.artist ?? '', _page?.thumbnail ?? widget.thumbnail);
    }
    return null;
  }

  Widget _cover(double size) {
    final cs = context.cs;
    switch (widget.kind) {
      case XpCollKind.liked:
        return XpShaped(
          shape: XpShape.burst,
          size: size,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [cs.primary, cs.tertiary],
              ),
            ),
            child: Icon(Icons.favorite_rounded, color: cs.onPrimary, size: size * 0.38),
          ),
        );
      case XpCollKind.downloads:
        return XpShaped(
          shape: XpShape.clover,
          size: size,
          child: Container(
            color: cs.tertiaryContainer,
            child: Icon(Icons.download_done_rounded, color: cs.onTertiaryContainer, size: size * 0.38),
          ),
        );
      default:
        final thumb = _page?.thumbnail ?? widget.thumbnail;
        final t = _tracks;
        final art = thumb != null
            ? xpUrlArt(xpHiRes(thumb))
            : (t.isNotEmpty ? xpTrackArt(t.first, hiRes: true) : xpUrlArt(null, icon: Icons.queue_music_rounded));
        return XpShaped(
          shape: widget.kind == XpCollKind.album ? XpShape.square : XpShape.cookie12,
          size: size,
          child: art,
        );
    }
  }

  void _more() {
    final item = _libItem;
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => XpThemed(
        child: Builder(builder: (ctx) {
          Widget r(IconData i, String l, VoidCallback f) => ListTile(
                leading: Icon(i),
                title: Text(l, style: xpT(16)),
                onTap: () {
                  Navigator.pop(ctx);
                  f();
                },
              );
          final list = _tracks;
          return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              r(Icons.playlist_play_rounded, 'Play next', () => audioHandler.addToQueue(list, next: true)),
              r(Icons.queue_music_rounded, 'Add all to queue', () => audioHandler.addToQueue(list)),
              if (item != null)
                r(LibraryStore.isPinned(item) ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                    LibraryStore.isPinned(item) ? 'Unpin from Library' : 'Pin to Library', () => LibraryStore.togglePin(item)),
              if (_remoteEditable)
                r(Icons.edit_rounded, 'Edit playlist (name, order, songs)', _editRemote),
              if (widget.kind == XpCollKind.local) ...[
                r(Icons.edit_rounded, 'Rename', () => showCreateOrEditPlaylistDialog(context, existing: widget.playlist)),
                r(Icons.delete_outline_rounded, 'Delete playlist', () {
                  appState.deletePlaylist(widget.playlist!.id);
                  Navigator.of(context).maybePop();
                }),
              ],
              if (widget.kind == XpCollKind.album && _page?.artistUrl != null)
                r(Icons.person_rounded, 'Go to artist', () {
                  Navigator.of(context).push(xpRoute(XpArtistPage(url: _page!.artistUrl!, name: _page!.artist)));
                }),
              const SizedBox(height: 8),
            ]),
          );
        }),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final top = MediaQuery.of(context).padding.top;
    return ListenableBuilder(
      listenable: Listenable.merge([appState, LibraryStore.revision, OfflineStore.revision, xpNowPlaying]),
      builder: (context, _) {
        var tracks = _tracks;
        if (_filter.isNotEmpty) {
          final f = _filter.toLowerCase();
          tracks = tracks.where((t) => t.title.toLowerCase().contains(f) || t.artist.toLowerCase().contains(f)).toList();
        }
        if (_sort == 1) tracks = [...tracks]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        if (_sort == 2) tracks = [...tracks]..sort((a, b) => a.artist.toLowerCase().compareTo(b.artist.toLowerCase()));
        final all = _tracks;
        final loading = all.isEmpty && _future != null && _page == null;
        final item = _libItem;
        final saved = item != null && LibraryStore.isSaved(item);
        final isAlbum = widget.kind == XpCollKind.album;
        final mins = all.fold<int>(0, (a, t) => a + t.durationSeconds) ~/ 60;
        final sub = [
          if (isAlbum) ...[
            if ((_page?.kind ?? '').isNotEmpty) _page!.kind!,
            if ((_page?.artist ?? '').isNotEmpty) _page!.artist,
          ] else if ((widget.subtitle ?? '').isNotEmpty)
            widget.subtitle!
          else if (widget.kind == XpCollKind.local)
            'Playlist on this phone'
          else if (widget.kind == XpCollKind.ytPlaylist && (_page?.artist ?? '').isNotEmpty)
            _page!.artist,
        ].join(' · ');
        final info = [
          '${all.length} ${all.length == 1 ? 'song' : 'songs'}',
          if (mins > 0) mins >= 60 ? '${mins ~/ 60} hr ${mins % 60} min' : '$mins min',
        ].join(' · ');

        return Scaffold(
          backgroundColor: cs.surface,
          body: Stack(children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 460,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [cs.surfaceContainerHigh, cs.surface],
                    ),
                  ),
                ),
              ),
            ),
            ListView.builder(
              controller: _sc,
              padding: EdgeInsets.only(top: top + 56, bottom: 120 + MediaQuery.of(context).padding.bottom),
              itemCount: tracks.length + 1 + (isAlbum && (_page?.shelves.isNotEmpty ?? false) ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(children: [
                    XpPopIn(child: _cover(min(260.0, MediaQuery.of(context).size.width - 120))),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(_title.isEmpty ? ' ' : _title,
                          textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis,
                          style: xpT(26, w: FontWeight.w700, h: 1.15)),
                    ),
                    if (sub.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                        child: GestureDetector(
                          onTap: isAlbum && _page?.artistUrl != null
                              ? () => Navigator.of(context)
                                  .push(xpRoute(XpArtistPage(url: _page!.artistUrl!, name: _page!.artist)))
                              : null,
                          child: Text(sub, textAlign: TextAlign.center,
                              style: xpT(15, w: FontWeight.w600, c: cs.onSurface)),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                      child: isAlbum && _page != null
                          ? ReleaseDateText(
                              title: _title,
                              artist: _page!.artist,
                              year: _page!.year,
                              style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant),
                            )
                          : Text(loading ? 'Loading…' : info,
                              style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                    ),
                    if (isAlbum && _page != null)
                      Text(info, style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                    const SizedBox(height: 18),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(children: [
                        Expanded(
                          child: XpPress(
                            onTap: () {
                              xpPlay(all, 0);
                              openPlayer(context);
                            },
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(color: cs.onSurface, borderRadius: BorderRadius.circular(24)),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.play_arrow_rounded, color: cs.surface),
                                const SizedBox(width: 6),
                                Text('Play', style: xpT(15, w: FontWeight.w700, c: cs.surface)),
                              ]),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: XpPress(
                            onTap: () {
                              xpPlay(all, 0, shuffle: true);
                              openPlayer(context);
                            },
                            child: Container(
                              height: 48,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                border: Border.all(color: cs.outline.withOpacity(0.6)),
                              ),
                              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                Icon(Icons.shuffle_rounded, color: cs.onSurface, size: 20),
                                const SizedBox(width: 8),
                                Text('Shuffle', style: xpT(15, w: FontWeight.w700)),
                              ]),
                            ),
                          ),
                        ),
                      ]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                      child: Row(children: [
                        if (item != null)
                          XpIconBtn(saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              size: 46, bg: Colors.transparent, fg: saved ? cs.primary : cs.onSurface,
                              tip: saved ? 'Remove from collection' : 'Add to collection', onTap: () {
                            if (saved) {
                              LibraryStore.unsave(item);
                              xpSnack(context, 'Removed from My Collection');
                            } else {
                              LibraryStore.save(item);
                              xpSnack(context, 'Added to My Collection');
                            }
                            // Same change on YouTube Music itself.
                            final pid = isAlbum ? RegExp(r'list=([A-Za-z0-9_-]+)').firstMatch(widget.id!)?.group(1) : widget.id;
                            if (pid != null && ytAccount.value.signedIn) YouTubeMusic.savePlaylist(pid, !saved);
                          }),
                        if (_tdSavable)
                          ValueListenableBuilder<int>(
                            valueListenable: Tidal.favRevision,
                            builder: (context, _, __) {
                              final on = Tidal.isFavorite(_tdType, _tdId);
                              return XpIconBtn(
                                  _tdType == 'artist'
                                      ? (on ? Icons.person_remove_rounded : Icons.person_add_alt_1_rounded)
                                      : (on ? Icons.favorite_rounded : Icons.favorite_border_rounded),
                                  size: 46,
                                  bg: Colors.transparent,
                                  fg: on ? cs.primary : cs.onSurface,
                                  tip: _tdType == 'artist' ? (on ? 'Unfollow on TIDAL' : 'Follow on TIDAL') : (on ? 'Remove from TIDAL' : 'Save to TIDAL'),
                                  onTap: () async {
                                try {
                                  await Tidal.setFavorite(_tdType, _tdId, !on);
                                  if (context.mounted) {
                                    xpSnack(context, _tdType == 'artist' ? (on ? 'Unfollowed' : 'Following on TIDAL') : (on ? 'Removed from TIDAL' : 'Saved to TIDAL'));
                                  }
                                } catch (e) {
                                  if (context.mounted) xpSnack(context, xpErrorText(e));
                                }
                              });
                            },
                          ),
                        if (_remoteEditable)
                          XpIconBtn(Icons.edit_outlined, size: 46, bg: Colors.transparent, fg: cs.onSurface, tip: 'Edit playlist', onTap: _editRemote),
                        if (widget.kind != XpCollKind.downloads)
                          XpIconBtn(Icons.download_outlined, size: 46, bg: Colors.transparent, fg: cs.onSurface, tip: 'Download',
                              onTap: () => OfflineStore.downloadAll(all)),
                        const Spacer(),
                        XpIconBtn(Icons.more_horiz_rounded, size: 46, bg: Colors.transparent, fg: cs.onSurface, onTap: _more),
                      ]),
                    ),
                    if (!isAlbum && all.length > 8)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                        child: Row(children: [
                          Expanded(
                            child: Container(
                              height: 46,
                              decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(23)),
                              child: Row(children: [
                                const SizedBox(width: 14),
                                Icon(Icons.search_rounded, color: cs.onSurfaceVariant, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    onChanged: (v) => setState(() => _filter = v),
                                    style: xpT(15, w: FontWeight.w500),
                                    decoration: InputDecoration(
                                      hintText: 'Find in ${widget.kind == XpCollKind.liked ? 'liked songs' : 'playlist'}',
                                      hintStyle: xpT(15, w: FontWeight.w500, c: cs.onSurfaceVariant),
                                      border: InputBorder.none,
                                      isCollapsed: true,
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                          const SizedBox(width: 8),
                          XpIconBtn(const [Icons.sort_rounded, Icons.sort_by_alpha_rounded, Icons.person_rounded][_sort],
                              size: 46, tip: const ['Default order', 'Title', 'Artist'][_sort],
                              onTap: () => setState(() => _sort = (_sort + 1) % 3)),
                        ]),
                      ),
                    const SizedBox(height: 10),
                    if (loading) const Padding(padding: EdgeInsets.all(30), child: XpLoading()),
                    if (!loading && all.isEmpty)
                      _XpEmpty(
                        icon: widget.kind == XpCollKind.downloads ? Icons.download_rounded : Icons.music_off_rounded,
                        title: widget.kind == XpCollKind.liked
                            ? 'No liked songs yet'
                            : (widget.kind == XpCollKind.downloads ? 'No downloads yet' : 'No songs here'),
                        sub: widget.kind == XpCollKind.liked ? 'Tap the heart on any song.' : 'Add some music to see it here.',
                      ),
                  ]);
                }
                final k = i - 1;
                if (k >= tracks.length) {
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final sh in _page!.shelves)
                      if (sh.items.isNotEmpty) ...[
                        xpSection(context, sh.title),
                        _cardRow([
                          for (final a in sh.items)
                            XpCard(
                              art: xpUrlArt(a.thumbnail),
                              title: a.title,
                              sub: a.artist,
                              shape: XpShape.square,
                              onTap: () => Navigator.of(context)
                                  .push(xpRoute(XpCollectionPage.album(url: a.url, title: a.title, thumbnail: a.thumbnail))),
                            ),
                        ]),
                      ],
                  ]);
                }
                final t = tracks[k];
                final playing = audioHandler.currentTrack?.id == t.id;
                if (isAlbum) {
                  return XpPopIn(
                    index: k,
                    child: XpPress(
                      amount: 0.4,
                      onTap: () => xpPlay(tracks, k),
                      onLongPress: () => showXpTrackMenu(context, t),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        child: Row(children: [
                          SizedBox(
                            width: 30,
                            child: playing
                                ? XpEqBars(color: cs.primary)
                                : Text('${k + 1}', style: xpT(15, c: cs.onSurfaceVariant, w: FontWeight.w700)),
                          ),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: xpT(16, c: playing ? cs.primary : cs.onSurface)),
                              Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                            ]),
                          ),
                          if (t.durationSeconds > 0)
                            Text(formatDuration(Duration(seconds: t.durationSeconds)),
                                style: xpT(13, c: cs.onSurfaceVariant, w: FontWeight.w500)),
                          IconButton(
                            icon: Icon(Icons.more_vert_rounded, color: cs.onSurfaceVariant),
                            onPressed: () => showXpTrackMenu(context, t),
                          ),
                        ]),
                      ),
                    ),
                  );
                }
                final row = XpPopIn(
                  index: k,
                  child: XpSongRow(
                    track: t,
                    onTap: () => xpPlay(tracks, k),
                    inPlaylist: widget.kind == XpCollKind.local ? widget.playlist : null,
                  ),
                );
                if (widget.kind == XpCollKind.downloads) {
                  return Dismissible(
                    key: ValueKey('dl${t.id}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: cs.errorContainer,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      child: Icon(Icons.delete_rounded, color: cs.onErrorContainer),
                    ),
                    onDismissed: (_) => OfflineStore.delete(t),
                    child: row,
                  );
                }
                return row;
              },
            ),
            // Floating top bar
            Positioned(
              left: 8,
              top: top + 4,
              child: XpIconBtn(Icons.arrow_back_rounded, size: 46, bg: cs.surfaceContainerHigh.withOpacity(0.9),
                  onTap: () => Navigator.of(context).maybePop()),
            ),
            Positioned(
              right: 8,
              top: top + 4,
              child: XpIconBtn(Icons.search_rounded, size: 46, bg: cs.surfaceContainerHigh.withOpacity(0.9),
                  onTap: () => Navigator.of(context).push(xpRoute(const Scaffold(body: XpSearchPage())))),
            ),
            const Positioned(left: 0, right: 0, bottom: 0, child: SafeArea(top: false, child: SpMiniPlayer())),
          ]),
        );
      },
    );
  }
}

// ═══════════════════════════════ Artist ═══════════════════════════════

class XpArtistPage extends StatefulWidget {
  final String url;
  final String name;
  final String? thumbnail;
  const XpArtistPage({super.key, required this.url, required this.name, this.thumbnail});
  @override
  State<XpArtistPage> createState() => _XpArtistPageState();
}

class _XpArtistPageState extends State<XpArtistPage> {
  late final Future<YtArtistPage> _f = YouTubeMusic.artist(widget.url, widget.name);
  late final Future<List<YtAlbum>> _singles =
      YouTubeMusic.artistDiscography(widget.url, singles: true).catchError((_) => <YtAlbum>[]);
  bool _allSongs = false;
  bool _aboutOpen = false;

  void _openAlbum(YtAlbum a) =>
      Navigator.of(context).push(xpRoute(XpCollectionPage.album(url: a.url, title: a.title, thumbnail: a.thumbnail)));

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final top = MediaQuery.of(context).padding.top;
    final w = MediaQuery.of(context).size.width;
    return Scaffold(
      backgroundColor: cs.surface,
      body: Stack(children: [
        FutureBuilder<YtArtistPage>(
          future: _f,
          builder: (context, snap) {
            final p = snap.data;
            final thumb = p?.banner ?? p?.thumbnail ?? widget.thumbnail;
            final songs = p?.songs ?? const <TrackItem>[];
            final shown = _allSongs ? songs : songs.take(5).toList();
            final followers = p?.audience ?? p?.subscribersText;
            return ListenableBuilder(
              listenable: audioHandler.currentIndex,
              builder: (context, _) => ListView(
                padding: EdgeInsets.only(bottom: 140 + MediaQuery.of(context).padding.bottom),
                children: [
                  SizedBox(
                    height: w * 0.95,
                    child: Stack(fit: StackFit.expand, children: [
                      xpUrlArt(xpHiRes(thumb), icon: Icons.person_rounded),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.black.withOpacity(0.3), Colors.transparent, cs.surface],
                            stops: const [0, 0.45, 1],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 10,
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p?.name ?? widget.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: xpT(36, w: FontWeight.w700, h: 1.05, c: Colors.white).copyWith(shadows: const [
                                Shadow(color: Colors.black54, blurRadius: 20),
                              ])),
                          if (followers != null && followers.isNotEmpty)
                            Text(followers, style: xpT(14, c: Colors.white70, w: FontWeight.w700)),
                        ]),
                      ),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Row(children: [
                      Expanded(
                        child: spPill(context, Icons.play_arrow_rounded, 'Play', true, () {
                          if (songs.isEmpty) return;
                          xpPlay(songs, 0);
                          openPlayer(context);
                        }),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: spPill(context, Icons.shuffle_rounded, 'Shuffle', false, () {
                          if (songs.isEmpty) return;
                          xpPlay(songs, 0, shuffle: true);
                          openPlayer(context);
                        }),
                      ),
                      const SizedBox(width: 4),
                      if (ytAccount.value.signedIn && xpChannelId(widget.url) != null)
                        Builder(builder: (context) {
                          final ch = xpChannelId(widget.url)!;
                          final on = xpYtFollowing().contains(ch);
                          return XpIconBtn(on ? Icons.person_remove_rounded : Icons.person_add_alt_1_rounded,
                              size: 48, bg: Colors.transparent, fg: on ? cs.primary : cs.onSurface,
                              tip: on ? 'Unsubscribe on YouTube Music' : 'Subscribe on YouTube Music', onTap: () async {
                            try {
                              await YouTubeMusic.subscribe(ch, !on);
                              final set = xpYtFollowing();
                              on ? set.remove(ch) : set.add(ch);
                              appState.setStr('yt_following', set.join(','));
                              if (context.mounted) xpSnack(context, on ? 'Unsubscribed' : 'Subscribed on YouTube Music');
                            } catch (e) {
                              if (context.mounted) xpSnack(context, xpErrorText(e));
                            }
                          });
                        }),
                      XpIconBtn(Icons.share_outlined, size: 48, bg: Colors.transparent, fg: cs.onSurface, onTap: () {
                        Clipboard.setData(ClipboardData(text: widget.url.startsWith('http')
                            ? widget.url
                            : 'https://music.youtube.com/channel/${widget.url}'));
                        xpSnack(context, 'Artist link copied');
                      }),
                    ]),
                  ),
                  if (p == null && snap.connectionState == ConnectionState.waiting)
                    const Padding(padding: EdgeInsets.all(40), child: Center(child: XpLoading())),
                  if (songs.isNotEmpty) ...[
                    xpSection(context, 'Top songs',
                        action: songs.length > 5 ? (_allSongs ? 'Show less' : 'Show all') : null,
                        onAction: () => setState(() => _allSongs = !_allSongs)),
                    for (var i = 0; i < shown.length; i++)
                      XpPopIn(
                        index: i,
                        child: XpSongRow(
                          track: shown[i],
                          subtitle: p?.plays[shown[i].id] ?? shown[i].album,
                          leading: SizedBox(
                            width: 22,
                            child: Text('${i + 1}', style: xpT(14, c: cs.onSurfaceVariant, w: FontWeight.w600)),
                          ),
                          onTap: () => xpPlay(songs, i),
                        ),
                      ),
                  ],
                  if ((p?.albums ?? const []).isNotEmpty) ...[
                    xpSection(context, 'Albums',
                        action: 'See all',
                        onAction: () => Navigator.of(context)
                            .push(xpRoute(XpDiscographyPage(url: widget.url, name: p!.name, singles: false)))),
                    _cardRow([
                      for (final a in p!.albums)
                        XpCard(art: xpUrlArt(a.thumbnail), title: a.title, sub: a.artist, shape: XpShape.square,
                            onTap: () => _openAlbum(a)),
                    ]),
                  ],
                  FutureBuilder<List<YtAlbum>>(
                    future: _singles,
                    builder: (context, s) {
                      final list = s.data ?? const <YtAlbum>[];
                      if (list.isEmpty) return const SizedBox.shrink();
                      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        xpSection(context, 'Singles & EPs',
                            action: 'See all',
                            onAction: () => Navigator.of(context)
                                .push(xpRoute(XpDiscographyPage(url: widget.url, name: p?.name ?? widget.name, singles: true)))),
                        _cardRow([
                          for (var i = 0; i < list.length; i++)
                            XpCard(
                                art: xpUrlArt(list[i].thumbnail),
                                title: list[i].title,
                                sub: list[i].artist,
                                shape: kXpCardShapes[i % kXpCardShapes.length],
                                onTap: () => _openAlbum(list[i])),
                        ]),
                      ]);
                    },
                  ),
                  for (final sh in p?.shelves ?? const <YtShelf>[])
                    if (sh.items.isNotEmpty) XpShelf(shelf: sh, shapeIndex: sh.title.length),
                  if ((p?.description ?? '').isNotEmpty) ...[
                    xpSection(context, 'About'),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: XpPress(
                        amount: 0.3,
                        onTap: () => setState(() => _aboutOpen = !_aboutOpen),
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 380),
                          curve: Curves.easeOutBack,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(28)),
                            child: Text(p!.description!,
                                maxLines: _aboutOpen ? null : 4,
                                overflow: _aboutOpen ? null : TextOverflow.ellipsis,
                                style: xpT(14.5, w: FontWeight.w500, h: 1.45)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
        Positioned(
          left: 8,
          top: top + 4,
          child: XpIconBtn(Icons.arrow_back_rounded, size: 46, bg: cs.surfaceContainerHigh.withOpacity(0.85),
              onTap: () => Navigator.of(context).maybePop()),
        ),
        const Positioned(left: 0, right: 0, bottom: 0, child: SafeArea(top: false, child: SpMiniPlayer())),
      ]),
    );
  }
}

/// Every album (or single) by an artist, newest first.
class XpDiscographyPage extends StatelessWidget {
  final String url;
  final String name;
  final bool singles;
  const XpDiscographyPage({super.key, required this.url, required this.name, required this.singles});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Scaffold(
      backgroundColor: cs.surface,
      body: FutureBuilder<List<YtAlbum>>(
        future: YouTubeMusic.artistDiscography(url, singles: singles),
        builder: (context, snap) {
          final list = snap.data ?? const <YtAlbum>[];
          return CustomScrollView(slivers: [
            SliverAppBar.large(
              backgroundColor: cs.surface,
              surfaceTintColor: Colors.transparent,
              title: Text(singles ? 'Singles & EPs' : 'Albums', style: xpT(30, w: FontWeight.w800)),
              leading: IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.pop(context)),
            ),
            if (snap.connectionState == ConnectionState.waiting)
              const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: XpLoading())))
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 60),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 14, childAspectRatio: 0.78),
                  itemCount: list.length,
                  itemBuilder: (_, i) => XpPopIn(
                    index: i,
                    child: XpPress(
                      amount: 0.6,
                      onTap: () => Navigator.of(context).push(xpRoute(
                          XpCollectionPage.album(url: list[i].url, title: list[i].title, thumbnail: list[i].thumbnail))),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Expanded(child: XpShaped(shape: XpShape.square, child: SizedBox.expand(child: xpUrlArt(list[i].thumbnail)))),
                        const SizedBox(height: 8),
                        Text(list[i].title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(14.5)),
                        Text(list[i].artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: xpT(12.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

// ═══════════════════════════════ Settings ═══════════════════════════════



void showXpChoiceSheet(BuildContext context, String title, String prefKey, String def,
    List<(String, String, String, IconData)> options) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => XpThemed(
      child: ListenableBuilder(
        listenable: appState,
        builder: (ctx, _) {
          final cs = ctx.cs;
          final cur = appState.str(prefKey, def);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(title, style: xpT(24, w: FontWeight.w800)),
                ),
                for (var i = 0; i < options.length; i++)
                  XpPopIn(
                    index: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: XpPress(
                        onTap: () => appState.setStr(prefKey, options[i].$1),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOutBack,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cur == options[i].$1 ? cs.primaryContainer : cs.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(cur == options[i].$1 ? 30 : 18),
                          ),
                          child: Row(children: [
                            XpMorph(
                              shape: cur == options[i].$1 ? XpShape.cookie9 : XpShape.square,
                              child: Container(
                                width: 44,
                                height: 44,
                                color: cur == options[i].$1 ? cs.primary : cs.secondaryContainer,
                                child: Icon(options[i].$4,
                                    color: cur == options[i].$1 ? cs.onPrimary : cs.onSecondaryContainer),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(options[i].$2,
                                    style: xpT(16.5, w: FontWeight.w800,
                                        c: cur == options[i].$1 ? cs.onPrimaryContainer : cs.onSurface)),
                                Text(options[i].$3,
                                    style: xpT(12.5, w: FontWeight.w500,
                                        c: cur == options[i].$1 ? cs.onPrimaryContainer.withOpacity(0.8) : cs.onSurfaceVariant)),
                              ]),
                            ),
                            AnimatedScale(
                              scale: cur == options[i].$1 ? 1 : 0,
                              duration: const Duration(milliseconds: 300),
                              curve: Curves.easeOutBack,
                              child: Icon(Icons.check_circle_rounded, color: cs.primary),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          );
        },
      ),
    ),
  );
}

class XpSettingsPage extends StatelessWidget {
  const XpSettingsPage({super.key});

  void _open(BuildContext context, String title, List<Widget> Function(BuildContext) rows) =>
      Navigator.of(context).push(xpRoute(_XpSettingsSub(title: title, rows: rows)));

  @override
  Widget build(BuildContext context) {
    return XpThemed(
      child: Builder(builder: (context) {
        final cs = context.cs;
        return Scaffold(
          backgroundColor: cs.surface,
          body: ListenableBuilder(
            listenable: Listenable.merge([appState, ytAccount, audioHandler.sleepLabel]),
            builder: (context, _) {
              final acc = ytAccount.value;
              return ListView(padding: EdgeInsets.only(bottom: 40 + MediaQuery.of(context).padding.bottom), children: [
                spHeader(context, 'Settings', const [], onBack: () => Navigator.maybePop(context)),
                // Account
                XpPress(
                  amount: 0.2,
                  onTap: () => showYtAccountSheet(context),
                  child: Container(
                    color: Colors.transparent,
                    padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
                    child: Row(children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: cs.surfaceContainerHigh,
                        backgroundImage: acc.signedIn && acc.photo != null ? NetworkImage(acc.photo!) : null,
                        child: acc.signedIn && acc.photo != null ? null : Icon(Icons.person_rounded, color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(acc.signedIn ? (acc.name ?? 'YouTube Music') : 'Sign in', style: xpT(17, w: FontWeight.w700)),
                          Text(acc.signedIn ? 'YouTube Music account' : 'Sync your playlists and likes',
                              style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                        ]),
                      ),
                      Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                    ]),
                  ),
                ),
                ValueListenableBuilder<TidalStatus>(
                  valueListenable: Tidal.status,
                  builder: (context, st, _) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: xpSettingsGroup(context, '', [
                      xpSettingsRow(context, Icons.waves_rounded, 'TIDAL',
                          st.signedIn ? 'Connected as ${st.name ?? 'TIDAL'}' : 'Connect your TIDAL account', () => showTidalSheet(context)),
                    ]),
                  ),
                ),
                const SizedBox(height: 8),
                xpSettingsGroup(context, '', [
                  xpSettingsRow(context, Icons.play_circle_outline_rounded, 'Playback', 'Crossfade, autoplay, skip silence',
                      () => _open(context, 'Playback', _playback)),
                  xpSettingsRow(context, Icons.graphic_eq_rounded, 'Sound', 'Equalizer, speed and pitch',
                      () => showXpToolsSheet(context)),
                  xpSettingsRow(context, Icons.bedtime_outlined, 'Sleep timer', audioHandler.sleepLabel.value ?? 'Off',
                      () => showXpToolsSheet(context, focusSleep: true)),
                  xpSettingsRow(context, Icons.contrast_rounded, 'Appearance', xpLightMode ? 'Light' : 'Dark',
                      () => _open(context, 'Appearance', _appearance)),
                  xpSettingsRow(context, Icons.download_outlined, 'Downloads & storage',
                      '${OfflineStore.count} songs · ${OfflineStore.formatBytes(OfflineStore.totalBytes)}',
                      () => _open(context, 'Downloads & storage', _storage)),
                  xpSettingsRow(context, Icons.playlist_add_rounded, 'Import from Spotify', 'Bring your playlists over',
                      () => openSpotifyImport(context)),
                  xpSettingsRow(context, Icons.info_outline_rounded, 'About', 'Version $kAppVersion',
                      () => _open(context, 'About', _about)),
                ]),
              ]);
            },
          ),
        );
      }),
    );
  }

  static List<Widget> _playback(BuildContext context) => [
        xpSettingsGroup(context, 'Playing', [
          xpSettingsToggle(context, Icons.blur_on_rounded, 'Smooth play & pause', 'Fade the volume gently',
              appState.b('smooth_fade'), (v) => appState.setB('smooth_fade', v)),
          xpSettingsToggle(context, Icons.fast_forward_rounded, 'Skip silence', 'Trim quiet gaps',
              appState.b('skip_silence'), (v) => appState.setB('skip_silence', v)),
          xpSettingsToggle(context, Icons.radio_rounded, 'Autoplay', 'Keep playing similar songs at the end',
              appState.b('autoplay_radio'), (v) => appState.setB('autoplay_radio', v)),
          xpSettingsToggle(context, Icons.bolt_rounded, 'Instant skips', 'Load the next song early',
              appState.b('prefetch_next', true), (v) => appState.setB('prefetch_next', v)),
        ]),
        xpSettingsGroup(context, 'Headphones', [
          xpSettingsToggle(context, Icons.headset_off_rounded, 'Pause on disconnect', 'When headphones unplug',
              appState.b('pause_on_unplug', true), (v) => appState.setB('pause_on_unplug', v)),
        ]),
      ];

  static List<Widget> _appearance(BuildContext context) => [
        xpSettingsGroup(context, 'App design', [
          xpSettingsRow(context, Icons.dashboard_outlined, 'App style',
              _revivedAppLooks.firstWhere((x) => x.$1 == _revivedLook).$2,
              () => showXpChoiceSheet(context, 'App style', 'revived_app_look', 'studio', _revivedAppLooks)),
        ]),
        xpSettingsGroup(context, 'Theme', [
          xpSettingsToggle(context, Icons.dark_mode_outlined, 'Dark theme', 'Off for the light theme',
              !xpLightMode, (v) => appState.setStr('xp_theme', v ? 'dark' : 'light')),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Accent color', style: xpT(16, w: FontWeight.w600)),
              const SizedBox(height: 12),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final c in kXpAccents)
                  XpPress(
                    onTap: () {
                      appState.setI('xp_accent', c.value);
                      appState.setB('xp_dynamic', false);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: appState.intOf('xp_accent', 0xFFFF6B3D) == c.value && !appState.b('xp_dynamic', false)
                                ? context.cs.onSurface
                                : Colors.transparent,
                            width: 3),
                      ),
                    ),
                  ),
              ]),
            ]),
          ),
          xpSettingsToggle(context, Icons.palette_outlined, 'Accent from album art', 'Changes with every song',
              appState.b('xp_dynamic', false), (v) => appState.setB('xp_dynamic', v)),
          xpSettingsToggle(context, Icons.speed_rounded, 'High refresh rate', 'Smoother scrolling',
              appState.b('high_refresh', true), (v) {
            appState.setB('high_refresh', v);
            applyNativeSettings();
          }),
        ]),
        xpSettingsGroup(context, 'Player', [
          xpSettingsRow(context, Icons.album_outlined, 'Now playing style',
              _xpPlayerLooks.firstWhere((x) => x.$1 == _xpPlayerPreference).$2,
              () => showXpChoiceSheet(context, 'Now playing style', 'revived_player_look',
                  'follow', _xpPlayerLooks)),
        ]),
        xpSettingsGroup(context, 'Start', [
          xpSettingsRow(context, Icons.start_rounded, 'Open the app on',
              const {'home': 'Home', 'library': 'My Collection', 'search': 'Explore'}[appState.str('xp_start_tab', 'home')] ?? 'Home',
              () => showXpChoiceSheet(context, 'Open the app on', 'xp_start_tab', 'home', const [
                    ('home', 'Home', 'Your feed and mixes', Icons.home_outlined),
                    ('search', 'Explore', 'Search and genres', Icons.search_rounded),
                    ('library', 'My Collection', 'Your saved music', Icons.library_music_outlined),
                  ])),
        ]),
      ];

  static List<Widget> _storage(BuildContext context) => [
        xpSettingsGroup(context, 'Downloads', [
          xpSettingsRow(context, Icons.download_done_rounded, 'Downloaded songs',
              '${OfflineStore.count} songs · ${OfflineStore.formatBytes(OfflineStore.totalBytes)}',
              () => Navigator.of(context).push(xpRoute(const XpCollectionPage.downloads()))),
        ]),
        xpSettingsGroup(context, 'Data', [
          xpSettingsToggle(context, Icons.data_saver_on_rounded, 'Data saver', 'Lower quality on mobile data',
              appState.b('yt_data_saver'), (v) {
            appState.setB('yt_data_saver', v);
            applyNativeSettings();
          }),
          xpSettingsRow(context, Icons.cleaning_services_outlined, 'Clear stream cache', 'Free up space', () async {
            try {
              await const MethodChannel('com.alexlmp.app/ytmusic').invokeMethod('ytClearCache');
            } catch (_) {}
            if (context.mounted) xpSnack(context, 'Cache cleared');
          }),
        ]),
      ];

  static List<Widget> _about(BuildContext context) => [
        xpSettingsGroup(context, 'App', [
          xpSettingsRow(context, Icons.system_update_outlined, 'Check for updates', 'Version $kAppVersion',
              () => checkRevivedUpdate(context, manual: true)),
          xpSettingsRow(context, Icons.restart_alt_rounded, 'Run setup again', 'Permissions and sign-in', () {
            appState.setB('setup_done', false);
            Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const RevivedSetupScreen()), (_) => false);
          }),
        ]),
      ];
}

class _XpSettingsSub extends StatelessWidget {
  final String title;
  final List<Widget> Function(BuildContext) rows;
  const _XpSettingsSub({required this.title, required this.rows});
  @override
  Widget build(BuildContext context) {
    return XpThemed(
      child: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.cs.surface,
          body: ListenableBuilder(
            listenable: Listenable.merge([appState, ytAccount, OfflineStore.revision]),
            builder: (context, _) => ListView(
              padding: EdgeInsets.only(bottom: 40 + MediaQuery.of(context).padding.bottom),
              children: [spHeader(context, title, const [], onBack: () => Navigator.maybePop(context)), ...rows(context)],
            ),
          ),
        ),
      ),
    );
  }
}

Widget xpSettingsGroup(BuildContext context, String title, List<Widget> rows) {
  final cs = context.cs;
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    if (title.isNotEmpty)
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 6),
        child: Text(title.toUpperCase(), style: xpT(12, ls: 1.1, w: FontWeight.w700, c: cs.onSurfaceVariant)),
      ),
    for (var i = 0; i < rows.length; i++)
      Container(
        margin: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          border: i == rows.length - 1 ? null : Border(bottom: BorderSide(color: cs.outlineVariant, width: 0.6)),
        ),
        child: rows[i],
      ),
  ]);
}

Widget xpSettingsRow(BuildContext context, IconData icon, String t, String s, VoidCallback onTap) {
  final cs = context.cs;
  return XpPress(
    amount: 0.2,
    onTap: onTap,
    child: Container(
      color: Colors.transparent,
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(children: [
        Icon(icon, size: 22, color: cs.onSurface),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: xpT(16, w: FontWeight.w600)),
            if (s.isNotEmpty)
              Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
          ]),
        ),
        Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant, size: 20),
      ]),
    ),
  );
}

Widget xpSettingsToggle(BuildContext context, IconData icon, String t, String s, bool v, ValueChanged<bool> onChanged) {
  final cs = context.cs;
  return XpPress(
    amount: 0.2,
    onTap: () => onChanged(!v),
    child: Container(
      color: Colors.transparent,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Icon(icon, size: 22, color: cs.onSurface),
        const SizedBox(width: 18),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: xpT(16, w: FontWeight.w600)),
            if (s.isNotEmpty) Text(s, style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
          ]),
        ),
        Switch(
          value: v,
          onChanged: onChanged,
          activeColor: cs.surface,
          activeTrackColor: cs.primary,
          inactiveThumbColor: cs.onSurfaceVariant,
          inactiveTrackColor: cs.surfaceContainerHigh,
          trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        ),
      ]),
    ),
  );
}

// ═══════════════════════════════ Other home styles ═══════════════════════════════

/// 2×2 artwork collage.
Widget pmCollage(List<Widget> arts) {
  if (arts.isEmpty) return Builder(builder: (c) => Container(color: c.cs.surfaceContainerHighest, child: Icon(Icons.queue_music_rounded, color: c.cs.onSurfaceVariant, size: 40)));
  if (arts.length < 4) return arts.first;
  return Column(children: [
    Expanded(child: Row(children: [Expanded(child: arts[0]), Expanded(child: arts[1])])),
    Expanded(child: Row(children: [Expanded(child: arts[2]), Expanded(child: arts[3])])),
  ]);
}

Widget pmLocalPlaylistArt(Playlist pl) {
  final arts = <Widget>[];
  for (final id in pl.trackIds) {
    final t = audioHandler.trackById(id);
    if (t != null) arts.add(SizedBox.expand(child: xpTrackArt(t)));
    if (arts.length == 4) break;
  }
  return pmCollage(arts);
}

final Map<String, Color> _spColors = {};

/// Cover colour for a track, cached; null until it has been worked out.
Color? spArtColorNow(TrackItem? t) => t == null ? null : (_spColors[t.id] ?? artSeedNow(t));

Future<Color?> spArtColor(TrackItem? t) async {
  if (t == null) return null;
  final now = spArtColorNow(t);
  if (now != null) return now;
  try {
    final c = await artSeedFor(t);
    _spColors[t.id] = c;
    return c;
  } catch (_) {
    return null;
  }
}

/// Darkens a cover colour so white text always reads on it.
Color spWash(Color c, [double amount = 0.45]) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness * (1 - amount)).clamp(0.12, 0.34)).withSaturation((h.saturation * 0.85).clamp(0.0, 1.0)).toColor();
}

String spGreeting() {
  final h = DateTime.now().hour;
  if (h < 5) return 'Good night';
  if (h < 12) return 'Good morning';
  if (h < 18) return 'Good afternoon';
  return 'Good evening';
}

class SpShell extends StatefulWidget {
  final Widget Function(AppPalette pal)? aiChatBuilder;
  const SpShell({super.key, this.aiChatBuilder});
  @override
  State<SpShell> createState() => _SpShellState();
}

class _SpShellState extends State<SpShell> {
  late int _tab = const {'search': 1, 'library': 2}[appState.str('xp_start_tab', 'home')] ?? 0;
  int _dir = 1;
  late final Set<int> _visited = {_tab};

  @override
  void initState() {
    super.initState();
    xpInit();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkRevivedUpdate(context);
    });
  }

  void _go(int i) {
    if (i == _tab) {
      if (i == 1) spOpenSearch(context);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() {
      _dir = i > _tab ? 1 : -1;
      _tab = i;
      _visited.add(i);
    });
  }

  Widget _page(int i) => switch (i) {
        1 => const SpSearchPage(),
        2 => const SpLibraryPage(),
        _ => SpHomePage(aiChatBuilder: widget.aiChatBuilder),
      };

  @override
  Widget build(BuildContext context) => XpThemed(child: Builder(builder: _build));

  Widget _build(BuildContext context) {
    final cs = context.cs;
    final light = cs.brightness == Brightness.light;
    SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: light ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: cs.surface,
      systemNavigationBarIconBrightness: light ? Brightness.dark : Brightness.light,
    ));
    return PopScope(
      canPop: _tab == 0,
      onPopInvoked: (did) {
        if (!did) _go(0);
      },
      child: Scaffold(
        backgroundColor: cs.surface,
        resizeToAvoidBottomInset: false,
        body: Stack(children: [
          for (final i in (_visited.toList()..sort()))
            Positioned.fill(
              key: ValueKey('sp$i'),
              child: Offstage(
                offstage: i != _tab,
                child: TickerMode(
                  enabled: i == _tab,
                  child: _XpTabIn(active: i == _tab, dir: _dir.toDouble(), child: _page(i)),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [cs.surface.withOpacity(0), cs.surface.withOpacity(0.85), cs.surface],
                  stops: const [0, 0.35, 1],
                ),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 18),
                const SpMiniPlayer(),
                if (_newLook) _RevivedNav(current: _tab, onSelect: _go)
                else _SpNav(current: _tab, onSelect: _go),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Floating rounded tab bar with a grey pill that slides to the active tab.
/// Drag along it and the pill follows your finger, then snaps to a tab.
class _RevivedNav extends StatelessWidget {
  final int current;
  final ValueChanged<int> onSelect;
  const _RevivedNav({required this.current, required this.onSelect});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    const icons = [Icons.home_rounded, Icons.search_rounded, Icons.library_music_rounded];
    const labels = ['Home', 'Discover', 'Library'];
    return Container(
      decoration: BoxDecoration(color: cs.surface, border: Border(top: BorderSide(color: cs.outlineVariant))),
      padding: EdgeInsets.fromLTRB(12, 6, 12, 8 + MediaQuery.of(context).padding.bottom),
      child: Row(children: [
        for (var i = 0; i < 3; i++)
          Expanded(child: Semantics(selected: i == current, button: true, label: labels[i],
            child: InkWell(borderRadius: BorderRadius.circular(18), onTap: () => onSelect(i),
              child: SizedBox(height: 64, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                AnimatedContainer(duration: const Duration(milliseconds: 220),
                  width: _nothingLook ? 44 : 58, height: 34,
                  decoration: BoxDecoration(
                    color: i == current ? (_nothingLook ? cs.onSurface : cs.primaryContainer) : Colors.transparent,
                    borderRadius: BorderRadius.circular(_nothingLook ? 17 : 12)),
                  child: Icon(icons[i], size: 23, color: i == current
                      ? (_nothingLook ? cs.surface : cs.onPrimaryContainer) : cs.onSurfaceVariant)),
                const SizedBox(height: 4),
                Text(_nothingLook ? labels[i].toUpperCase() : labels[i], style: TextStyle(
                  fontSize: 11, fontFamily: _nothingLook ? 'monospace' : null,
                  fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
                  color: i == current ? cs.onSurface : cs.onSurfaceVariant)),
              ])),
            ),
          )),
      ]),
    );
  }
}

class _SpNav extends StatefulWidget {
  final int current;
  final ValueChanged<int> onSelect;
  const _SpNav({required this.current, required this.onSelect});
  @override
  State<_SpNav> createState() => _SpNavState();
}

class _SpNavState extends State<_SpNav> {
  double? _drag; // pill position in tabs (0..n-1) while dragging
  int _hover = -1;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.search_rounded, Icons.manage_search_rounded, 'Explore'),
    (Icons.library_music_outlined, Icons.library_music_rounded, 'My Collection'),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final light = cs.brightness == Brightness.light;
    final n = _items.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 6, 14, 10 + MediaQuery.of(context).padding.bottom),
      child: Container(
        height: 64,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: light ? const Color(0xFFF1F1F1) : const Color(0xFF161616),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: cs.outlineVariant),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(light ? 0.08 : 0.5), blurRadius: 20, offset: const Offset(0, 8))],
        ),
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth / n;
          double pos(Offset p) => ((p.dx - w / 2) / w).clamp(0.0, n - 1.0);
          void move(Offset p) {
            final v = pos(p);
            final near = v.round();
            if (near != _hover) {
              _hover = near;
              HapticFeedback.selectionClick();
            }
            setState(() => _drag = v);
          }

          void end() {
            final v = _drag;
            if (v == null) return;
            final i = v.round();
            setState(() {
              _drag = null;
              _hover = -1;
            });
            widget.onSelect(i);
          }

          final dragging = _drag != null;
          final at = _drag ?? widget.current.toDouble();
          final lit = dragging ? at.round() : widget.current;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (d) => move(d.localPosition),
            onHorizontalDragUpdate: (d) => move(d.localPosition),
            onHorizontalDragEnd: (_) => end(),
            onHorizontalDragCancel: end,
            child: Stack(clipBehavior: Clip.none, children: [
              // The pill: follows the finger while dragging, springs to a tab after.
              AnimatedPositioned(
                duration: dragging ? Duration.zero : const Duration(milliseconds: 420),
                curve: Curves.easeOutBack,
                left: w * at - (dragging ? 4 : 0),
                top: dragging ? -4 : 0,
                bottom: dragging ? -4 : 0,
                width: w + (dragging ? 8 : 0),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: light
                        ? (dragging ? const Color(0xFFCFCFCF) : const Color(0xFFDADADA))
                        : (dragging ? const Color(0xFF3A3A3A) : const Color(0xFF2E2E2E)),
                    borderRadius: BorderRadius.circular(dragging ? 30 : 26),
                    border: Border.all(color: Colors.white.withOpacity(light ? 0.6 : 0.08)),
                    boxShadow: dragging
                        ? [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 14, offset: const Offset(0, 4))]
                        : const [],
                  ),
                ),
              ),
              Row(children: [
                for (var i = 0; i < n; i++)
                  Expanded(
                    child: XpPress(
                      amount: 0.8,
                      onTap: () => widget.onSelect(i),
                      child: Container(
                        color: Colors.transparent,
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          AnimatedScale(
                            scale: i == lit ? (dragging ? 1.18 : 1.08) : 1,
                            duration: const Duration(milliseconds: 260),
                            curve: Curves.easeOutBack,
                            child: Icon(i == lit ? _items[i].$2 : _items[i].$1,
                                size: 23, color: i == lit ? cs.onSurface : cs.onSurfaceVariant),
                          ),
                          const SizedBox(height: 2),
                          Text(_items[i].$3,
                              style: xpT(10.5,
                                  w: i == lit ? FontWeight.w700 : FontWeight.w500,
                                  c: i == lit ? cs.onSurface : cs.onSurfaceVariant)),
                        ]),
                      ),
                    ),
                  ),
              ]),
            ]),
          );
        }),
      ),
    );
  }
}

/// Flat mini player with a thin progress line along the top.
class SpMiniPlayer extends StatefulWidget {
  const SpMiniPlayer({super.key});
  @override
  State<SpMiniPlayer> createState() => _SpMiniPlayerState();
}

class _SpMiniPlayerState extends State<SpMiniPlayer> with SingleTickerProviderStateMixin {
  late final AnimationController _dx = AnimationController.unbounded(vsync: this, value: 0);

  @override
  void dispose() {
    _dx.dispose();
    super.dispose();
  }

  void _end(double v) {
    final x = _dx.value;
    if (x < -70 || v < -600) {
      HapticFeedback.lightImpact();
      audioHandler.skipToNext();
    } else if (x > 70 || v > 600) {
      HapticFeedback.lightImpact();
      audioHandler.skipToPrevious();
    }
    _dx.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 380, damping: 20), x, 0, v / 400));
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListenableBuilder(
      listenable: Listenable.merge([xpNowPlaying, appState]),
      builder: (context, _) {
        final t = audioHandler.currentTrack;
        if (t == null) return const SizedBox(width: double.infinity);
        final liked = appState.isLiked(t.id);
        return GestureDetector(
          onHorizontalDragUpdate: (d) => _dx.value += d.delta.dx,
          onHorizontalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) < -300) openPlayer(context);
          },
          onTap: () => openPlayer(context),
          child: Container(
            height: 62,
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: _newLook ? cs.surfaceContainer : cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(_newLook ? _revivedRadius : 18),
              border: Border.all(color: cs.outlineVariant),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Stack(children: [
              AnimatedBuilder(
                animation: _dx,
                builder: (context, child) => Transform.translate(offset: Offset(_dx.value * 0.6, 0), child: child),
                child: Row(children: [
                  const SizedBox(width: 14),
                  ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(width: 44, height: 44, child: xpTrackArt(t))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(14, w: FontWeight.w600)),
                      Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: xpT(12.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                    ]),
                  ),
                  XpIconBtn(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      size: 44, bg: Colors.transparent, fg: liked ? cs.primary : cs.onSurface,
                      tip: liked ? 'Remove from Liked songs' : 'Add to Liked songs', onTap: () => appState.toggleLike(t.id)),
                  StreamBuilder<bool>(
                    stream: audioHandler.player.playingStream,
                    initialData: audioHandler.player.playing,
                    builder: (context, p) => XpIconBtn(
                      p.data == true ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 46,
                      bg: _newLook ? cs.primary : Colors.transparent,
                      fg: _newLook ? cs.onPrimary : cs.onSurface,
                      onTap: () => p.data == true ? audioHandler.pause() : audioHandler.play(),
                    ),
                  ),
                  const SizedBox(width: 6),
                ]),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: StreamBuilder<Duration>(
                  stream: audioHandler.player.positionStream,
                  builder: (context, s) {
                    final pos = s.data ?? Duration.zero;
                    final dur = audioHandler.player.duration ?? Duration(seconds: max(1, t.durationSeconds));
                    final v = (pos.inMilliseconds / max(1, dur.inMilliseconds)).clamp(0.0, 1.0);
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: v,
                        child: Container(height: 3, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(2))),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      },
    );
  }
}

/// Flat square cover with title and subtitle under it.
class SpCard extends StatelessWidget {
  final Widget art;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool round;
  final double size;
  final String? overlay;
  const SpCard({
    super.key,
    required this.art,
    required this.title,
    required this.sub,
    required this.onTap,
    this.onLongPress,
    this.round = false,
    this.size = 140,
    this.overlay,
  });
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return SizedBox(
      width: size,
      child: XpPress(
        amount: 0.4,
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(crossAxisAlignment: round ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: round ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: round ? null : BorderRadius.circular(_newLook ? _revivedRadius : 12),
              color: cs.surfaceContainerHigh,
            ),
            clipBehavior: Clip.antiAlias,
            child: overlay == null
                ? art
                : Stack(fit: StackFit.expand, children: [
                    art,
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black54],
                        ),
                      ),
                    ),
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: Text(overlay!, maxLines: 2, style: xpT(16, w: FontWeight.w800, c: Colors.white)),
                    ),
                  ]),
          ),
          const SizedBox(height: 8),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: round ? TextAlign.center : TextAlign.start,
              style: xpT(13.5, w: FontWeight.w600)),
          if (sub.isNotEmpty)
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: round ? TextAlign.center : TextAlign.start,
                style: xpT(12.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }
}

/// Section title (with optional "View all") over a sideways row.
Widget spShelf(BuildContext context, String title, List<Widget> cards,
    {double height = 190, VoidCallback? onViewAll}) {
  final cs = context.cs;
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Padding(
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(19, w: FontWeight.w700))),
        if (onViewAll != null)
          GestureDetector(
            onTap: onViewAll,
            child: Text('View all', style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
          ),
      ]),
    ),
    SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: cards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) => XpPopIn(index: i, child: cards[i]),
      ),
    ),
  ]);
}

/// Page header: big title on the left, actions on the right.
Widget spHeader(BuildContext context, String title, List<Widget> actions, {VoidCallback? onBack}) {
  final top = MediaQuery.of(context).padding.top;
  if (_newLook) {
    final cs = context.cs;
    return Padding(
      padding: EdgeInsets.fromLTRB(onBack == null ? 20 : 6, top + 14, 12, 12),
      child: Row(children: [
        if (onBack != null) IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: onBack),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_nothingLook ? 'ALEXLMP / 03' : 'ALEXLMP  REVIVED', style: TextStyle(
            fontFamily: _nothingLook ? 'monospace' : null, fontSize: 10, fontWeight: FontWeight.w700,
            letterSpacing: 1.8, color: cs.primary)),
          const SizedBox(height: 4),
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: _nothingLook ? 28 : 34, fontWeight: FontWeight.w800,
                  letterSpacing: -1.2, fontFamily: _nothingLook ? 'monospace' : null)),
        ])),
        ...actions,
      ]),
    );
  }
  return Padding(
    padding: EdgeInsets.fromLTRB(onBack == null ? 18 : 4, top + 10, 6, 6),
    child: Row(children: [
      if (onBack != null) IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: onBack),
      Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(30, w: FontWeight.w700, ls: -0.6))),
      ...actions,
    ]),
  );
}

Widget spAction(BuildContext context, IconData icon, String tip, VoidCallback onTap) =>
    XpIconBtn(icon, size: 44, bg: Colors.transparent, fg: context.cs.onSurface, tip: tip, onTap: onTap);

/// Outlined pill (white when selected).
Widget spChip(BuildContext context, String label, bool on, VoidCallback onTap, {IconData? icon}) {
  final cs = context.cs;
  return Padding(
    padding: const EdgeInsets.only(right: 8),
    child: XpPress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 15),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? cs.primary : cs.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: on ? cs.onPrimary : cs.onSurface), const SizedBox(width: 6)],
          Text(label, style: xpT(13, w: FontWeight.w700, c: on ? cs.onPrimary : cs.onSurface)),
        ]),
      ),
    ),
  );
}

class _RevivedHomeFeature extends StatelessWidget {
  const _RevivedHomeFeature();
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListenableBuilder(
      listenable: Listenable.merge([xpNowPlaying, audioHandler.libraryRevision]),
      builder: (context, _) {
        final t = audioHandler.currentTrack;
        return Padding(padding: const EdgeInsets.fromLTRB(18, 18, 18, 4), child: Column(children: [
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(_nothingLook ? 32 : 24),
              border: Border.all(color: cs.outlineVariant),
              gradient: _nothingLook ? null : LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [cs.primaryContainer, cs.surfaceContainerHigh])),
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_nothingLook ? '01 / LISTEN' : (t == null ? 'MAKE IT YOURS' : 'CONTINUE LISTENING'),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.1,
                        fontFamily: _nothingLook ? 'monospace' : null, color: cs.onSurfaceVariant)),
                const SizedBox(height: 9),
                Text(t?.title ?? 'Find your next favorite', maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: xpT(23, w: FontWeight.w800, c: cs.onSurface)),
                if (t != null) Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: xpT(13, c: cs.onSurfaceVariant)),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => t == null ? spOpenSearch(context) : openPlayer(context),
                    child: Text(t == null ? 'Discover' : 'Open player')),
              ])),
              const SizedBox(width: 12),
              SizedBox(width: 100, height: 100, child: ClipRRect(
                borderRadius: BorderRadius.circular(_nothingLook ? 50 : 16),
                child: t == null ? ColoredBox(color: cs.surface, child: Icon(Icons.graphic_eq_rounded, size: 52, color: cs.primary))
                    : xpTrackArt(t))),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _shortcut(context, Icons.favorite_border_rounded, 'Liked songs',
                () => Navigator.of(context).push(xpRoute(const XpCollectionPage.liked())))),
            const SizedBox(width: 10),
            Expanded(child: _shortcut(context, Icons.download_done_rounded, 'Downloads',
                () => Navigator.of(context).push(xpRoute(const XpCollectionPage.downloads())))),
          ]),
        ]));
      },
    );
  }
  Widget _shortcut(BuildContext context, IconData icon, String title, VoidCallback tap) {
    final cs = context.cs;
    return Material(color: cs.surfaceContainer, borderRadius: BorderRadius.circular(_revivedRadius),
      child: InkWell(borderRadius: BorderRadius.circular(_revivedRadius), onTap: tap,
        child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
          Icon(icon, color: cs.primary, size: 23), const SizedBox(width: 8),
          Expanded(child: Text(title, maxLines: 2, style: xpT(13, w: FontWeight.w700))),
        ]))));
  }
}

// ── Home ──
class SpHomePage extends StatefulWidget {
  final Widget Function(AppPalette pal)? aiChatBuilder;
  const SpHomePage({super.key, this.aiChatBuilder});
  @override
  State<SpHomePage> createState() => _SpHomePageState();
}

class _SpHomePageState extends State<SpHomePage> {
  late Future<List<YtShelf>> _feed = YouTubeMusic.homeFeed();

  @override
  void initState() {
    super.initState();
    YouTubeMusic.playlistPage('LM', title: 'Liked Music').then((_) {
      if (mounted) setState(() {});
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListenableBuilder(
      listenable: Listenable.merge([appState, ytAccount, LibraryStore.revision]),
      builder: (context, _) {
        final yt = appState.homeMode == 'youtube';
        return FutureBuilder<List<YtShelf>>(
          future: yt ? _feed : null,
          initialData: yt ? YouTubeMusic.cachedHomeFeed() : null,
          builder: (context, snap) {
            if (snap.hasError) xpLastFeedError = xpErrorText(snap.error);
            final shelves = snap.data ?? const <YtShelf>[];
            return RefreshIndicator(
              color: cs.primary,
              onRefresh: () async {
                setState(() => _feed = YouTubeMusic.homeFeed(refresh: true));
                try {
                  await _feed;
                } catch (_) {}
              },
              child: ListView(
                padding: EdgeInsets.only(bottom: xpBottomPad(context)),
                children: [
                  spHeader(context, 'Home', [
                    spAction(context, Icons.insights_rounded, 'Your stats',
                        () => Navigator.of(context).push(xpRoute(const XpStatsPage()))),
                    spAction(context, Icons.settings_outlined, 'Settings',
                        () => Navigator.of(context).push(xpRoute(const XpSettingsPage()))),
                  ]),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.fromLTRB(18, 0, 18, 0),
                      children: [
                        spChip(context, 'For you', yt, () => appState.setStr('home_mode', 'youtube')),
                        spChip(context, 'On this phone', !yt, () => appState.setStr('home_mode', 'local')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (_newLook) const _RevivedHomeFeature(),
                   if (yt) Padding(padding: const EdgeInsets.only(top: 14), child: spAccountBanner(context)),
                  ..._recent(context),
                  ValueListenableBuilder<TidalStatus>(
                    valueListenable: Tidal.status,
                    builder: (context, st, _) {
                      final fav = Tidal.cachedFavorites ?? const <TrackItem>[];
                      if (!st.signedIn || fav.isEmpty) return const SizedBox.shrink();
                      final list = fav.take(20).toList();
                      return spShelf(context, 'From your TIDAL', [
                        for (var i = 0; i < list.length; i++)
                          SpCard(art: xpTrackArt(list[i]), title: list[i].title, sub: list[i].artist, onTap: () => xpPlay(list, i),
                              onLongPress: () => showXpTrackMenu(context, list[i])),
                      ], onViewAll: () => tidalOpen(context, 'favorites:', 'TIDAL favorites'));
                    },
                  ),
                  if (yt) ..._yt(context, shelves, snap.connectionState == ConnectionState.waiting) else ..._local(context),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _recent(BuildContext context) {
    final seen = <String>{};
    final list = <TrackItem>[];
    for (final id in appState.recent) {
      final t = audioHandler.trackById(id);
      if (t == null || !seen.add(t.id)) continue;
      list.add(t);
      if (list.length >= 15) break;
    }
    if (list.isEmpty) return const [];
    return [
      spShelf(context, 'Recently played', [
        for (var i = 0; i < list.length; i++)
          SpCard(art: xpTrackArt(list[i]), title: list[i].title, sub: list[i].artist, onTap: () => xpPlay(list, i),
              onLongPress: () => showXpTrackMenu(context, list[i])),
      ]),
    ];
  }

  List<Widget> _yt(BuildContext context, List<YtShelf> shelves, bool waiting) {
    if (shelves.isEmpty) {
      return [
        if (waiting)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: XpLoading()))
        else
          _XpEmpty(
            icon: Icons.cloud_off_rounded,
            title: ytAccount.value.signedIn ? "Couldn't load your feed" : 'Sign in to YouTube Music',
            sub: ytAccount.value.signedIn
                ? 'Pull down to try again.${xpLastFeedError == null ? '' : '\n\n$xpLastFeedError'}'
                : 'Get your mixes, likes and playlists here.',
            action: ytAccount.value.signedIn ? null : ('Sign in', () => showYtAccountSheet(context)),
          ),
      ];
    }
    final out = <Widget>[];
    for (final sh in shelves) {
      if (sh.items.isEmpty) continue;
      final songs = sh.kind == 'song' || sh.items.every((i) => i.kind == 'video');
      final title = sh.title.isEmpty ? 'For you' : sh.title;
      if (songs) {
        final list = [for (final it in sh.items) YouTubeMusic.trackFromShelf(it, it.subtitle)];
        out.add(spShelf(context, title, [
          for (var i = 0; i < list.length; i++)
            SpCard(art: xpTrackArt(list[i]), title: list[i].title, sub: list[i].artist, onTap: () => xpPlay(list, i),
                onLongPress: () => showXpTrackMenu(context, list[i])),
        ]));
      } else {
        final artists = sh.items.every((i) => i.kind == 'artist');
        final mixes = title.toLowerCase().contains('mix');
        out.add(spShelf(context, title, height: mixes ? 206 : 190, [
          for (final it in sh.items)
            SpCard(
              art: xpUrlArt(it.thumbnail, icon: it.kind == 'artist' ? Icons.person_rounded : Icons.album_rounded),
              title: mixes ? it.subtitle : it.title,
              sub: it.kind == 'artist' ? 'Artist' : (mixes ? '' : it.subtitle),
              round: it.kind == 'artist',
              size: mixes ? 156 : 140,
              overlay: mixes ? it.title : null,
              onTap: () => xpOpenShelf(context, it),
            ),
        ]));
        if (artists) continue;
      }
    }
    return out;
  }

  List<Widget> _local(BuildContext context) {
    final local = audioHandler.tracks.where((t) => t.isLocal).toList();
    if (local.isEmpty) {
      return [
        _XpEmpty(icon: Icons.folder_open_rounded, title: 'No music on this phone yet', sub: 'Add a folder in Settings, or switch to For you above.'),
      ];
    }
    final byAlbum = <String, List<TrackItem>>{};
    final byArtist = <String, List<TrackItem>>{};
    for (final t in local) {
      byAlbum.putIfAbsent(t.album, () => []).add(t);
      byArtist.putIfAbsent(t.artist, () => []).add(t);
    }
    return [
      spShelf(context, 'Albums', [
        for (final e in byAlbum.entries.take(30))
          SpCard(art: xpTrackArt(e.value.first), title: e.key, sub: e.value.first.artist, onTap: () => openLocalAlbum(context, e.key, e.value)),
      ]),
      spShelf(context, 'Artists', [
        for (final e in byArtist.entries.take(30))
          SpCard(art: xpTrackArt(e.value.first), title: e.key, sub: 'Artist', round: true, onTap: () => openLocalArtist(context, e.key, e.value)),
      ]),
    ];
  }
}

// ── Explore ──
class SpSearchPage extends StatelessWidget {
  const SpSearchPage({super.key});

  static const _cats = [
    ('Top charts', Icons.trending_up_rounded, 'Top 100 songs global', 4),
    ('New releases', Icons.new_releases_outlined, 'New releases', 3),
    ('Hip-Hop', Icons.mic_none_rounded, 'Hip-Hop playlists', 4),
    ('Pop', Icons.star_outline_rounded, 'Pop playlists', 4),
    ('Rock', Icons.bolt_rounded, 'Rock playlists', 4),
    ('R&B', Icons.favorite_border_rounded, 'R&B playlists', 4),
    ('Chill', Icons.spa_outlined, 'Chill playlists', 4),
    ('Workout', Icons.fitness_center_rounded, 'Workout playlists', 4),
    ('Electronic', Icons.graphic_eq_rounded, 'Electronic playlists', 4),
    ('Indie', Icons.album_outlined, 'Indie playlists', 4),
    ('Metal', Icons.local_fire_department_outlined, 'Metal playlists', 4),
    ('Latin', Icons.celebration_outlined, 'Latin playlists', 4),
    ('Focus', Icons.center_focus_weak_rounded, 'Focus playlists', 4),
    ('Sleep', Icons.bedtime_outlined, 'Sleep playlists', 4),
    ('Party', Icons.nightlife_rounded, 'Party playlists', 4),
    ('Throwback', Icons.history_rounded, 'Throwback hits playlists', 4),
  ];

  void _open(BuildContext context, String q, int f) =>
      Navigator.of(context).push(xpRoute(Scaffold(body: XpSearchPage(back: true, initialQuery: q, initialFilter: f))));

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: spHeader(context, 'Explore', const [])),
      SliverPersistentHeader(
        pinned: true,
        delegate: _SpPinned(
          height: 72,
          child: Container(
            color: cs.surface,
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
            alignment: Alignment.center,
            child: XpPress(
              amount: 0.3,
              onTap: () => spOpenSearch(context),
              child: Container(
                height: 54,
                decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(27)),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(children: [
                  Icon(Icons.search_rounded, color: cs.onSurfaceVariant, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Artists, songs, albums', style: xpT(15, w: FontWeight.w500, c: cs.onSurfaceVariant))),
                ]),
              ),
            ),
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: ValueListenableBuilder<TidalStatus>(
          valueListenable: Tidal.status,
          builder: (context, st, _) => !st.signedIn
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 0),
                  child: spTidalFirst()
                      ? spPill(context, Icons.play_circle_outline_rounded, 'Search YouTube Music', false,
                          () => Navigator.of(context).push(xpRoute(const Scaffold(body: XpSearchPage(back: true)))))
                      : spPill(context, Icons.waves_rounded, 'Search TIDAL', false,
                          () => Navigator.of(context).push(xpRoute(const TidalSearchPage()))),
                ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
          child: Text('Genres & moods', style: xpT(19, w: FontWeight.w700)),
        ),
      ),
      SliverPadding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, xpBottomPad(context)),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2.4),
          itemCount: _cats.length,
          itemBuilder: (context, i) {
            final c = _cats[i];
            return XpPopIn(
              index: i,
              child: XpPress(
                amount: 0.4,
                onTap: () => _open(context, c.$3, c.$4),
                child: Builder(builder: (context) {
                  const hues = [
                    Color(0xFFFF5C8A), Color(0xFF8C7CFF), Color(0xFFFFB547), Color(0xFF4FC3F7),
                    Color(0xFF7CD992), Color(0xFFFF7A59), Color(0xFF33D1D9), Color(0xFFE57CFF),
                  ];
                  final h = hues[i % hues.length];
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_newLook ? _revivedRadius : 16),
                      color: _nothingLook ? cs.surfaceContainerHigh : null,
                      gradient: _nothingLook ? null : LinearGradient(colors: [h.withOpacity(0.32), h.withOpacity(0.12)]),
                      border: Border.all(color: _nothingLook ? cs.outlineVariant : h.withOpacity(0.25)),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(children: [
                      Expanded(child: Text(c.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15, w: FontWeight.w700))),
                      Icon(c.$2, size: _nothingLook ? 30 : 24, color: _nothingLook ? cs.primary : h),
                    ]),
                  );
                }),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

class _SpPinned extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;
  _SpPinned({required this.height, required this.child});
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;
  @override
  bool shouldRebuild(covariant _SpPinned old) => true;
}

// ── My Collection ──
class _SpLibRow {
  final Widget art;
  final String title;
  final String sub;
  final VoidCallback onTap;
  final bool round;
  final String kind;
  _SpLibRow(this.art, this.title, this.sub, this.onTap, {this.round = false, required this.kind});
}

class SpLibraryPage extends StatefulWidget {
  /// null = the main My Collection page; 'playlist' / 'album' / 'artist' = one kind.
  final String? kind;
  const SpLibraryPage({super.key, this.kind});
  @override
  State<SpLibraryPage> createState() => _SpLibraryPageState();
}

class _SpLibraryPageState extends State<SpLibraryPage> {
  bool _grid = false;
  bool _az = false;
  late final Future<List<YtPlaylistRef>> _pl = YouTubeMusic.libraryPlaylists().catchError((_) => <YtPlaylistRef>[]);
  late final Future<List<YtArtist>> _ar = YouTubeMusic.libraryArtists().catchError((_) => <YtArtist>[]);
  late final Future<List<YtAlbum>> _al = YouTubeMusic.libraryAlbums().catchError((_) => <YtAlbum>[]);
  List<YtPlaylistRef> _pls = const [];
  List<YtArtist> _ars = const [];
  List<YtAlbum> _als = const [];

  @override
  void initState() {
    super.initState();
    _grid = appState.b('sp_lib_grid');
    _pls = YouTubeMusic.cachedLibrary() ?? const [];
    _pl.then((v) {
      if (mounted) setState(() => _pls = v);
    });
    _ar.then((v) {
      if (mounted) setState(() => _ars = v);
    });
    _al.then((v) {
      if (mounted) setState(() => _als = v);
    });
  }

  List<_SpLibRow> _rows(BuildContext context) {
    final out = <_SpLibRow>[];
    for (final pl in appState.playlists) {
      out.add(_SpLibRow(pmLocalPlaylistArt(pl), pl.name, 'Playlist • ${pl.trackIds.length} tracks',
          () => Navigator.of(context).push(xpRoute(XpCollectionPage.local(playlist: pl))), kind: 'playlist'));
    }
    for (final i in LibraryStore.saved.reversed) {
      out.add(_SpLibRow(xpUrlArt(i.thumbnail), i.title, '${i.kind == 'album' ? 'Album' : 'Playlist'} • ${i.subtitle}',
          () => LibraryStore.open(context, i), kind: i.kind == 'album' ? 'album' : 'playlist'));
    }
    for (final p in _pls) {
      if (p.playlistId == 'LM') continue;
      out.add(_SpLibRow(xpUrlArt(p.thumbnail), p.title, 'Playlist • ${p.subtitle}',
          () => Navigator.of(context).push(xpRoute(XpCollectionPage.youtube(playlistId: p.playlistId, title: p.title, thumbnail: p.thumbnail))),
          kind: 'playlist'));
    }
    for (final a in _als) {
      out.add(_SpLibRow(xpUrlArt(a.thumbnail), a.title, 'Album • ${a.artist}',
          () => Navigator.of(context).push(xpRoute(XpCollectionPage.album(url: a.url, title: a.title, thumbnail: a.thumbnail))),
          kind: 'album'));
    }
    for (final a in _ars) {
      out.add(_SpLibRow(xpUrlArt(a.thumbnail, icon: Icons.person_rounded), a.name, 'Artist',
          () => Navigator.of(context).push(xpRoute(XpArtistPage(url: a.url, name: a.name, thumbnail: a.thumbnail))),
          round: true, kind: 'artist'));
    }
    final local = audioHandler.tracks.where((t) => t.isLocal).toList();
    final byAlbum = <String, List<TrackItem>>{};
    final byArtist = <String, List<TrackItem>>{};
    for (final t in local) {
      byAlbum.putIfAbsent(t.album, () => []).add(t);
      byArtist.putIfAbsent(t.artist, () => []).add(t);
    }
    for (final e in byAlbum.entries) {
      out.add(_SpLibRow(xpTrackArt(e.value.first), e.key, 'Album • ${e.value.first.artist}',
          () => openLocalAlbum(context, e.key, e.value), kind: 'album'));
    }
    for (final e in byArtist.entries) {
      out.add(_SpLibRow(xpTrackArt(e.value.first), e.key, 'Artist', () => openLocalArtist(context, e.key, e.value),
          round: true, kind: 'artist'));
    }
    var list = widget.kind == null ? out : out.where((r) => r.kind == widget.kind).toList();
    if (_az) list = [...list]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    return list;
  }

  Widget _category(BuildContext context, IconData icon, String label, String count, VoidCallback onTap, [Color? tint]) {
    final cs = context.cs;
    final c = _nothingLook ? cs.primary : (tint ?? cs.primary);
    return XpPress(
      amount: 0.25,
      onTap: onTap,
      child: Container(
        height: _newLook ? 70 : 62,
        decoration: BoxDecoration(color: _newLook ? cs.surfaceContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(_newLook ? _revivedRadius : 0)),
        padding: EdgeInsets.symmetric(horizontal: _newLook ? 12 : 0),
        margin: EdgeInsets.fromLTRB(18, _newLook ? 4 : 0, 18, _newLook ? 4 : 0),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: c.withOpacity(0.18), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 22, color: c),
          ),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: xpT(16, w: FontWeight.w600))),
          Text(count, style: xpT(14, w: FontWeight.w500, c: cs.onSurfaceVariant)),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant, size: 20),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final kindTitle = const {'playlist': 'Playlists', 'album': 'Albums', 'artist': 'Artists'}[widget.kind];
    final body = ListenableBuilder(
      listenable: Listenable.merge([appState, ytAccount, LibraryStore.revision, OfflineStore.revision, audioHandler.libraryRevision]),
      builder: (context, _) {
        final rows = _rows(context);
        final count = <String, int>{};
        if (widget.kind == null) {
          for (final r in rows) {
            count[r.kind] = (count[r.kind] ?? 0) + 1;
          }
        }
        return CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: spHeader(
              context,
              kindTitle ?? 'My Collection',
              [
                if (widget.kind == null)
                  spAction(context, Icons.search_rounded, 'Search',
                      () => Navigator.of(context).push(xpRoute(const Scaffold(body: XpSearchPage(back: true))))),
                if (widget.kind == null || widget.kind == 'playlist')
                  spAction(context, Icons.add_rounded, 'New playlist', () => showCreateOrEditPlaylistDialog(context)),
              ],
              onBack: widget.kind == null ? null : () => Navigator.maybePop(context),
            ),
          ),
          if (widget.kind == null)
            SliverToBoxAdapter(
              child: ValueListenableBuilder<TidalStatus>(
                valueListenable: Tidal.status,
                builder: (context, td, _) {
                  final yt = ytAccount.value.signedIn;
                  final tidal = td.signedIn;
                  Widget head(String t, Color c) => Padding(
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
                        child: Row(children: [
                          Container(width: 4, height: 18, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
                          const SizedBox(width: 10),
                          Text(t, style: xpT(18, w: FontWeight.w700)),
                        ]),
                      );
                  List<Widget> ytRows() => [
                        _category(context, Icons.favorite_rounded, 'Liked songs', '${xpLikedTracks().where((t) => !t.isTidal).length}',
                            () => Navigator.of(context).push(xpRoute(const XpCollectionPage.liked())), const Color(0xFFFF5C8A)),
                        _category(context, Icons.queue_music_rounded, 'Playlists', '${count['playlist'] ?? 0}',
                            () => Navigator.of(context).push(xpRoute(const SpLibraryPage(kind: 'playlist'))), const Color(0xFF8C7CFF)),
                        _category(context, Icons.album_rounded, 'Albums', '${count['album'] ?? 0}',
                            () => Navigator.of(context).push(xpRoute(const SpLibraryPage(kind: 'album'))), const Color(0xFFFFB547)),
                        _category(context, Icons.person_rounded, 'Artists', '${count['artist'] ?? 0}',
                            () => Navigator.of(context).push(xpRoute(const SpLibraryPage(kind: 'artist'))), const Color(0xFF4FC3F7)),
                      ];
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (yt) ...[head('YouTube Music', const Color(0xFFFF4E45)), ...ytRows()],
                    if (tidal) ...[
                      head('TIDAL', const Color(0xFF33D1D9)),
                      _category(context, Icons.favorite_rounded, 'Favorite tracks', '${Tidal.cachedFavorites?.length ?? ''}',
                          () => tidalOpen(context, 'favorites:', 'TIDAL favorites'), const Color(0xFFFF5C8A)),
                      _category(context, Icons.queue_music_rounded, 'Playlists', '${Tidal.cachedPlaylists?.length ?? ''}',
                          () => Navigator.of(context).push(xpRoute(const TidalGridPage(kind: 'playlists'))), const Color(0xFF8C7CFF)),
                      _category(context, Icons.album_rounded, 'Albums', '',
                          () => Navigator.of(context).push(xpRoute(const TidalGridPage(kind: 'albums'))), const Color(0xFFFFB547)),
                      _category(context, Icons.person_rounded, 'Artists', '',
                          () => Navigator.of(context).push(xpRoute(const TidalGridPage(kind: 'artists'))), const Color(0xFF4FC3F7)),
                    ],
                    if (!yt && !tidal) ...[head('Your library', cs.primary), ...ytRows()],
                    if (OfflineStore.count > 0) ...[
                      head('On this phone', const Color(0xFF7CD992)),
                      _category(context, Icons.download_done_rounded, 'Downloaded', '${OfflineStore.count}',
                          () => Navigator.of(context).push(xpRoute(const XpCollectionPage.downloads())), const Color(0xFF7CD992)),
                    ],
                  ]);
                },
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, widget.kind == null ? 24 : 4, 8, 4),
              child: Row(children: [
                Expanded(
                    child: Text(widget.kind == null ? 'Recent' : (_az ? 'A to Z' : 'Recently added'),
                        style: xpT(widget.kind == null ? 19 : 14, w: FontWeight.w700,
                            c: widget.kind == null ? cs.onSurface : cs.onSurfaceVariant))),
                XpIconBtn(Icons.swap_vert_rounded, size: 40, bg: Colors.transparent, fg: _az ? cs.primary : cs.onSurfaceVariant,
                    tip: _az ? 'Recent first' : 'A to Z', onTap: () => setState(() => _az = !_az)),
                XpIconBtn(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded, size: 40, bg: Colors.transparent,
                    fg: cs.onSurfaceVariant, tip: _grid ? 'List' : 'Grid', onTap: () {
                  setState(() => _grid = !_grid);
                  appState.setB('sp_lib_grid', _grid);
                }),
              ]),
            ),
          ),
          if (rows.isEmpty)
            SliverToBoxAdapter(
              child: _XpEmpty(icon: Icons.library_music_outlined, title: 'Nothing here yet', sub: 'Save albums, playlists and artists and they show up here.'),
            )
          else if (_grid)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(18, 6, 18, xpBottomPad(context)),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3, mainAxisSpacing: 14, crossAxisSpacing: 12, childAspectRatio: 0.7),
                itemCount: rows.length,
                itemBuilder: (context, i) => LayoutBuilder(
                  builder: (context, c) => SpCard(
                      art: rows[i].art, title: rows[i].title, sub: rows[i].sub, round: rows[i].round, onTap: rows[i].onTap, size: c.maxWidth),
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.only(bottom: xpBottomPad(context)),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  return XpPress(
                    amount: 0.25,
                    onTap: r.onTap,
                    child: Container(
                      color: Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                      child: Row(children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            shape: r.round ? BoxShape.circle : BoxShape.rectangle,
                            borderRadius: r.round ? null : BorderRadius.circular(10),
                            color: cs.surfaceContainerHigh,
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: r.art,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15, w: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(r.sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                          ]),
                        ),
                      ]),
                    ),
                  );
                },
              ),
            ),
        ]);
      },
    );
    if (widget.kind == null) return body;
    return XpThemed(child: Builder(builder: (context) => Scaffold(backgroundColor: context.cs.surface, body: body)));
  }
}

// ── Player (the OG AlexLMP "Modern" player) ──
class _RevivedDeck extends StatelessWidget {
  final TrackItem track;
  final bool nothing;
  const _RevivedDeck({required this.track, required this.nothing});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = track;
    final light = cs.brightness == Brightness.light;
    final base = nothing ? (light ? const Color(0xFFF4F3F0) : Colors.black) : cs.surface;
    final fg = nothing ? (light ? Colors.black : Colors.white) : cs.onSurface;
    final accent = nothing ? (light ? const Color(0xFFC51D2A) : const Color(0xFFFF454E)) : cs.primary;
    final panel = nothing ? (light ? const Color(0xFFE5E4E1) : const Color(0xFF191919)) : cs.surfaceContainerHigh;
    final source = t.isTidal ? 'TIDAL' : t.isLocal ? 'LOCAL' : 'YOUTUBE MUSIC';
    Widget action(IconData icon, String tip, VoidCallback onTap, {Color? color}) =>
        XpIconBtn(icon, size: 44, bg: Colors.transparent, fg: color ?? fg, tip: tip, onTap: onTap);
    return ColoredBox(color: base, child: LayoutBuilder(builder: (context, c) {
      final artSize = max(100.0, min(c.maxWidth - 48, c.maxHeight * 0.38));
      return SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            action(Icons.keyboard_arrow_down_rounded, 'Close', () => Navigator.maybePop(context)),
            Expanded(child: Column(children: [
              Text(nothing ? 'NOW PLAYING / 01' : 'NOW PLAYING', style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2,
                fontFamily: nothing ? 'monospace' : null, color: fg)),
              Text(source, style: TextStyle(fontSize: 10, letterSpacing: 1, color: accent, fontWeight: FontWeight.w600)),
            ])),
            action(Icons.more_horiz_rounded, 'More', () => _xpMoreSheet(context, t)),
          ]),
          const SizedBox(height: 12),
          Center(child: GestureDetector(
            onDoubleTap: () => appState.toggleLike(t.id),
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -300) audioHandler.skipToNext();
              if (v > 300) audioHandler.skipToPrevious();
            },
            child: SizedBox(width: artSize, height: artSize, child: ClipRRect(
              borderRadius: BorderRadius.circular(nothing ? 28 : 10), child: xpTrackArt(t, hiRes: true))),
          )),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(
                fontSize: nothing ? 25 : 30, fontWeight: FontWeight.w800, color: fg,
                letterSpacing: -0.8, fontFamily: nothing ? 'monospace' : null)),
              const SizedBox(height: 4),
              InkWell(onTap: () => goToArtist(context, t), child: Text(t.artist, maxLines: 1,
                overflow: TextOverflow.ellipsis, style: xpT(15, c: fg.withOpacity(0.72)))),
            ])),
            action(appState.isLiked(t.id) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              'Like', () => appState.toggleLike(t.id), color: appState.isLiked(t.id) ? accent : fg),
          ]),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(nothing ? 32 : 22)),
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
            child: Column(children: [
              Theme(data: Theme.of(context).copyWith(colorScheme: cs.copyWith(onSurface: fg, primary: accent)),
                child: _SpSeek(track: t)),
              const SizedBox(height: 12),
              StreamBuilder<PlaybackState>(stream: audioHandler.playbackState, builder: (context, snap) {
                final state = snap.data;
                final playing = state?.playing ?? audioHandler.player.playing;
                final shuffle = state?.shuffleMode == AudioServiceShuffleMode.all;
                final repeat = state?.repeatMode ?? AudioServiceRepeatMode.none;
                return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  action(Icons.shuffle_rounded, 'Shuffle', () => audioHandler.setShuffleMode(
                    shuffle ? AudioServiceShuffleMode.none : AudioServiceShuffleMode.all), color: shuffle ? accent : fg),
                  action(Icons.skip_previous_rounded, 'Previous', audioHandler.skipToPrevious),
                  Semantics(button: true, label: playing ? 'Pause' : 'Play', child: InkWell(
                    borderRadius: BorderRadius.circular(nothing ? 40 : 22),
                    onTap: () => playing ? audioHandler.pause() : audioHandler.play(),
                    child: AnimatedContainer(duration: const Duration(milliseconds: 220),
                      width: 64, height: 64, alignment: Alignment.center,
                      decoration: BoxDecoration(color: nothing ? fg : accent,
                        borderRadius: BorderRadius.circular(nothing ? 40 : (playing ? 18 : 32))),
                      child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        size: 36, color: nothing ? base : cs.onPrimary),
                    ),
                  )),
                  action(Icons.skip_next_rounded, 'Next', audioHandler.skipToNext),
                  action(repeat == AudioServiceRepeatMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                    'Repeat', () => audioHandler.setRepeatMode(switch (repeat) {
                      AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
                      AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
                      _ => AudioServiceRepeatMode.none,
                    }), color: repeat == AudioServiceRepeatMode.none ? fg : accent),
                ]);
              }),
            ]),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _tile(Icons.lyrics_outlined, 'Lyrics',
              () => Navigator.of(context).push(xpRoute(XpLyricsPage(track: t))), panel, fg)),
            const SizedBox(width: 8),
            Expanded(child: _tile(Icons.queue_music_rounded, 'Queue', () => showXpQueueSheet(context), panel, fg)),
            const SizedBox(width: 8),
            Expanded(child: _tile(Icons.graphic_eq_rounded, 'Sound', () => showXpToolsSheet(context), panel, fg)),
          ]),
        ]),
      );
    }));
  }
  Widget _tile(IconData icon, String label, VoidCallback tap, Color panel, Color fg) =>
      Material(color: panel, borderRadius: BorderRadius.circular(nothing ? 26 : 14),
        child: InkWell(onTap: tap, borderRadius: BorderRadius.circular(nothing ? 26 : 14),
          child: Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Column(children: [
            Icon(icon, color: fg, size: 23), const SizedBox(height: 5),
            Text(nothing ? label.toUpperCase() : label, style: TextStyle(color: fg, fontSize: 11,
                fontWeight: FontWeight.w700, fontFamily: nothing ? 'monospace' : null)),
          ]))));
}

class _SpPlayer extends StatelessWidget {
  final TrackItem track;
  const _SpPlayer({required this.track});

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final t = track;
    final fg = cs.onSurface;
    final vinyl = _xpPlayerLook == 'vinyl';
    Widget roundBtn(IconData icon, String tip, VoidCallback onTap) =>
        XpIconBtn(icon, size: 44, bg: Colors.transparent, fg: fg, tip: tip, onTap: onTap);
    Widget circle(IconData icon, VoidCallback onTap) => XpPress(
          amount: 0.8,
          onTap: onTap,
          child: Container(
            width: 66,
            height: 66,
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: fg.withOpacity(0.24), width: 1.5)),
            child: Icon(icon, color: fg, size: 32),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 6),
        Row(children: [
          roundBtn(Icons.keyboard_arrow_down_rounded, 'Close', () => Navigator.maybePop(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Text('now playing', textAlign: TextAlign.center, style: xpT(14, w: FontWeight.w600, ls: 1.2, c: fg.withOpacity(0.7))),
          ),
          roundBtn(Icons.lyrics_outlined, 'Lyrics', () => Navigator.of(context).push(xpRoute(XpLyricsPage(track: t)))),
          roundBtn(Icons.queue_music_rounded, 'Queue', () => showXpQueueSheet(context)),
        ]),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: GestureDetector(
                  onDoubleTap: () {
                    HapticFeedback.mediumImpact();
                    appState.toggleLike(t.id);
                  },
                  onHorizontalDragEnd: (d) {
                    final v = d.primaryVelocity ?? 0;
                    if (v < -300) audioHandler.skipToNext();
                    if (v > 300) audioHandler.skipToPrevious();
                  },
                  child: StreamBuilder<bool>(
                    stream: audioHandler.player.playingStream,
                    initialData: audioHandler.player.playing,
                    builder: (context, p) => AnimatedScale(
                      scale: p.data == true ? 1.0 : 0.94,
                      duration: const Duration(milliseconds: 380),
                      curve: Curves.easeOutBack,
                      child: Container(
                        decoration: BoxDecoration(
                          shape: vinyl ? BoxShape.circle : BoxShape.rectangle,
                          borderRadius: vinyl ? null : BorderRadius.circular(26),
                          color: cs.surfaceContainerHigh,
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 34, offset: const Offset(0, 16))],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 320),
                          child: KeyedSubtree(
                            key: ValueKey(t.id),
                            child: vinyl
                                ? Stack(fit: StackFit.expand, children: [
                                    const DecoratedBox(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: SweepGradient(
                                          colors: [Color(0xFF161616), Color(0xFF393939), Color(0xFF161616),
                                            Color(0xFF303030), Color(0xFF161616)],
                                        ),
                                      ),
                                    ),
                                    for (final fraction in const [0.96, 0.90, 0.84, 0.78])
                                      Center(
                                        child: FractionallySizedBox(
                                          widthFactor: fraction, heightFactor: fraction,
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              border: Border.all(color: Colors.white12),
                                            ),
                                          ),
                                        ),
                                      ),
                                    Center(
                                      child: FractionallySizedBox(
                                        widthFactor: 0.70, heightFactor: 0.70,
                                        child: ClipOval(child: xpTrackArt(t, hiRes: true)),
                                      ),
                                    ),
                                  ])
                                : SizedBox.expand(
                              child: FittedBox(
                                fit: BoxFit.cover,
                                clipBehavior: Clip.hardEdge,
                                child: SizedBox(width: 600, height: 600, child: xpTrackArt(t, hiRes: true)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: appState,
          builder: (context, _) {
            final liked = appState.isLiked(t.id);
            return Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(22, w: FontWeight.w600, ls: -0.3)),
                  const SizedBox(height: 2),
                  GestureDetector(
                    onTap: () => goToArtist(context, t),
                    child: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: xpT(17, w: FontWeight.w500, c: fg.withOpacity(0.6))),
                  ),
                ]),
              ),
              XpPress(
                amount: 0.8,
                onTap: () {
                  HapticFeedback.lightImpact();
                  appState.toggleLike(t.id);
                },
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 420),
                    switchInCurve: Curves.elasticOut,
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: Icon(liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        key: ValueKey(liked), color: liked ? cs.primary : fg.withOpacity(0.7), size: 28),
                  ),
                ),
              ),
            ]);
          },
        ),
        const SizedBox(height: 10),
        _SpSeek(track: t),
        const SizedBox(height: 16),
        Row(children: [
          circle(Icons.skip_previous_rounded, audioHandler.skipToPrevious),
          const SizedBox(width: 14),
          Expanded(
            child: StreamBuilder<PlayerState>(
              stream: audioHandler.player.playerStateStream,
              initialData: audioHandler.player.playerState,
              builder: (context, snap) {
                final st = snap.data;
                final playing = st?.playing == true;
                final loading = st?.processingState == ProcessingState.loading || st?.processingState == ProcessingState.buffering;
                final dark = cs.brightness == Brightness.dark;
                final pillFg = dark ? Colors.black : Colors.white;
                return XpPress(
                  amount: 0.6,
                  onTap: () => playing ? audioHandler.pause() : audioHandler.play(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    height: 66,
                    decoration: BoxDecoration(
                      color: dark ? const Color(0xFFF2F1F3) : const Color(0xFF141215),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.center,
                    child: loading && playing
                        ? SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3, color: pillFg))
                        : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: pillFg, size: 34),
                            const SizedBox(width: 6),
                            Text(playing ? 'Pause' : 'Play', style: xpT(17, w: FontWeight.w700, c: pillFg)),
                          ]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 14),
          circle(Icons.skip_next_rounded, audioHandler.skipToNext),
        ]),
        const SizedBox(height: 14),
        StreamBuilder<PlaybackState>(
          stream: audioHandler.playbackState,
          builder: (context, snap) {
            final shuffle = snap.data?.shuffleMode == AudioServiceShuffleMode.all;
            final repeat = snap.data?.repeatMode ?? AudioServiceRepeatMode.none;
            Widget b(IconData i, bool on, String tip, VoidCallback f) =>
                XpIconBtn(i, size: 48, bg: Colors.transparent, fg: on ? cs.primary : fg.withOpacity(0.85), tip: tip, onTap: f);
            return Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              b(Icons.shuffle_rounded, shuffle, 'Shuffle',
                  () => audioHandler.setShuffleMode(shuffle ? AudioServiceShuffleMode.none : AudioServiceShuffleMode.all)),
              b(repeat == AudioServiceRepeatMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                  repeat != AudioServiceRepeatMode.none, 'Repeat', () {
                audioHandler.setRepeatMode(switch (repeat) {
                  AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
                  AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
                  _ => AudioServiceRepeatMode.none,
                });
              }),
              b(Icons.graphic_eq_rounded, false, 'Sound', () => showXpToolsSheet(context)),
              b(Icons.ios_share_rounded, false, 'Share', () => shareTrack(t)),
              b(Icons.more_horiz_rounded, false, 'More', () => _xpMoreSheet(context, t)),
            ]);
          },
        ),
        const SizedBox(height: 10),
      ]),
    );
  }
}

/// Seek bar from the Modern player: white line, end dot, round thumb.
class _SpSeek extends StatefulWidget {
  final TrackItem track;
  const _SpSeek({required this.track});
  @override
  State<_SpSeek> createState() => _SpSeekState();
}

class _SpSeekState extends State<_SpSeek> {
  double? _drag;
  String _f(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
  @override
  Widget build(BuildContext context) {
    final fg = context.cs.onSurface;
    return StreamBuilder<Duration>(
      stream: audioHandler.player.positionStream,
      builder: (context, snap) {
        final pos = snap.data ?? audioHandler.player.position;
        final dur = audioHandler.player.duration ?? Duration(seconds: max(1, widget.track.durationSeconds));
        final total = max(1, dur.inMilliseconds);
        final v = _drag ?? (pos.inMilliseconds / total).clamp(0.0, 1.0);
        final shown = _drag == null ? pos : Duration(milliseconds: (v * total).round());
        return Column(children: [
          LayoutBuilder(builder: (context, k) {
            final w = k.maxWidth;
            final thumb = _drag != null ? 22.0 : 18.0;
            final x = v * (w - thumb);
            double at(Offset p) => (p.dx / w).clamp(0.0, 1.0);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (d) => setState(() => _drag = at(d.localPosition)),
              onHorizontalDragUpdate: (d) => setState(() => _drag = at(d.localPosition)),
              onHorizontalDragEnd: (_) {
                final to = _drag;
                if (to != null) audioHandler.seek(Duration(milliseconds: (to * total).round()));
                setState(() => _drag = null);
              },
              onTapUp: (d) => audioHandler.seek(Duration(milliseconds: (at(d.localPosition) * total).round())),
              child: SizedBox(
                height: 28,
                child: Stack(alignment: Alignment.centerLeft, children: [
                  Container(height: 4, decoration: BoxDecoration(color: fg.withOpacity(0.2), borderRadius: BorderRadius.circular(2))),
                  Container(width: x + thumb / 2, height: 4, decoration: BoxDecoration(color: fg, borderRadius: BorderRadius.circular(2))),
                  Positioned(right: 2, child: Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle))),
                  Positioned(
                    left: x,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: thumb,
                      height: thumb,
                      decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                    ),
                  ),
                ]),
              ),
            );
          }),
          const SizedBox(height: 4),
          Row(children: [
            Text(_f(shown), style: xpT(13.5, w: FontWeight.w500, c: fg.withOpacity(0.72))),
            const Spacer(),
            Text(_f(dur), style: xpT(13.5, w: FontWeight.w500, c: fg.withOpacity(0.72))),
          ]),
        ]);
      },
    );
  }
}

/// Last home feed error text, shown under "Couldn't load your feed".
String? xpLastFeedError;

String xpErrorText(Object? e) {
  var s = e is PlatformException ? (e.message ?? e.code) : '$e';
  s = s.replaceFirst(RegExp(r'^(java\.io\.)?[A-Za-z]*Exception:\s*'), '');
  return s.length > 220 ? '${s.substring(0, 220)}...' : s;
}

/// Shown on Home when the signed-in feed failed but music still loaded.
Widget spAccountBanner(BuildContext context) => ValueListenableBuilder<String?>(
      valueListenable: YouTubeMusic.homeAuthError,
      builder: (context, err, _) {
        if (err == null) return const SizedBox.shrink();
        final cs = context.cs;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
            decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              Icon(Icons.account_circle_outlined, color: cs.onErrorContainer),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text("Couldn't load your account", style: xpT(14, w: FontWeight.w700, c: cs.onErrorContainer)),
                  Text(xpErrorText(err), maxLines: 3, overflow: TextOverflow.ellipsis,
                      style: xpT(12.5, c: cs.onErrorContainer.withOpacity(0.85))),
                ]),
              ),
              TextButton(
                onPressed: () => showYtAccountSheet(context),
                child: Text('Fix', style: xpT(14, w: FontWeight.w700, c: cs.onErrorContainer)),
              ),
            ]),
          ),
        );
      },
    );


/// Tidal-style pill button: filled white (primary action) or outlined.
Widget spPill(BuildContext context, IconData icon, String label, bool filled, VoidCallback onTap) {
  final cs = context.cs;
  return XpPress(
    onTap: onTap,
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        color: filled ? cs.onSurface : Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        border: filled ? null : Border.all(color: cs.outline.withOpacity(0.6)),
      ),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: filled ? cs.surface : cs.onSurface, size: 21),
        const SizedBox(width: 7),
        Text(label, style: xpT(15, w: FontWeight.w700, c: filled ? cs.surface : cs.onSurface)),
      ]),
    ),
  );
}


// ═══════════════════════════════ TIDAL ═══════════════════════════════
// Sign in with a code at link.tidal.com, then your TIDAL favorites, playlists,
// albums and artists show up in My Collection and play here (FLAC or AAC).

class TidalStatus {
  final bool signedIn;
  final String? name;
  const TidalStatus(this.signedIn, this.name);
}

class Tidal {
  static const _ch = MethodChannel('com.alexlmp.app/tidal');
  static final ValueNotifier<TidalStatus> status = ValueNotifier(const TidalStatus(false, null));
  static final Map<String, Map<String, dynamic>> _known = {};
  static List<TrackItem>? cachedFavorites;
  static bool _inited = false;
  static final ValueNotifier<int> favRevision = ValueNotifier(0);
  static final Map<String, Set<String>> _fav = {};
  static final Set<String> _mine = {};
  static List<Map<String, dynamic>>? cachedPlaylists;

  static bool isMine(String uuid) => _mine.contains(uuid);
  static bool isFavorite(String type, String id) => _fav['${type}s']?.contains(id) ?? false;

  /// Pulls your TIDAL favorites (songs, albums, artists, playlists) so hearts
  /// and follow buttons here match TIDAL.
  static Future<void> syncFavorites() async {
    if (!status.value.signedIn) return;
    try {
      final m = Map<String, dynamic>.from(await _ch.invokeMethod('favoriteIds') as Map);
      for (final k in ['tracks', 'albums', 'artists', 'playlists']) {
        _fav[k] = {for (final v in (m[k] as List? ?? const [])) v.toString()};
      }
      appState.syncTidalLikes(_fav['tracks']!);
      favRevision.value++;
    } catch (_) {}
  }

  static Future<void> setFavorite(String type, String id, bool on) async {
    await _ch.invokeMethod('favorite', {'type': type, 'id': id, 'on': on});
    final set = _fav.putIfAbsent('${type}s', () => <String>{});
    on ? set.add(id) : set.remove(id);
    favRevision.value++;
  }

  static Future<void> editPlaylist(String uuid, {String? title, List<String>? order, List<String> add = const []}) async {
    await _ch.invokeMethod('editPlaylist', {'id': uuid, 'title': title, 'order': order, 'add': add});
    if (title != null) cachedPlaylists = null;
  }

  static Future<void> init() async {
    if (_inited) return;
    _inited = true;
    try {
      final raw = appState.str('tidal_tracks', '');
      if (raw.isNotEmpty) {
        final m = jsonDecode(raw) as Map<String, dynamic>;
        m.forEach((k, v) => _known[k] = Map<String, dynamic>.from(v as Map));
        var i = 0;
        audioHandler.restoreTracks([for (final v in _known.values) fromMap(v, i++)]);
      }
    } catch (_) {}
    await refresh();
  }

  static Future<void> refresh() async {
    try {
      final m = Map<String, dynamic>.from(await _ch.invokeMethod('status') as Map);
      status.value = TidalStatus(m['signedIn'] == true, m['name'] as String?);
      if (status.value.signedIn) {
        unawaited(favorites().then((_) {}, onError: (_) {}));
        unawaited(syncFavorites());
        unawaited(playlists().then((_) {}, onError: (_) {}));
      }
    } catch (_) {}
  }

  static String idOf(TrackItem t) => t.source.substring('tidal:'.length);

  static TrackItem fromMap(Map<String, dynamic> m, int i) => TrackItem(
        id: 'td_${m['id']}',
        title: cleanText(m['title'], 'Unknown Track'),
        artist: cleanText(m['artist'], 'Unknown Artist'),
        album: cleanText(m['album'], 'TIDAL'),
        durationSeconds: (m['durationSeconds'] as num?)?.toInt() ?? 0,
        artColors: kArtPalettes[i % kArtPalettes.length].colors,
        source: 'tidal:${m['id']}',
        artworkUrl: m['thumbnail'] as String?,
      );

  static Map<String, dynamic> _toMap(TrackItem t) => {
        'id': idOf(t),
        'title': t.title,
        'artist': t.artist,
        'album': t.album,
        'durationSeconds': t.durationSeconds,
        'thumbnail': t.artworkUrl,
      };

  /// Keeps a TIDAL song's details so it still shows (in recents, likes and
  /// playlists) after the app restarts.
  static void remember(TrackItem t) {
    if (!t.isTidal) return;
    _known[t.id] = _toMap(t);
    if (_known.length > 3000) _known.remove(_known.keys.first);
    appState.setStr('tidal_tracks', jsonEncode(_known));
    audioHandler.ensureInLibrary(t);
  }

  static List<TrackItem> _tracks(Object? raw) {
    final list = (raw as List?) ?? const [];
    var i = 0;
    return [for (final e in list) fromMap(Map<String, dynamic>.from(e as Map), i++)];
  }

  static List<Map<String, dynamic>> _maps(Object? raw) =>
      [for (final e in (raw as List?) ?? const []) Map<String, dynamic>.from(e as Map)];

  static Future<Map<String, dynamic>> startLogin() async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('startLogin') as Map);

  static Future<bool> pollLogin(String deviceCode, int key) async {
    final m = Map<String, dynamic>.from(await _ch.invokeMethod('pollLogin', {'deviceCode': deviceCode, 'key': key}) as Map);
    if (m['pending'] == true) return false;
    await refresh();
    return true;
  }

  static Future<void> signOut() async {
    await _ch.invokeMethod('signOut');
    cachedFavorites = null;
    status.value = const TidalStatus(false, null);
  }

  static Future<void> setKeys(String id, String secret) => _ch.invokeMethod('setKeys', {'id': id, 'secret': secret});

  static Future<List<TrackItem>> favorites() async {
    final l = _tracks(await _ch.invokeMethod('favorites'));
    cachedFavorites = l;
    status.value = TidalStatus(status.value.signedIn, status.value.name);
    return l;
  }

  static Future<List<Map<String, dynamic>>> playlists() async {
    final l = _maps(await _ch.invokeMethod('playlists'));
    _mine
      ..clear()
      ..addAll([for (final p in l) if (p['mine'] == true) p['id'].toString()]);
    cachedPlaylists = l;
    return l;
  }
  static Future<List<Map<String, dynamic>>> albums() async => _maps(await _ch.invokeMethod('albums'));
  static Future<List<Map<String, dynamic>>> artists() async => _maps(await _ch.invokeMethod('artists'));
  static Future<List<TrackItem>> playlistTracks(String id) async => _tracks(await _ch.invokeMethod('playlistTracks', {'id': id}));
  static Future<List<TrackItem>> albumTracks(String id) async => _tracks(await _ch.invokeMethod('albumTracks', {'id': id}));
  static Future<List<TrackItem>> artistTracks(String id) async => _tracks(await _ch.invokeMethod('artistTracks', {'id': id}));

  static Future<Map<String, dynamic>> search(String q) async =>
      Map<String, dynamic>.from(await _ch.invokeMethod('search', {'query': q}) as Map);

  static Future<String> streamUrl(TrackItem t) async {
    final url = await _ch.invokeMethod<String>('stream', {'id': idOf(t), 'quality': appState.str('tidal_quality', 'LOSSLESS')});
    if (url == null || url.isEmpty) throw Exception('No TIDAL stream');
    return url;
  }

  static void syncLike(String id, bool on) {
    final t = audioHandler.trackById(id);
    if (t != null) remember(t);
    if (!status.value.signedIn) return;
    _ch.invokeMethod('like', {'id': id.substring(3), 'like': on}).catchError((_) => null);
    final set = _fav.putIfAbsent('tracks', () => <String>{});
    on ? set.add(id.substring(3)) : set.remove(id.substring(3));
  }
}

/// Opens a TIDAL list as a normal playlist page (it loads inside the page).
void tidalOpen(BuildContext context, String ref, String title, {String? sub, String? image}) =>
    Navigator.of(context).push(xpRoute(XpCollectionPage.tidal(ref: ref, title: title, subtitle: sub ?? 'TIDAL', thumbnail: image)));

/// TIDAL sign-in and options.
void showTidalSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.cs.surfaceContainer,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => XpThemed(child: const _TidalSheet()),
  );
}

class _TidalSheet extends StatefulWidget {
  const _TidalSheet();
  @override
  State<_TidalSheet> createState() => _TidalSheetState();
}

class _TidalSheetState extends State<_TidalSheet> {
  Map<String, dynamic>? _login;
  String? _error;
  bool _busy = false;
  Timer? _poll;
  final _id = TextEditingController();
  final _secret = TextEditingController();
  bool _keys = false;

  @override
  void dispose() {
    _poll?.cancel();
    _id.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final l = await Tidal.startLogin();
      if (!mounted) return;
      setState(() => _login = l);
      openExternalUrl(l['url'] as String);
      final every = Duration(seconds: max(2, (l['interval'] as num?)?.toInt() ?? 2));
      final until = DateTime.now().add(Duration(seconds: (l['expiresIn'] as num?)?.toInt() ?? 300));
      _poll = Timer.periodic(every, (t) async {
        if (DateTime.now().isAfter(until)) {
          t.cancel();
          if (mounted) setState(() {
            _login = null;
            _error = 'The code expired. Try again.';
          });
          return;
        }
        try {
          if (await Tidal.pollLogin(l['deviceCode'] as String, (l['key'] as num?)?.toInt() ?? 0)) {
            t.cancel();
            if (mounted) setState(() => _login = null);
          }
        } catch (e) {
          t.cancel();
          if (mounted) setState(() {
            _login = null;
            _error = xpErrorText(e);
          });
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = xpErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ValueListenableBuilder<TidalStatus>(
      valueListenable: Tidal.status,
      builder: (context, st, _) => Padding(
        padding: EdgeInsets.fromLTRB(22, 18, 22, 22 + MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Center(
            child: Container(width: 36, height: 4, decoration: BoxDecoration(color: cs.outline, borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 18),
          Text('TIDAL', style: xpT(24, w: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            st.signedIn
                ? 'Signed in as ${st.name ?? 'TIDAL'}. Your TIDAL music is in My Collection.'
                : 'Connect your TIDAL account to play your TIDAL favorites, playlists and albums here, next to YouTube Music.',
            style: xpT(14, w: FontWeight.w500, c: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          if (st.signedIn) ...[
            Text('STREAM QUALITY', style: xpT(12, ls: 1.1, w: FontWeight.w700, c: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Row(children: [
              spChip(context, 'Lossless (FLAC)', appState.str('tidal_quality', 'LOSSLESS') == 'LOSSLESS',
                  () => setState(() => appState.setStr('tidal_quality', 'LOSSLESS'))),
              spChip(context, 'High (AAC, less data)', appState.str('tidal_quality', 'LOSSLESS') == 'HIGH',
                  () => setState(() => appState.setStr('tidal_quality', 'HIGH'))),
            ].map((w) => SizedBox(height: 36, child: w)).toList()),
            const SizedBox(height: 20),
            spPill(context, Icons.logout_rounded, 'Sign out of TIDAL', false, () => Tidal.signOut()),
          ] else if (_login != null) ...[
            Center(
              child: Column(children: [
                Text('Approve this code on TIDAL', style: xpT(14, w: FontWeight.w600, c: cs.onSurfaceVariant)),
                const SizedBox(height: 10),
                SelectableText(_login!['userCode'] as String? ?? '', style: xpT(40, w: FontWeight.w800, ls: 4)),
                const SizedBox(height: 6),
                Text('Waiting for you to approve…', style: xpT(13, w: FontWeight.w500, c: cs.onSurfaceVariant)),
              ]),
            ),
            const SizedBox(height: 18),
            spPill(context, Icons.open_in_new_rounded, 'Open TIDAL again', true, () => openExternalUrl(_login!['url'] as String)),
          ] else ...[
            spPill(context, Icons.login_rounded, _busy ? 'Starting…' : 'Connect TIDAL', true, _busy ? () {} : _start),
            const SizedBox(height: 8),
            Text('You will get a code to approve on TIDAL\'s website. Uses community TIDAL keys, so TIDAL may block it at some point.',
                style: xpT(12.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: xpT(13, w: FontWeight.w600, c: cs.error)),
          ],
          const SizedBox(height: 14),
          GestureDetector(
            onTap: () => setState(() => _keys = !_keys),
            child: Text(_keys ? 'Hide advanced' : 'Advanced: use your own TIDAL keys',
                style: xpT(13, w: FontWeight.w600, c: cs.onSurfaceVariant)),
          ),
          if (_keys) ...[
            const SizedBox(height: 8),
            TextField(controller: _id, decoration: const InputDecoration(labelText: 'Client ID')),
            TextField(controller: _secret, decoration: const InputDecoration(labelText: 'Client secret')),
            const SizedBox(height: 10),
            spPill(context, Icons.save_outlined, 'Save keys', false, () async {
              await Tidal.setKeys(_id.text.trim(), _secret.text.trim());
              if (context.mounted) xpSnack(context, 'Saved. Sign in again to use them.');
            }),
          ],
        ]),
      ),
    );
  }
}

/// A grid of TIDAL playlists, albums or artists.
class TidalGridPage extends StatelessWidget {
  final String kind; // playlists | albums | artists
  const TidalGridPage({super.key, required this.kind});
  @override
  Widget build(BuildContext context) {
    final title = const {'playlists': 'TIDAL playlists', 'albums': 'TIDAL albums', 'artists': 'TIDAL artists'}[kind]!;
    return XpThemed(
      child: Builder(builder: (context) {
        final cs = context.cs;
        return Scaffold(
          backgroundColor: cs.surface,
          body: FutureBuilder<List<Map<String, dynamic>>>(
            future: kind == 'albums' ? Tidal.albums() : (kind == 'artists' ? Tidal.artists() : Tidal.playlists()),
            builder: (context, snap) {
              final items = snap.data ?? const [];
              return CustomScrollView(slivers: [
                SliverToBoxAdapter(child: spHeader(context, title, const [], onBack: () => Navigator.maybePop(context))),
                if (snap.connectionState == ConnectionState.waiting)
                  const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(40), child: Center(child: XpLoading())))
                else if (snap.hasError)
                  SliverToBoxAdapter(child: _XpEmpty(icon: Icons.error_outline_rounded, title: "Couldn't load", sub: xpErrorText(snap.error)))
                else if (items.isEmpty)
                  SliverToBoxAdapter(child: _XpEmpty(icon: Icons.library_music_outlined, title: 'Nothing here yet', sub: 'Save some on TIDAL and they show up here.'))
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(18, 6, 18, 40 + MediaQuery.of(context).padding.bottom),
                    sliver: SliverGrid.builder(
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2, mainAxisSpacing: 16, crossAxisSpacing: 14, childAspectRatio: 0.78),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final m = items[i];
                        final name = (m['title'] ?? m['name'] ?? '').toString();
                        final sub = kind == 'artists'
                            ? 'Artist'
                            : (kind == 'albums' ? (m['artist'] ?? '').toString() : '${m['count'] ?? 0} tracks');
                        return LayoutBuilder(
                          builder: (context, c) => SpCard(
                            art: xpUrlArt(m['image'] as String?, icon: kind == 'artists' ? Icons.person_rounded : Icons.album_rounded),
                            title: name,
                            sub: sub,
                            round: kind == 'artists',
                            size: c.maxWidth,
                            onTap: () => tidalOpen(
                              context,
                              '${kind == 'albums' ? 'album' : (kind == 'artists' ? 'artist' : 'playlist')}:${m['id']}',
                              name,
                              sub: kind == 'artists' ? 'Top tracks on TIDAL' : (kind == 'albums' ? sub : 'TIDAL playlist'),
                              image: m['image'] as String?,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ]);
            },
          ),
        );
      }),
    );
  }
}

/// Search the TIDAL catalog.
class TidalSearchPage extends StatefulWidget {
  const TidalSearchPage({super.key});
  @override
  State<TidalSearchPage> createState() => _TidalSearchPageState();
}

class _TidalSearchPageState extends State<TidalSearchPage> {
  final _q = TextEditingController();
  Future<Map<String, dynamic>>? _f;
  Timer? _deb;

  @override
  void dispose() {
    _q.dispose();
    _deb?.cancel();
    super.dispose();
  }

  void _run(String v) {
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 400), () {
      if (v.trim().isEmpty) return;
      setState(() => _f = Tidal.search(v.trim()));
    });
  }

  @override
  Widget build(BuildContext context) {
    return XpThemed(
      child: Builder(builder: (context) {
        final cs = context.cs;
        final top = MediaQuery.of(context).padding.top;
        return Scaffold(
          backgroundColor: cs.surface,
          body: Column(children: [
            Padding(
              padding: EdgeInsets.fromLTRB(4, top + 8, 14, 8),
              child: Row(children: [
                IconButton(icon: const Icon(Icons.arrow_back_rounded), onPressed: () => Navigator.maybePop(context)),
                Expanded(
                  child: Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: cs.surfaceContainerHigh, borderRadius: BorderRadius.circular(6)),
                    child: Row(children: [
                      Icon(Icons.search_rounded, color: cs.onSurfaceVariant, size: 21),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _q,
                          autofocus: true,
                          onChanged: _run,
                          onSubmitted: _run,
                          style: xpT(15, w: FontWeight.w500),
                          decoration: InputDecoration(
                            hintText: 'Search TIDAL',
                            hintStyle: xpT(15, w: FontWeight.w500, c: cs.onSurfaceVariant),
                            border: InputBorder.none,
                            isCollapsed: true,
                          ),
                        ),
                      ),
                    ]),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: _f == null
                  ? const SizedBox()
                  : FutureBuilder<Map<String, dynamic>>(
                      future: _f,
                      builder: (context, snap) {
                        if (snap.connectionState == ConnectionState.waiting) return const Center(child: XpLoading());
                        if (snap.hasError) {
                          return _XpEmpty(icon: Icons.error_outline_rounded, title: "Couldn't search", sub: xpErrorText(snap.error));
                        }
                        final m = snap.data ?? const {};
                        final tracks = Tidal._tracks(m['tracks']);
                        final albums = Tidal._maps(m['albums']);
                        final artists = Tidal._maps(m['artists']);
                        final pls = Tidal._maps(m['playlists']);
                        return ListView(padding: EdgeInsets.only(bottom: 40 + MediaQuery.of(context).padding.bottom), children: [
                          if (tracks.isNotEmpty) ...[
                            xpSection(context, 'Tracks'),
                            for (var i = 0; i < min(10, tracks.length); i++)
                              XpSongRow(track: tracks[i], onTap: () => xpPlay(tracks, i)),
                          ],
                          if (artists.isNotEmpty)
                            spShelf(context, 'Artists', [
                              for (final a in artists)
                                SpCard(
                                  art: xpUrlArt(a['image'] as String?, icon: Icons.person_rounded),
                                  title: (a['name'] ?? '').toString(),
                                  sub: 'Artist',
                                  round: true,
                                  onTap: () => tidalOpen(context, 'artist:${a['id']}', (a['name'] ?? '').toString(),
                                      sub: 'Top tracks on TIDAL', image: a['image'] as String?),
                                ),
                            ]),
                          if (albums.isNotEmpty)
                            spShelf(context, 'Albums', [
                              for (final a in albums)
                                SpCard(
                                  art: xpUrlArt(a['image'] as String?),
                                  title: (a['title'] ?? '').toString(),
                                  sub: (a['artist'] ?? '').toString(),
                                  onTap: () => tidalOpen(context, 'album:${a['id']}', (a['title'] ?? '').toString(),
                                      sub: (a['artist'] ?? '').toString(), image: a['image'] as String?),
                                ),
                            ]),
                          if (pls.isNotEmpty)
                            spShelf(context, 'Playlists', [
                              for (final p in pls)
                                SpCard(
                                  art: xpUrlArt(p['image'] as String?),
                                  title: (p['title'] ?? '').toString(),
                                  sub: '${p['count'] ?? 0} tracks',
                                  onTap: () => tidalOpen(context, 'playlist:${p['id']}', (p['title'] ?? '').toString(),
                                      sub: 'TIDAL playlist', image: p['image'] as String?),
                                ),
                            ]),
                          if (tracks.isEmpty && albums.isEmpty && artists.isEmpty && pls.isEmpty)
                            _XpEmpty(icon: Icons.search_off_rounded, title: 'No results', sub: 'Try another search.'),
                        ]);
                      },
                    ),
            ),
          ]),
        );
      }),
    );
  }
}


String? xpChannelId(String url) {
  if (url.startsWith('UC')) return url;
  return RegExp(r'channel/(UC[A-Za-z0-9_-]+)').firstMatch(url)?.group(1);
}

Set<String> xpYtFollowing() => {for (final v in appState.str('yt_following', '').split(',')) if (v.isNotEmpty) v};

/// Add a song to a playlist: here on the phone, on YouTube Music (YouTube songs)
/// or on TIDAL (TIDAL songs). Changes go to the service itself.
void showXpAddToPlaylist(BuildContext context, TrackItem t) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.cs.surfaceContainer,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => XpThemed(
      child: Builder(builder: (ctx) {
        final cs = ctx.cs;
        Future<List<(String, String, String?)>> remote() async {
          if (t.isYouTube && ytAccount.value.signedIn) {
            final l = await YouTubeMusic.libraryPlaylists();
            return [for (final p in l) if (YouTubeMusic.isOwnPlaylist(p.playlistId)) (p.playlistId, p.title, p.thumbnail)];
          }
          if (t.isTidal && Tidal.status.value.signedIn) {
            final l = Tidal.cachedPlaylists ?? await Tidal.playlists();
            return [for (final p in l) if (p['mine'] == true) (p['id'].toString(), p['title'].toString(), p['image'] as String?)];
          }
          return const [];
        }

        Widget row(Widget art, String title, String sub, VoidCallback onTap) => ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
              leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 48, height: 48, child: art)),
              title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15.5, w: FontWeight.w600)),
              subtitle: Text(sub, style: xpT(12.5, c: cs.onSurfaceVariant)),
              onTap: onTap,
            );
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          maxChildSize: 0.92,
          builder: (ctx, sc) => FutureBuilder<List<(String, String, String?)>>(
            future: remote(),
            builder: (ctx, snap) {
              final service = t.isTidal ? 'TIDAL' : 'YouTube Music';
              return ListView(controller: sc, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                  child: Text('Add to playlist', style: xpT(20, w: FontWeight.w700)),
                ),
                if (!t.isLocal) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                    child: Text('ON ${service.toUpperCase()}', style: xpT(12, ls: 1.1, w: FontWeight.w700, c: cs.onSurfaceVariant)),
                  ),
                  if (snap.connectionState == ConnectionState.waiting)
                    const Padding(padding: EdgeInsets.all(16), child: Center(child: XpLoading()))
                  else if ((snap.data ?? const []).isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      child: Text(snap.hasError ? xpErrorText(snap.error) : 'No playlists of yours on $service yet.',
                          style: xpT(13, c: cs.onSurfaceVariant)),
                    )
                  else
                    for (final p in snap.data!)
                      row(xpUrlArt(p.$3), p.$2, service, () async {
                        Navigator.pop(ctx);
                        try {
                          if (t.isTidal) {
                            await Tidal.editPlaylist(p.$1, add: [Tidal.idOf(t)]);
                          } else {
                            await YouTubeMusic.editPlaylist(p.$1, add: [t.ytVideoId!]);
                          }
                          appNotice.value = 'Added to ${p.$2}';
                        } catch (e) {
                          appNotice.value = "Couldn't add to ${p.$2}. (${xpErrorText(e)})";
                        }
                      }),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                  child: Text('ON THIS PHONE', style: xpT(12, ls: 1.1, w: FontWeight.w700, c: cs.onSurfaceVariant)),
                ),
                row(Container(color: cs.primaryContainer, child: Icon(Icons.add_rounded, color: cs.onPrimaryContainer)),
                    'New playlist', 'Only in this app', () {
                  Navigator.pop(ctx);
                  showAddToPlaylistSheet(context, audioHandler.ensureInLibrary(t));
                }),
                for (final pl in appState.playlists)
                  row(pmLocalPlaylistArt(pl), pl.name, '${pl.trackIds.length} songs', () {
                    Navigator.pop(ctx);
                    audioHandler.ensureInLibrary(t);
                    if (t.isTidal) Tidal.remember(t);
                    appState.addToPlaylist(pl.id, t.id);
                    appNotice.value = 'Added to ${pl.name}';
                  }),
                SizedBox(height: 20 + MediaQuery.of(ctx).padding.bottom),
              ]);
            },
          ),
        );
      }),
    ),
  );
}

/// Rename, reorder and remove songs from a YouTube Music or TIDAL playlist.
class XpPlaylistEditPage extends StatefulWidget {
  final String title;
  final List<TrackItem> tracks;
  final Future<void> Function(String? title, List<TrackItem> order) onSave;
  const XpPlaylistEditPage({super.key, required this.title, required this.tracks, required this.onSave});
  @override
  State<XpPlaylistEditPage> createState() => _XpPlaylistEditPageState();
}

class _XpPlaylistEditPageState extends State<XpPlaylistEditPage> {
  late final TextEditingController _name = TextEditingController(text: widget.title);
  late final List<TrackItem> _list = [...widget.tracks];
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final newName = _name.text.trim();
      await widget.onSave(newName.isNotEmpty && newName != widget.title ? newName : null, _list);
      if (mounted) {
        xpSnack(context, 'Playlist updated');
        Navigator.maybePop(context);
      }
    } catch (e) {
      if (mounted) xpSnack(context, xpErrorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return XpThemed(
      child: Builder(builder: (context) {
        final cs = context.cs;
        return Scaffold(
          backgroundColor: cs.surface,
          appBar: AppBar(
            backgroundColor: cs.surface,
            title: Text('Edit playlist', style: xpT(18, w: FontWeight.w700)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: _saving
                    ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)))
                    : FilledButton(onPressed: _save, child: const Text('Save')),
              ),
            ],
          ),
          body: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
              child: TextField(
                controller: _name,
                style: xpT(18, w: FontWeight.w600),
                decoration: InputDecoration(
                  labelText: 'Name',
                  filled: true,
                  fillColor: cs.surfaceContainerHigh,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Text('Drag to reorder, tap − to remove', style: xpT(13, c: cs.onSurfaceVariant)),
            ),
            Expanded(
              child: ReorderableListView.builder(
                padding: EdgeInsets.only(bottom: 30 + MediaQuery.of(context).padding.bottom),
                itemCount: _list.length,
                onReorder: (a, b) => setState(() {
                  if (b > a) b--;
                  _list.insert(b, _list.removeAt(a));
                }),
                itemBuilder: (context, i) {
                  final t = _list[i];
                  return ListTile(
                    key: ValueKey('${t.id}_$i'),
                    contentPadding: const EdgeInsets.only(left: 6, right: 8),
                    leading: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        icon: Icon(Icons.remove_circle_rounded, color: cs.error),
                        onPressed: () => setState(() => _list.removeAt(i)),
                      ),
                      ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 44, height: 44, child: xpTrackArt(t))),
                    ]),
                    title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15, w: FontWeight.w600)),
                    subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(12.5, c: cs.onSurfaceVariant)),
                    trailing: ReorderableDragStartListener(index: i, child: Icon(Icons.drag_handle_rounded, color: cs.onSurfaceVariant)),
                  );
                },
              ),
            ),
          ]),
        );
      }),
    );
  }
}


const List<Color> kXpAccents = [
  Color(0xFFFF6B3D), // orange
  Color(0xFFFF4E6A), // red-pink
  Color(0xFFE57CFF), // violet
  Color(0xFF8C7CFF), // indigo
  Color(0xFF4FA8FF), // blue
  Color(0xFF33D1D9), // teal
  Color(0xFF4DD77F), // green
  Color(0xFFFFC23D), // gold
];


/// Only TIDAL is signed in: the main search goes to TIDAL.
bool spTidalFirst() => Tidal.status.value.signedIn && !ytAccount.value.signedIn;

/// Opens the main search (TIDAL when that's the only account, else YouTube Music).
void spOpenSearch(BuildContext context) => Navigator.of(context).push(xpRoute(
    spTidalFirst() ? const TidalSearchPage() : const Scaffold(body: XpSearchPage(back: true))));
