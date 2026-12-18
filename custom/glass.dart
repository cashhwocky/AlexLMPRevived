part of 'expressive.dart';

// ═══════════════════════════════ Liquid glass ═══════════════════════════════
//
// Graphite + Ambient: #121212 screens, a soft glow of the current cover's
// colours at the top, and real glass (blur + saturation + a bright rim) only
// on controls: tab bar, sliders, mini player, round buttons, seek handle.

const Color kLgBase = Color(0xFF121212);
const Color kLgSub = Color(0xFFA7A7A7);

/// 2 = full motion, 1 = reduced, 0 = off. Settings > Appearance > Animations.
int get lgMotion => const {'off': 0, 'reduced': 1}[appState.str('lg_motion', 'full')] ?? 2;
bool get lgFull => lgMotion == 2;
Duration lgDur(int ms) => lgMotion == 0 ? Duration.zero : Duration(milliseconds: lgMotion == 1 ? (ms * .6).round() : ms);

bool _lgLight(BuildContext context) => Theme.of(context).brightness == Brightness.light;


// Saturation costs an extra full pass per frame, so only the blur is used live.
ui.ImageFilter _lgFilter(double blur) => ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.clamp);

/// Real blur behind the tab bar and mini player (Settings > Appearance).
bool get lgBlurOn => appState.b('lg_blur', true);

/// Frosted glass: blurs and saturates whatever is behind it, with a bright
/// specular rim (light from the top left) and a soft inner highlight.
class LGlass extends StatelessWidget {
  final Widget? child;
  final double radius;
  final bool circle;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final double blur;
  final bool shadow;
  final Color? tint;
  /// Blur what's behind (expensive). Only the tab bar and mini player use it;
  /// everything else is drawn glass (gradient, rim, highlight) and costs nothing.
  final bool blurred;
  const LGlass({super.key, this.child, this.radius = 22, this.circle = false, this.width, this.height, this.padding,
      this.blur = 18, this.shadow = true, this.tint, this.blurred = false});

  @override
  Widget build(BuildContext context) {
    final light = _lgLight(context);
    final br = circle ? null : BorderRadius.circular(radius);
    final live = blurred && lgBlurOn;
    final fill = DecoratedBox(
      decoration: BoxDecoration(
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: br,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: light
            ? [Colors.white.withOpacity(.70), Colors.white.withOpacity(.45), Colors.white.withOpacity(.62)]
            : blurred && !live
                ? [const Color(0xF0303034), const Color(0xF0232326), const Color(0xF02C2C30)]
                : [Colors.white.withOpacity(.20), Colors.white.withOpacity(.07), Colors.white.withOpacity(.13)],
          stops: const [0, .5, 1]),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(shape: circle ? BoxShape.circle : BoxShape.rectangle, borderRadius: br, color: tint ?? Colors.transparent),
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      ),
    );
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        shape: circle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: br,
        boxShadow: shadow ? [BoxShadow(color: Colors.black.withOpacity(light ? .12 : .35), blurRadius: 24, offset: const Offset(0, 8))] : null,
      ),
      child: live
          ? RepaintBoundary(child: ClipPath(
              clipper: _LgClip(radius, circle),
              child: BackdropFilter(
                filter: _lgFilter(blur),
                child: CustomPaint(foregroundPainter: _LgRim(radius, circle, light, strength: 1.2), child: fill),
              ),
            ))
          : CustomPaint(foregroundPainter: _LgRim(radius, circle, light), child: fill),
    );
  }
}

class _LgClip extends CustomClipper<Path> {
  final double r;
  final bool circle;
  _LgClip(this.r, this.circle);
  @override
  Path getClip(Size s) => circle
      ? (Path()..addOval(Offset.zero & s))
      : (Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(min(r, s.shortestSide / 2)))));
  @override
  bool shouldReclip(_LgClip o) => o.r != r || o.circle != circle;
}

/// Everything that makes it read as thick liquid glass, drawn with plain
/// gradients (cheap): a curved top sheen, a specular streak along the top-left
/// edge, light pooling at the bottom (refraction), an inner shadow that gives
/// the edge thickness, and a faint iridescent rim.
class _LgRim extends CustomPainter {
  final double r;
  final bool circle;
  final bool light;
  final double strength;
  _LgRim(this.r, this.circle, this.light, {this.strength = 1});
  @override
  void paint(Canvas c, Size s) {
    if (s.isEmpty) return;
    final rect = Offset.zero & s;
    final rad = circle ? s.shortestSide / 2 : min(r, s.shortestSide / 2);
    final rr = RRect.fromRectAndRadius(rect, Radius.circular(rad));
    final k = strength;
    c.save();
    c.clipRRect(rr);
    // Curved sheen over the top.
    final sheen = Rect.fromCenter(center: Offset(s.width * .5, -s.height * .15), width: s.width * 1.5, height: s.height * 1.25);
    c.drawOval(sheen, Paint()
      ..shader = RadialGradient(colors: [Colors.white.withOpacity((light ? .55 : .22) * k), Colors.white.withOpacity(0)], stops: const [0, 1])
          .createShader(sheen));
    // Light pooling along the bottom edge, as if refracted through the glass.
    final pool = Rect.fromCenter(center: Offset(s.width * .5, s.height * 1.05), width: s.width * 1.1, height: s.height * .9);
    c.drawOval(pool, Paint()
      ..shader = RadialGradient(colors: [Colors.white.withOpacity((light ? .25 : .12) * k), Colors.white.withOpacity(0)])
          .createShader(pool));
    // Inner shadow at the bottom: gives the edge thickness.
    c.drawRRect(rr.deflate(1.4), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Colors.black.withOpacity(0), Colors.black.withOpacity((light ? .06 : .22) * k)]).createShader(rect));
    // Specular streak hugging the top-left curve.
    c.drawRRect(rr.deflate(2.2), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(begin: Alignment.topLeft, end: const Alignment(.1, .2), colors: [
        Colors.white.withOpacity((light ? .9 : .55) * k),
        Colors.white.withOpacity(0),
      ]).createShader(rect));
    c.restore();
    // Rim: bright top-left, faint iridescence, soft bottom-right.
    c.drawRRect(rr.deflate(.5), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
        Colors.white.withOpacity(light ? .95 : .70),
        const Color(0xFF9FE8FF).withOpacity(light ? .25 : .22),
        Colors.white.withOpacity(light ? .30 : .08),
        const Color(0xFFFFA8E0).withOpacity(light ? .25 : .20),
        Colors.white.withOpacity(light ? .75 : .42),
      ], stops: const [0, .3, .55, .78, 1]).createShader(rect));
  }

  @override
  bool shouldRepaint(_LgRim o) => o.r != r || o.circle != circle || o.light != light || o.strength != strength;
}

/// The bright pill that slides inside glass bars (selected tab, toggle).
class LPill extends StatelessWidget {
  final double radius;
  final double lift;
  const LPill({super.key, this.radius = 26, this.lift = 0});
  @override
  Widget build(BuildContext context) {
    final light = _lgLight(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: light
            ? [Colors.white, Colors.white.withOpacity(.78)]
            : [Colors.white.withOpacity(.30 - lift * .10), Colors.white.withOpacity(.10 - lift * .03), Colors.white.withOpacity(.18 - lift * .06)],
          stops: light ? null : const [0, .55, 1]),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(light ? .12 : .30), blurRadius: 12 + lift * 14, offset: Offset(0, 4 + lift * 5)),
          if (lift > 0) BoxShadow(color: Colors.white.withOpacity(.12 * lift), blurRadius: 20, spreadRadius: 1),
        ],
      ),
      child: CustomPaint(painter: _LgRim(radius, false, light, strength: 1.5 + lift * .6)),
    );
  }
}

/// Glass bar with a pill that slides between items. Tap an item, or drag along
/// the bar: the pill lifts, follows your finger, stretches with speed and
/// springs onto the nearest item.
class LGlassTabs extends StatefulWidget {
  final int count;
  final int index;
  final ValueChanged<int> onChanged;
  final Widget Function(BuildContext context, int i, double selected) item;
  final double height;
  final double radius;
  final double inset;
  final bool glass;
  final bool blurred;
  const LGlassTabs({super.key, required this.count, required this.index, required this.onChanged, required this.item,
      this.height = 44, this.radius = 22, this.inset = 4, this.glass = true, this.blurred = false});
  @override
  State<LGlassTabs> createState() => _LGlassTabsState();
}

class _LGlassTabsState extends State<LGlassTabs> with TickerProviderStateMixin {
  late final AnimationController _pos = AnimationController.unbounded(vsync: this, value: widget.index.toDouble());
  late final AnimationController _lift = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  bool _dragging = false;
  double _w = 1;

  @override
  void didUpdateWidget(LGlassTabs old) {
    super.didUpdateWidget(old);
    if (!_dragging && widget.index != old.index) _to(widget.index, 0);
  }

  void _to(int i, double v) {
    if (lgMotion == 0) {
      _pos.value = i.toDouble();
      return;
    }
    _pos.animateWith(SpringSimulation(
        SpringDescription(mass: 1, stiffness: lgFull ? 380 : 600, damping: lgFull ? 22 : 34), _pos.value, i.toDouble(), v));
  }

  @override
  void dispose() {
    _pos.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _tap(int i) {
    if (i != widget.index) HapticFeedback.selectionClick();
    _to(i, (i - _pos.value).sign * 2);
    widget.onChanged(i);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.count;
    final bar = LayoutBuilder(builder: (context, box) {
      final w = (box.maxWidth - widget.inset * 2) / n;
      _w = w;
      final h = widget.height - widget.inset * 2;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {
          _dragging = true;
          _pos.stop();
          if (lgMotion > 0) _lift.forward();
          HapticFeedback.selectionClick();
        },
        onHorizontalDragUpdate: (d) => _pos.value = (_pos.value + d.delta.dx / _w).clamp(-.25, n - .75),
        onHorizontalDragEnd: (d) {
          _dragging = false;
          _lift.reverse();
          final v = (d.primaryVelocity ?? 0) / _w;
          final target = (_pos.value + v * .12).round().clamp(0, n - 1);
          _to(target, v);
          if (target != widget.index) {
            HapticFeedback.selectionClick();
            widget.onChanged(target);
          }
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([_pos, _lift]),
          builder: (context, _) {
            final p = _pos.value;
            final speed = lgFull ? (_pos.velocity.abs() / 14).clamp(0.0, .42) : 0.0;
            final lift = _lift.value;
            final pw = w * (1 + speed + lift * .10);
            final ph = h * (1 - speed * .22 + lift * .14);
            return Stack(clipBehavior: Clip.none, children: [
              Positioned(
                left: widget.inset + p * w - (pw - w) / 2,
                top: widget.inset + (h - ph) / 2,
                width: pw,
                height: ph,
                child: LPill(radius: widget.radius - widget.inset, lift: lift),
              ),
              Positioned.fill(
                left: widget.inset,
                right: widget.inset,
                child: Row(children: [
                  for (var i = 0; i < n; i++)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _tap(i),
                        child: Center(child: widget.item(context, i, (1 - (p - i).abs()).clamp(0.0, 1.0))),
                      ),
                    ),
                ]),
              ),
            ]);
          },
        ),
      );
    });
    final sized = SizedBox(height: widget.height, child: bar);
    return widget.glass ? LGlass(radius: widget.radius, blurred: widget.blurred, child: sized) : sized;
  }
}

/// Glass segmented control ("For you / Discover / New", "YTM / TIDAL").
Widget lgSegmented(BuildContext context, List<String> labels, int index, ValueChanged<int> onChanged, {double height = 40}) {
  final cs = context.cs;
  return LGlassTabs(
    count: labels.length,
    index: index,
    onChanged: onChanged,
    height: height,
    radius: height / 2,
    item: (context, i, sel) => Text(labels[i],
        maxLines: 1,
        style: xpT(12.5, w: sel > .5 ? FontWeight.w700 : FontWeight.w600, c: Color.lerp(cs.onSurfaceVariant, cs.onSurface, sel))),
  );
}

/// Round glass button with a squishy press.
class LGlassButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final Color? color;
  final String? tip;
  final double? iconSize;
  const LGlassButton(this.icon, {super.key, this.onTap, this.size = 42, this.color, this.tip, this.iconSize});
  @override
  Widget build(BuildContext context) {
    final b = XpPress(
      onTap: onTap,
      child: LGlass(
        circle: true,
        width: size,
        height: size,
        shadow: false,
        child: Center(
          child: AnimatedSwitcher(
            duration: lgDur(260),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
            child: Icon(icon, key: ValueKey(icon), size: iconSize ?? size * .48, color: color ?? context.cs.onSurface),
          ),
        ),
      ),
    );
    return tip == null ? Semantics(button: true, child: b) : Tooltip(message: tip!, child: b);
  }
}

/// Glass pill with an icon and a label (Lyrics / Sound / Queue, Follow, filters).
class LGlassPill extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback? onTap;
  final bool on;
  final double height;
  final Color? color;
  const LGlassPill({super.key, this.icon, required this.label, this.onTap, this.on = false, this.height = 38, this.color});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final fg = color ?? cs.onSurface;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 15),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 17, color: fg), const SizedBox(width: 7)],
        Text(label, style: xpT(12.5, w: on ? FontWeight.w700 : FontWeight.w600, c: fg)),
      ]),
    );
    return XpPress(
      onTap: onTap,
      child: AnimatedSwitcher(
        duration: lgDur(240),
        child: on
            ? SizedBox(key: const ValueKey('on'), height: height, child: Stack(children: [
                Positioned.fill(child: LPill(radius: height / 2)),
                Center(widthFactor: 1, child: content),
              ]))
            : LGlass(key: const ValueKey('off'), radius: height / 2, height: height, shadow: false, child: Center(widthFactor: 1, child: content)),
      ),
    );
  }
}

/// Orange play button with a soft glow; morphs play ↔ pause.
class LPlayCircle extends StatelessWidget {
  final bool playing;
  final VoidCallback onTap;
  final double size;
  const LPlayCircle({super.key, required this.onTap, this.playing = false, this.size = 56});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return XpPress(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle, boxShadow: [
          BoxShadow(color: cs.primary.withOpacity(.45), blurRadius: 22, offset: const Offset(0, 8)),
        ]),
        child: Center(
          child: AnimatedSwitcher(
            duration: lgDur(260),
            transitionBuilder: (c, a) => RotationTransition(turns: Tween(begin: .75, end: 1.0).animate(a), child: ScaleTransition(scale: a, child: c)),
            child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, key: ValueKey(playing), size: size * .46, color: cs.onPrimary),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════ Ambient glow ═══════════════════════════════

Color _lgVivid(Color c, double light) {
  final h = HSLColor.fromColor(c);
  return h.withSaturation(max(h.saturation, .45).clamp(0.0, .9).toDouble()).withLightness(light).toColor();
}

/// Soft glow of the cover's colours at the top of a screen. Fades to the new
/// colour when the song changes and drifts slowly.
class LAmbient extends StatefulWidget {
  final double height;
  final TrackItem? track; // null = whatever is playing
  final Color? color;
  final double strength;
  const LAmbient({super.key, this.height = 420, this.track, this.color, this.strength = 1});
  @override
  State<LAmbient> createState() => _LAmbientState();
}

class _LAmbientState extends State<LAmbient> with SingleTickerProviderStateMixin {
  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(seconds: 16));
  Color? _c;
  String? _for;

  @override
  void initState() {
    super.initState();
    xpNowPlaying.addListener(_resolve);
    _resolve();
  }

  @override
  void didUpdateWidget(LAmbient old) {
    super.didUpdateWidget(old);
    if (old.track?.id != widget.track?.id || old.color != widget.color) _resolve();
  }

  void _resolve() {
    if (widget.color != null) {
      if (_c != widget.color) setState(() => _c = widget.color);
      return;
    }
    final t = widget.track ?? audioHandler.currentTrack;
    if (t == null || t.id == _for) return;
    _for = t.id;
    final now = spArtColorNow(t);
    if (now != null) {
      setState(() => _c = now);
      return;
    }
    spArtColor(t).then((c) {
      if (mounted && c != null && _for == t.id) setState(() => _c = c);
    });
  }

  @override
  void dispose() {
    xpNowPlaying.removeListener(_resolve);
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = _lgLight(context);
    final base = _c ?? const Color(0xFF3B5A9A);
    final hsl = HSLColor.fromColor(base);
    final second = hsl.withHue((hsl.hue + 38) % 360).toColor();
    final k = widget.strength * (light ? .35 : 1);
    return IgnorePointer(
      child: RepaintBoundary(child: SizedBox(
        height: widget.height,
        child: TweenAnimationBuilder<Color?>(
          tween: ColorTween(end: base),
          duration: lgDur(1100),
          curve: Curves.easeInOut,
          builder: (context, c1, _) => TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: second),
            duration: lgDur(1400),
            builder: (context, c2, _) => AnimatedBuilder(
              animation: _drift,
              builder: (context, _) {
                final d = Curves.easeInOut.transform(_drift.value);
                final a = _lgVivid(c1 ?? base, .40);
                final b = _lgVivid(c2 ?? second, .26);
                return Stack(fit: StackFit.expand, children: [
                  DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(
                    center: Alignment(-.55 + d * .5, -1.15),
                    radius: 1.25,
                    colors: [a.withOpacity(.85 * k), a.withOpacity(.32 * k), a.withOpacity(0)],
                    stops: const [0, .45, 1],
                  ))),
                  DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(
                    center: Alignment(.85 - d * .4, -.75),
                    radius: 1.0,
                    colors: [b.withOpacity(.55 * k), b.withOpacity(0)],
                  ))),
                ]);
              },
            ),
          ),
        ),
      )),
    );
  }
}

// ═══════════════════════════════ Motion ═══════════════════════════════

/// Rises in: fades up and settles, one after another by [index].
class LRise extends StatefulWidget {
  final int index;
  final Widget child;
  const LRise({super.key, this.index = 0, required this.child});
  @override
  State<LRise> createState() => _LRiseState();
}

class _LRiseState extends State<LRise> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: lgDur(520), value: lgMotion == 0 ? 1 : 0);
  @override
  void initState() {
    super.initState();
    if (lgMotion > 0) {
      Future.delayed(Duration(milliseconds: 40 * min(widget.index, 10)), () {
        if (mounted) _c.forward();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final v = Curves.easeOutCubic.transform(_c.value);
          final s = Curves.easeOutBack.transform(_c.value);
          return Opacity(
            opacity: v,
            child: Transform.translate(offset: Offset(0, 22 * (1 - s)), child: Transform.scale(scale: .96 + .04 * s, child: child)),
          );
        },
        child: widget.child,
      );
}

/// Cover that breathes gently while playing and sinks back on pause.
class LBreath extends StatefulWidget {
  final Widget child;
  const LBreath({super.key, required this.child});
  @override
  State<LBreath> createState() => _LBreathState();
}

class _LBreathState extends State<LBreath> with TickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  late final AnimationController _size = AnimationController.unbounded(vsync: this, value: audioHandler.player.playing ? 1 : .9);
  StreamSubscription<bool>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = audioHandler.player.playingStream.listen(_set);
    _set(audioHandler.player.playing);
  }

  void _set(bool playing) {
    if (!mounted) return;
    return;
    final to = playing ? 1.0 : .88;
    if (lgMotion == 0) {
      _size.value = to;
    } else {
      _size.animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 260, damping: 16), _size.value, to, 0));
    }
    if (playing && lgFull) {
      _beat.repeat(reverse: true);
    } else {
      _beat.animateTo(0, duration: const Duration(milliseconds: 300));
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _beat.dispose();
    _size.dispose();
    super.dispose();
  }

  // The cover stays still (no pulse, no zoom on pause).
  @override
  Widget build(BuildContext context) => widget.child;

  Widget buildAnimated(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_beat, _size]),
        builder: (context, child) =>
            Transform.scale(scale: _size.value * (1 + .014 * Curves.easeInOut.transform(_beat.value)), child: child),
        child: RepaintBoundary(child: widget.child),
      );
}

/// A diagonal shine that sweeps across [child] whenever [trigger] changes.
class LShine extends StatefulWidget {
  final Object? trigger;
  final double radius;
  final Widget child;
  const LShine({super.key, this.trigger, this.radius = 20, required this.child});
  @override
  State<LShine> createState() => _LShineState();
}

class _LShineState extends State<LShine> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 750), value: 1);
  @override
  void didUpdateWidget(LShine old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger && lgMotion > 0) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius),
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  if (_c.value >= 1) return const SizedBox.shrink();
                  final x = -1.6 + 3.2 * Curves.easeInOut.transform(_c.value);
                  return DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                    begin: Alignment(x - .6, -1),
                    end: Alignment(x + .6, 1),
                    colors: [Colors.white.withOpacity(0), Colors.white.withOpacity(.45), Colors.white.withOpacity(0)],
                  )));
                },
              ),
            ),
          ),
        ),
      ]);
}

/// Pulses a ring out of [child] once when it appears (top-result play button).
class LPulseOnce extends StatefulWidget {
  final Widget child;
  final double size;
  const LPulseOnce({super.key, required this.child, this.size = 50});
  @override
  State<LPulseOnce> createState() => _LPulseOnceState();
}

class _LPulseOnceState extends State<LPulseOnce> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  @override
  void initState() {
    super.initState();
    if (lgMotion > 0) Future.delayed(const Duration(milliseconds: 350), () {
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
    final cs = context.cs;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
        AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final v = Curves.easeOutCubic.transform(_c.value);
            if (_c.value == 0 || _c.value == 1) return const SizedBox.shrink();
            return Container(
              width: widget.size * (1 + v * .8),
              height: widget.size * (1 + v * .8),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: cs.primary.withOpacity(.7 * (1 - v)), width: 3)),
            );
          },
        ),
        widget.child,
      ]),
    );
  }
}

/// Page route: the new page grows in from slightly smaller with a fade, the
/// old one eases back.
Route<T> lgRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: lgDur(480),
      reverseTransitionDuration: lgDur(340),
      pageBuilder: (_, __, ___) => XpThemed(child: page),
      transitionsBuilder: (_, a, b, child) {
        final c = CurvedAnimation(parent: a, curve: Curves.easeOutQuint, reverseCurve: Curves.easeInCubic);
        final back = CurvedAnimation(parent: b, curve: Curves.easeOutCubic);
        return AnimatedBuilder(
          animation: back,
          builder: (context, ch) => Transform.scale(scale: 1 - back.value * .05, child: Opacity(opacity: 1 - back.value * .4, child: ch)),
          child: FadeTransition(
            opacity: c,
            child: ScaleTransition(
              scale: Tween(begin: .92, end: 1.0).animate(c),
              child: SlideTransition(position: Tween(begin: const Offset(0, .03), end: Offset.zero).animate(c), child: child),
            ),
          ),
        );
      },
    );

// ═══════════════════════════════ Shared pieces ═══════════════════════════════

/// Avatar with your first initial (opens Settings).
Widget lgAvatar(BuildContext context, {double size = 34}) {
  final cs = context.cs;
  return XpPress(
    onTap: () => Navigator.of(context).push(xpRoute(const XpSettingsPage())),
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle, boxShadow: [
        BoxShadow(color: cs.primary.withOpacity(.35), blurRadius: 12),
      ]),
      alignment: Alignment.center,
      child: Text(spFirstName().characters.first.toUpperCase(), style: xpT(size * .42, w: FontWeight.w800, c: cs.onPrimary)),
    ),
  );
}

/// Section title over a row or list.
Widget lgSection(BuildContext context, String title, {String? action, VoidCallback? onAction}) {
  final cs = context.cs;
  return Padding(
    padding: const EdgeInsets.fromLTRB(18, 24, 16, 10),
    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(20, w: FontWeight.w800, ls: -.5, h: 1.05))),
      if (action != null)
        GestureDetector(onTap: onAction, child: Text(action, style: xpT(12.5, w: FontWeight.w600, c: cs.onSurfaceVariant))),
    ]),
  );
}

/// Quick tile (cover + title) for the 2-column grid at the top of Home.
Widget lgQuickTile(BuildContext context, Widget art, String title, VoidCallback onTap, {VoidCallback? onLongPress, bool playing = false}) {
  final cs = context.cs;
  return XpPress(
    amount: .4,
    onTap: onTap,
    onLongPress: onLongPress,
    child: Container(
      height: 56,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white.withOpacity(_lgLight(context) ? .6 : .08), borderRadius: BorderRadius.circular(8)),
      child: Row(children: [
        SizedBox(width: 56, height: 56, child: art),
        const SizedBox(width: 10),
        Expanded(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: xpT(12.5, w: FontWeight.w700, h: 1.15, c: playing ? cs.primary : cs.onSurface))),
        if (playing) Padding(padding: const EdgeInsets.only(right: 8), child: SizedBox(width: 16, height: 16, child: XpEqBars(color: cs.primary))),
        const SizedBox(width: 6),
      ]),
    ),
  );
}

const _lgGenres = <(String, Color, IconData)>[
  ('Pop', Color(0xFFE13300), Icons.star_rounded),
  ('Hip-Hop', Color(0xFFBA5D07), Icons.mic_rounded),
  ('Rock', Color(0xFFE91429), Icons.bolt_rounded),
  ('Indie', Color(0xFF608108), Icons.album_rounded),
  ('Chill', Color(0xFF477D95), Icons.spa_rounded),
  ('R&B', Color(0xFFDC148C), Icons.favorite_rounded),
  ('Electronic', Color(0xFF7358FF), Icons.graphic_eq_rounded),
  ('Workout', Color(0xFF1E8A5A), Icons.fitness_center_rounded),
  ('Metal', Color(0xFF555555), Icons.local_fire_department_rounded),
  ('Latin', Color(0xFFE8115B), Icons.celebration_rounded),
  ('Focus', Color(0xFF503750), Icons.center_focus_strong_rounded),
  ('Sleep', Color(0xFF1E3264), Icons.bedtime_rounded),
  ('Party', Color(0xFFAF2896), Icons.nightlife_rounded),
  ('Throwback', Color(0xFF8D67AB), Icons.history_rounded),
];

/// Colourful genre tiles with a tilted glass badge.
Widget lgGenreGrid(BuildContext context, void Function(String genre) onTap) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GridView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, mainAxisExtent: 92),
        itemCount: _lgGenres.length,
        itemBuilder: (context, i) {
          final g = _lgGenres[i];
          return LRise(
            index: i,
            child: XpPress(
              amount: .4,
              onTap: () => onTap(g.$1),
              child: Container(
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: g.$2, borderRadius: BorderRadius.circular(10)),
                child: Stack(children: [
                  Positioned(left: 12, top: 11, right: 60, child: Text(g.$1, style: xpT(15.5, w: FontWeight.w800, c: Colors.white))),
                  Positioned(
                    right: -10,
                    bottom: -8,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: lgMotion == 0 ? .38 : 0, end: .38),
                      duration: lgDur(700 + i * 40),
                      curve: Curves.easeOutBack,
                      builder: (context, a, child) => Transform.rotate(angle: a, child: child),
                      child: LGlass(
                        radius: 12,
                        width: 62,
                        height: 62,
                        shadow: false,
                        tint: Colors.black.withOpacity(.12),
                        child: Icon(g.$3, color: Colors.white, size: 28),
                      ),
                    ),
                  ),
                ]),
              ),
            ),
          );
        },
      ),
    );

/// Mini row of the now-playing song for inside glass (lyrics, queue).
Widget lgNowCard(BuildContext context, TrackItem t, {String? label, Widget? trailing}) {
  final cs = context.cs;
  return LGlass(
    radius: 20,
    padding: const EdgeInsets.all(10),
    child: Row(children: [
      ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 48, height: 48, child: xpTrackArt(t))),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (label != null) Text(label, style: xpT(10.5, w: FontWeight.w700, ls: .8, c: cs.primary)),
        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(14.5, w: FontWeight.w700)),
        Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(12, w: FontWeight.w500, c: cs.onSurfaceVariant)),
      ])),
      if (trailing != null) trailing,
    ]),
  );
}

/// Glass play / pause that follows the player.
Widget lgPlayPause(BuildContext context, {double size = 44}) => StreamBuilder<PlayerState>(
      stream: audioHandler.player.playerStateStream,
      initialData: audioHandler.player.playerState,
      builder: (context, p) {
        final playing = p.data?.playing == true;
        return LGlassButton(playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: size, onTap: () => playing ? audioHandler.pause() : audioHandler.play());
      },
    );

// ═══════════════════════════════ Shell bar + mini player ═══════════════════════════════

/// Floating glass tab bar with a liquid sliding pill (tap or drag).
class LNavBar extends StatelessWidget {
  final int current;
  final ValueChanged<int> onSelect;
  const LNavBar({super.key, required this.current, required this.onSelect});
  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.search_rounded, Icons.search_rounded, 'Search'),
    (Icons.library_music_outlined, Icons.library_music_rounded, 'Library'),
  ];
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Padding(
      padding: EdgeInsets.fromLTRB(14, 6, 14, 10 + MediaQuery.of(context).padding.bottom),
      child: LGlassTabs(
        count: 3,
        index: current,
        height: 62,
        radius: 31,
        inset: 5,
        blurred: true,
        onChanged: onSelect,
        item: (context, i, sel) {
          final c = Color.lerp(cs.onSurfaceVariant, cs.onSurface, sel)!;
          return Column(mainAxisSize: MainAxisSize.min, children: [
            Transform.scale(scale: 1 + sel * .08, child: Icon(sel > .5 ? _items[i].$2 : _items[i].$1, size: 23, color: c)),
            const SizedBox(height: 2),
            Text(_items[i].$3, style: xpT(10.5, w: sel > .5 ? FontWeight.w700 : FontWeight.w600, c: c)),
          ]);
        },
      ),
    );
  }
}

/// Glass mini player: swipe sideways to skip, up (or tap) to open.
class LMiniPlayer extends StatefulWidget {
  final double bottomGap;
  const LMiniPlayer({super.key, this.bottomGap = 6});
  @override
  State<LMiniPlayer> createState() => _LMiniPlayerState();
}

class _LMiniPlayerState extends State<LMiniPlayer> with SingleTickerProviderStateMixin {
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
        return Padding(
          padding: EdgeInsets.fromLTRB(14, 0, 14, widget.bottomGap),
          child: GestureDetector(
            onHorizontalDragUpdate: (d) => _dx.value += d.delta.dx,
            onHorizontalDragEnd: (d) => _end(d.primaryVelocity ?? 0),
            onVerticalDragEnd: (d) {
              if ((d.primaryVelocity ?? 0) < -300) openPlayer(context);
            },
            onTap: () => openPlayer(context),
            child: LGlass(
              radius: 20,
              height: 58,
              blurred: true,
              child: Stack(children: [
                AnimatedBuilder(
                  animation: _dx,
                  builder: (context, child) => Transform.translate(
                      offset: Offset(_dx.value * .6, 0),
                      child: Opacity(opacity: (1 - _dx.value.abs() / 260).clamp(.3, 1.0), child: child)),
                  child: Row(children: [
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: lgDur(380),
                      transitionBuilder: (c, a) => HeroMode(enabled: c.key == ValueKey(t.id), child: ScaleTransition(scale: Tween(begin: .6, end: 1.0).animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)), child: FadeTransition(opacity: a, child: c))),
                      child: Hero(key: ValueKey(t.id), tag: 'lg-now-art', child: ClipRRect(borderRadius: BorderRadius.circular(10),
                          child: SizedBox(width: 42, height: 42, child: xpTrackArt(t)))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AnimatedSwitcher(
                        duration: lgDur(320),
                        layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
                        transitionBuilder: (c, a) => FadeTransition(opacity: a,
                            child: SlideTransition(position: Tween(begin: const Offset(0, .35), end: Offset.zero).animate(a), child: c)),
                        child: Column(key: ValueKey(t.id), mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(13.5, w: FontWeight.w700)),
                          Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(11.5, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                        ]),
                      ),
                    ),
                    LSaveButton(track: t, size: 40, glass: false),
                    StreamBuilder<bool>(
                      stream: audioHandler.player.playingStream,
                      initialData: audioHandler.player.playing,
                      builder: (context, p) => XpPress(
                        onTap: () => p.data == true ? audioHandler.pause() : audioHandler.play(),
                        child: Padding(
                          padding: const EdgeInsets.all(9),
                          child: AnimatedSwitcher(
                            duration: lgDur(240),
                            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                            child: Icon(p.data == true ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                key: ValueKey(p.data == true), size: 25, color: cs.onSurface),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ]),
                ),
                Positioned(
                  left: 18,
                  right: 18,
                  bottom: 0,
                  child: StreamBuilder<Duration>(
                    stream: audioHandler.player.positionStream,
                    builder: (context, s) {
                      final pos = s.data ?? Duration.zero;
                      final dur = audioHandler.player.duration ?? Duration(seconds: max(1, t.durationSeconds));
                      final v = (pos.inMilliseconds / max(1, dur.inMilliseconds)).clamp(0.0, 1.0);
                      return Align(alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: v,
                          child: Container(height: 2, decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(1)))));
                    },
                  ),
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════ Glass seek ═══════════════════════════════

/// Seek bar with a glass capsule handle that grows while you drag.
class LSeek extends StatefulWidget {
  final TrackItem track;
  const LSeek({super.key, required this.track});
  @override
  State<LSeek> createState() => _LSeekState();
}

class _LSeekState extends State<LSeek> {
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
        final dragging = _drag != null;
        return Column(children: [
          LayoutBuilder(builder: (context, k) {
            final w = k.maxWidth;
            double at(Offset p) => (p.dx / w).clamp(0.0, 1.0);
            final tw = dragging ? 40.0 : 30.0;
            final th = dragging ? 26.0 : 20.0;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (d) {
                HapticFeedback.selectionClick();
                setState(() => _drag = at(d.localPosition));
              },
              onHorizontalDragUpdate: (d) => setState(() => _drag = at(d.localPosition)),
              onHorizontalDragEnd: (_) {
                final to = _drag;
                if (to != null) audioHandler.seek(Duration(milliseconds: (to * total).round()));
                setState(() => _drag = null);
              },
              onTapUp: (d) => audioHandler.seek(Duration(milliseconds: (at(d.localPosition) * total).round())),
              child: SizedBox(
                height: 30,
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
                  AnimatedContainer(duration: lgDur(180), height: dragging ? 6 : 4,
                      decoration: BoxDecoration(color: fg.withOpacity(.20), borderRadius: BorderRadius.circular(3))),
                  AnimatedContainer(duration: lgDur(180), width: max(0.0, v * w), height: dragging ? 6 : 4,
                      decoration: BoxDecoration(color: fg, borderRadius: BorderRadius.circular(3))),
                  AnimatedPositioned(
                    duration: lgDur(dragging ? 0 : 180),
                    left: (v * w - tw / 2).clamp(-6.0, w - tw + 6),
                    top: (30 - th) / 2,
                    child: AnimatedContainer(
                      duration: lgDur(200),
                      curve: Curves.easeOutBack,
                      width: tw,
                      height: th,
                      child: LGlass(radius: th / 2, child: const SizedBox.expand()),
                    ),
                  ),
                ]),
              ),
            );
          }),
          const SizedBox(height: 2),
          Row(children: [
            Text(_f(shown), style: xpT(11.5, w: FontWeight.w500, c: fg.withOpacity(.65))),
            const Spacer(),
            Text('-${_f(dur - shown < Duration.zero ? Duration.zero : dur - shown)}', style: xpT(11.5, w: FontWeight.w500, c: fg.withOpacity(.65))),
          ]),
        ]);
      },
    );
  }
}

// ═══════════════════════════════ Player ═══════════════════════════════

/// The Graphite + Ambient player: centred cover that breathes, glass controls.
class LPlayerBody extends StatefulWidget {
  final TrackItem track;
  const LPlayerBody({super.key, required this.track});
  @override
  State<LPlayerBody> createState() => _LPlayerBodyState();
}

class _LPlayerBodyState extends State<LPlayerBody> {
  int _dir = 1;

  void _skip(int dir) {
    _dir = dir;
    HapticFeedback.lightImpact();
    dir > 0 ? audioHandler.skipToNext() : audioHandler.skipToPrevious();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.track;
    final cs = context.cs;
    final from = t.album.isEmpty || t.album == 'Unknown Album' ? (t.isTidal ? 'TIDAL' : t.isYouTube ? 'YouTube Music' : 'This phone') : t.album;
    return LayoutBuilder(builder: (context, bounds) {
      final compact = bounds.maxHeight < 680;
      final inset = bounds.maxWidth < 370 ? 18.0 : 22.0;
      return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: Padding(
        padding: EdgeInsets.fromLTRB(inset, 4, inset, compact ? 8 : 14),
        child: Column(children: [
          Row(children: [
            LGlassButton(Icons.keyboard_arrow_down_rounded, size: 42, iconSize: 26, tip: 'Close', onTap: () => Navigator.maybePop(context)),
            Expanded(child: Column(children: [
              Text('PLAYING FROM', style: xpT(10, w: FontWeight.w600, ls: 1.1, c: cs.onSurfaceVariant)),
              Text(from, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: xpT(13, w: FontWeight.w700)),
            ])),
            LGlassButton(Icons.more_horiz_rounded, size: 42, tip: 'More', onTap: () => _xpMoreSheet(context, t)),
          ]),
          Expanded(child: LayoutBuilder(builder: (context, box) {
            final side = max(0.0, min(box.maxWidth, box.maxHeight - (compact ? 16 : 32)));
            return Center(
              child: GestureDetector(
                onDoubleTap: () {
                  HapticFeedback.mediumImpact();
                  appState.toggleLike(t.id);
                },
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -300) _skip(1);
                  if (v > 300) _skip(-1);
                },
                child: SizedBox(
                  width: side,
                  height: side,
                  child: AnimatedSwitcher(
                    duration: lgDur(460),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (c, a) {
                      final incoming = c.key == ValueKey(t.id);
                      final dx = (incoming ? 1 : -1) * _dir * .35;
                      return HeroMode(enabled: incoming, child: FadeTransition(opacity: a, child: SlideTransition(
                        position: Tween(begin: Offset(incoming ? dx : -dx, 0), end: Offset.zero).animate(a),
                        child: ScaleTransition(scale: Tween(begin: .9, end: 1.0).animate(a), child: c))));
                    },
                    child: KeyedSubtree(
                      key: ValueKey(t.id),
                      child: LBreath(
                        child: Hero(
                          tag: 'lg-now-art',
                          child: Container(
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: [
                              BoxShadow(color: Colors.black.withOpacity(.5), blurRadius: 44, offset: const Offset(0, 22)),
                            ]),
                            child: ClipRRect(borderRadius: BorderRadius.circular(12),
                                child: SizedBox.expand(child: FittedBox(fit: BoxFit.cover, clipBehavior: Clip.hardEdge,
                                    child: SizedBox(width: 600, height: 600, child: xpTrackArt(t, hiRes: true))))),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          })),
          Row(children: [
            Expanded(child: AnimatedSwitcher(
              duration: lgDur(360),
              layoutBuilder: (cur, prev) => Stack(alignment: Alignment.centerLeft, children: [...prev, if (cur != null) cur]),
              transitionBuilder: (c, a) => FadeTransition(opacity: a,
                  child: SlideTransition(position: Tween(begin: const Offset(0, .25), end: Offset.zero).animate(a), child: c)),
              child: Column(key: ValueKey(t.id), crossAxisAlignment: CrossAxisAlignment.start, children: [
                GestureDetector(onTap: () => goToAlbum(context, t),
                    child: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(compact ? 20 : 22, w: FontWeight.w800, ls: -.4))),
                GestureDetector(onTap: () => goToArtist(context, t),
                    child: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(15, w: FontWeight.w500, c: cs.onSurfaceVariant))),
              ]),
            )),
            const SizedBox(width: 10),
            LSaveButton(track: t, size: 44),
          ]),
          SizedBox(height: compact ? 8 : 14),
          LSeek(track: t),
          if (t.isTidal && appState.b('revived_show_quality', true))
            ValueListenableBuilder<Map<String, dynamic>?>(
              valueListenable: audioHandler.streamDetails,
              builder: (context, data, _) => GestureDetector(
                onTap: () => showRevivedQuality(context, track: t),
                child: Padding(padding: const EdgeInsets.only(top: 2), child: Text(
                  _streamLabel(data?['trackId'] == t.id ? data : null).toUpperCase(),
                  style: xpT(9.5, w: FontWeight.w700, ls: 1, c: cs.primary.withOpacity(.9)))),
              ),
            ),
          SizedBox(height: compact ? 6 : 12),
          StreamBuilder<PlaybackState>(
            stream: audioHandler.playbackState,
            initialData: audioHandler.playbackState.value,
            builder: (context, snap) {
              final shuffled = snap.data?.shuffleMode == AudioServiceShuffleMode.all;
              final repeat = snap.data?.repeatMode ?? AudioServiceRepeatMode.none;
              return Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                LGlassButton(Icons.shuffle_rounded, size: 44, color: shuffled ? cs.primary : null, tip: 'Shuffle',
                    onTap: () => audioHandler.setShuffleMode(shuffled ? AudioServiceShuffleMode.none : AudioServiceShuffleMode.all)),
                XpPress(onTap: () => _skip(-1), child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.skip_previous_rounded, size: 38, color: cs.onSurface))),
                StreamBuilder<PlayerState>(
                  stream: audioHandler.player.playerStateStream,
                  initialData: audioHandler.player.playerState,
                  builder: (context, p) {
                    final playing = p.data?.playing == true;
                    final loading = p.data?.processingState == ProcessingState.loading || p.data?.processingState == ProcessingState.buffering;
                    final size = compact ? 66.0 : 76.0;
                    return XpPress(
                      onTap: () => playing ? audioHandler.pause() : audioHandler.play(),
                      child: LGlass(
                        circle: true,
                        width: size,
                        height: size,
                        child: Center(child: loading && playing
                            ? SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: cs.onSurface))
                            : AnimatedSwitcher(
                                duration: lgDur(280),
                                transitionBuilder: (c, a) => RotationTransition(turns: Tween(begin: .8, end: 1.0).animate(a), child: ScaleTransition(scale: a, child: c)),
                                child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, key: ValueKey(playing), size: size * .46, color: cs.onSurface))),
                      ),
                    );
                  },
                ),
                XpPress(onTap: () => _skip(1), child: Padding(padding: const EdgeInsets.all(6), child: Icon(Icons.skip_next_rounded, size: 38, color: cs.onSurface))),
                LGlassButton(repeat == AudioServiceRepeatMode.one ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                    size: 44, color: repeat != AudioServiceRepeatMode.none ? cs.primary : null, tip: 'Repeat',
                    onTap: () => audioHandler.setRepeatMode(switch (repeat) {
                          AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
                          AudioServiceRepeatMode.all => AudioServiceRepeatMode.one,
                          _ => AudioServiceRepeatMode.none,
                        })),
              ]);
            },
          ),
          SizedBox(height: compact ? 10 : 18),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            LGlassPill(icon: Icons.lyrics_outlined, label: 'Lyrics', onTap: () => Navigator.of(context).push(lgRoute(XpLyricsPage(track: t)))),
            const SizedBox(width: 8),
            LGlassPill(icon: Icons.graphic_eq_rounded, label: 'Sound', onTap: () => showXpToolsSheet(context)),
            const SizedBox(width: 8),
            LGlassPill(icon: Icons.queue_music_rounded, label: 'Queue', onTap: () => Navigator.of(context).push(lgRoute(const LQueuePage()))),
          ]),
        ]),
      )));
    });
  }
}

// ═══════════════════════════════ Queue ═══════════════════════════════

class LQueuePage extends StatelessWidget {
  const LQueuePage({super.key});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final top = MediaQuery.of(context).padding.top;
    return Scaffold(
      backgroundColor: kLgBase,
      body: Stack(children: [
        const LAmbient(height: 340),
        ListenableBuilder(
          listenable: Listenable.merge([audioHandler.currentIndex, audioHandler.upNextRevision, audioHandler.libraryRevision]),
          builder: (context, _) {
            final cur = audioHandler.currentTrack;
            final queued = audioHandler.upNext;
            final all = audioHandler.tracks;
            final at = audioHandler.index;
            final later = [for (var i = at + 1; i < all.length && i < at + 100; i++) i];
            Widget row(TrackItem t, {Widget? trailing, VoidCallback? onTap, Key? key}) => XpPress(
                  key: key,
                  amount: .3,
                  onTap: onTap,
                  child: Container(
                    color: Colors.transparent,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                    child: Row(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(6), child: SizedBox(width: 46, height: 46, child: xpTrackArt(t))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(14.5, w: FontWeight.w600)),
                        Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: xpT(12, w: FontWeight.w500, c: cs.onSurfaceVariant)),
                      ])),
                      if (trailing != null) trailing,
                    ]),
                  ),
                );
            return CustomScrollView(slivers: [
              SliverToBoxAdapter(child: Padding(
                padding: EdgeInsets.fromLTRB(16, top + 8, 16, 8),
                child: Row(children: [
                  LGlassButton(Icons.keyboard_arrow_down_rounded, size: 42, iconSize: 26, onTap: () => Navigator.maybePop(context)),
                  Expanded(child: Text('Up next', textAlign: TextAlign.center, style: xpT(15, w: FontWeight.w700))),
                  StreamBuilder<PlaybackState>(
                    stream: audioHandler.playbackState,
                    initialData: audioHandler.playbackState.value,
                    builder: (context, s) {
                      final on = s.data?.shuffleMode == AudioServiceShuffleMode.all;
                      return LGlassButton(Icons.shuffle_rounded, size: 42, color: on ? cs.primary : null,
                          onTap: () => audioHandler.setShuffleMode(on ? AudioServiceShuffleMode.none : AudioServiceShuffleMode.all));
                    },
                  ),
                ]),
              )),
              if (cur != null)
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                    child: LRise(child: lgNowCard(context, cur, label: 'NOW PLAYING', trailing: lgPlayPause(context))))),
              if (queued.isNotEmpty) ...[
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 16, 12, 4), child: Row(children: [
                  Expanded(child: Text('Next in queue', style: xpT(13, w: FontWeight.w700, c: cs.onSurfaceVariant))),
                  GestureDetector(onTap: audioHandler.clearQueue, child: Text('Clear', style: xpT(13, w: FontWeight.w700, c: cs.primary))),
                ]))),
                SliverReorderableList(
                  itemCount: queued.length,
                  onReorder: (a, b) {
                    HapticFeedback.selectionClick();
                    audioHandler.moveInQueue(a, b > a ? b - 1 : b);
                  },
                  proxyDecorator: (child, i, a) => AnimatedBuilder(
                    animation: a,
                    builder: (context, c) => Transform.scale(scale: 1 + .04 * a.value, child: Material(
                      color: Colors.transparent,
                      elevation: 0,
                      child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), color: Colors.white.withOpacity(.08 * a.value),
                          boxShadow: [BoxShadow(color: Colors.black.withOpacity(.4 * a.value), blurRadius: 24, offset: const Offset(0, 10))]), child: c))),
                    child: child,
                  ),
                  itemBuilder: (context, q) => Dismissible(
                    key: ValueKey('lq${queued[q].id}_$q'),
                    direction: DismissDirection.endToStart,
                    background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 24),
                        child: Icon(Icons.delete_outline_rounded, color: cs.error)),
                    onDismissed: (_) => audioHandler.removeFromQueue(q),
                    child: row(queued[q], trailing: ReorderableDragStartListener(index: q,
                        child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.drag_handle_rounded, color: cs.onSurfaceVariant)))),
                  ),
                ),
              ],
              if (later.isNotEmpty)
                SliverToBoxAdapter(child: Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                    child: Text(cur == null || cur.album.isEmpty ? 'Later' : 'Next from ${cur.album}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: xpT(13, w: FontWeight.w700, c: cs.onSurfaceVariant)))),
              SliverList.builder(
                itemCount: later.length,
                itemBuilder: (context, k) => LRise(index: k, child: row(all[later[k]], onTap: () => audioHandler.playIndex(later[k]),
                    trailing: IconButton(icon: Icon(Icons.more_vert_rounded, color: cs.onSurfaceVariant, size: 20),
                        onPressed: () => showXpTrackMenu(context, all[later[k]])))),
              ),
              SliverToBoxAdapter(child: SizedBox(height: 40 + MediaQuery.of(context).padding.bottom)),
            ]);
          },
        ),
      ]),
    );
  }
}

// ═══════════════════════════════ Artist hero ═══════════════════════════════

/// Full-width photo that parallaxes and blurs as you scroll, a huge name, a
/// glass Follow button and the orange play button.
class LArtistHero extends StatelessWidget {
  final ScrollController controller;
  final String? image;
  final String name;
  final String? sub;
  final bool? following; // null = no follow button
  final VoidCallback? onFollow;
  final VoidCallback? onShare;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  const LArtistHero({super.key, required this.controller, required this.image, required this.name, this.sub,
      this.following, this.onFollow, this.onShare, required this.onPlay, required this.onShuffle});

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final w = MediaQuery.of(context).size.width;
    final h = min(w * 1.0, 420.0);
    final size = name.length <= 10 ? 52.0 : name.length <= 18 ? 42.0 : 34.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: h,
        child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
          AnimatedBuilder(
            animation: controller,
            builder: (context, child) {
              final off = controller.hasClients ? controller.offset : 0.0;
              final up = max(0.0, off);
              final pull = min(0.0, off);
              return Opacity(opacity: (1 - up / (h * 1.3)).clamp(0.0, 1.0),
                  child: Transform.translate(offset: Offset(0, up * .5 + pull), child: Transform.scale(scale: 1 + (-pull / h) * 1.2, alignment: Alignment.bottomCenter, child: child)));
            },
            child: RepaintBoundary(child: SizedBox(height: h, width: w, child: xpUrlArt(xpHiRes(image), icon: Icons.person_rounded))),
          ),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
              colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000), kLgBase], stops: [0, .25, .5, 1]))),
          Positioned(
            left: 16,
            right: 16,
            bottom: 4,
            child: LRise(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: xpT(size, w: FontWeight.w900, ls: -size * .04, h: .95, c: Colors.white).copyWith(shadows: const [Shadow(color: Colors.black45, blurRadius: 24)])),
              if ((sub ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(sub!, style: xpT(13, w: FontWeight.w500, c: Colors.white70))),
            ])),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Row(children: [
          if (following != null)
            LShine(trigger: following, radius: 18, child: LGlassPill(label: following! ? 'Following' : 'Follow', on: following!, height: 36, onTap: onFollow)),
          if (onShare != null) ...[const SizedBox(width: 10), LGlassButton(Icons.ios_share_rounded, size: 40, tip: 'Share', onTap: onShare)],
          const Spacer(),
          LGlassButton(Icons.shuffle_rounded, size: 46, color: cs.primary, tip: 'Shuffle', onTap: onShuffle),
          const SizedBox(width: 10),
          LPlayCircle(onTap: onPlay, size: 56),
        ]),
      ),
    ]);
  }
}

/// Top bar for scrolling pages: glass buttons, plus the title fading in on a
/// frosted strip once the big header has scrolled away.
class LTopBar extends StatelessWidget {
  final ScrollController controller;
  final String title;
  final double showAfter;
  final List<Widget> actions;
  const LTopBar({super.key, required this.controller, required this.title, this.showAfter = 260, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final off = controller.hasClients ? controller.offset : 0.0;
        final k = ((off - showAfter) / 70).clamp(0.0, 1.0);
        return Stack(children: [
          if (k > 0)
            Positioned(left: 0, right: 0, top: 0, height: top + 58, child: Opacity(opacity: k, child: DecoratedBox(decoration: BoxDecoration(
                color: const Color(0xF2161616),
                border: Border(bottom: BorderSide(color: Colors.white.withOpacity(.08))),
              )))),
          Padding(
            padding: EdgeInsets.fromLTRB(12, top + 8, 12, 0),
            child: Row(children: [
              LGlassButton(Icons.arrow_back_rounded, size: 42, tip: 'Back', onTap: () => Navigator.of(context).maybePop()),
              Expanded(child: Opacity(opacity: k, child: Transform.translate(offset: Offset(0, 8 * (1 - k)),
                  child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: xpT(15, w: FontWeight.w700))))),
              ...actions,
              if (actions.isEmpty) const SizedBox(width: 42),
            ]),
          ),
        ]);
      },
    );
  }
}

// ═══════════════════════════════ TIDAL home ═══════════════════════════════

void lgOpenTidalItem(BuildContext context, Map<String, dynamic> it) {
  final kind = (it['kind'] ?? '').toString();
  final id = (it['id'] ?? '').toString();
  final title = (it['title'] ?? '').toString();
  final sub = (it['artist'] ?? '').toString();
  final image = it['image'] as String?;
  HapticFeedback.selectionClick();
  switch (kind) {
    case 'album':
      tidalOpen(context, 'album:$id', title, sub: sub, image: image);
    case 'playlist':
      tidalOpen(context, 'playlist:$id', title, sub: sub.isEmpty ? 'TIDAL playlist' : sub, image: image);
    case 'mix':
      tidalOpen(context, 'mix:$id', title, sub: sub.isEmpty ? 'TIDAL mix' : sub, image: image);
    case 'artist':
      tidalOpen(context, 'artist:$id', title, sub: 'Top tracks on TIDAL', image: image);
  }
}

/// TIDAL's own home shelves (or your library while they load).
List<Widget> lgTidalShelves(BuildContext context, int section) {
  final shelves = Tidal.homeShelves.value;
  final out = <Widget>[];
  if (shelves == null || shelves.isEmpty) {
    if (section != 0) {
      return [
        if (Tidal.homeLoading.value)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: XpLoading()))
        else
          _XpEmpty(icon: Icons.waves_rounded, title: "Couldn't load TIDAL", sub: 'Pull down to try again.'),
      ];
    }
    final pls = Tidal.cachedPlaylists ?? const <Map<String, dynamic>>[];
    if (pls.isNotEmpty) {
      out.add(spShelf(context, 'Your TIDAL playlists', [
        for (final p in pls.take(14))
          SpCard(art: xpUrlArt(p['image'] as String?), title: (p['title'] ?? '').toString(), sub: '${p['count'] ?? 0} tracks',
              onTap: () => tidalOpen(context, 'playlist:${p['id']}', (p['title'] ?? '').toString(), sub: 'TIDAL playlist', image: p['image'] as String?)),
      ]));
    }
    if (Tidal.homeLoading.value) out.add(const Padding(padding: EdgeInsets.all(30), child: Center(child: XpLoading())));
    return out;
  }
  final isNew = RegExp('new|release|latest|fresh', caseSensitive: false);
  final picked = switch (section) {
    0 => shelves.take(6).toList(),
    1 => shelves.skip(6).toList(),
    _ => shelves.where((s) => isNew.hasMatch((s['title'] ?? '').toString())).toList(),
  };
  final list = picked.isEmpty ? shelves : picked;
  for (final s in list) {
    final items = Tidal._maps(s['items']);
    if (items.isEmpty) continue;
    final title = (s['title'] ?? '').toString().isEmpty ? 'For you on TIDAL' : (s['title'] as String);
    if (s['type'] == 'TRACK_LIST') {
      var i = 0;
      final tracks = [for (final m in items) Tidal.fromMap(m, i++)];
      out.add(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        lgSection(context, title, action: 'Play all', onAction: () => xpPlay(tracks, 0)),
        SizedBox(height: 252, child: LayoutBuilder(builder: (context, box) => ListView.builder(
          scrollDirection: Axis.horizontal,
          itemCount: (tracks.length + 3) ~/ 4,
          itemBuilder: (context, g) => SizedBox(width: box.maxWidth * .9, child: Column(children: [
            for (var k = g * 4; k < min(tracks.length, g * 4 + 4); k++)
              XpSongRow(track: tracks[k], onTap: () => xpPlay(tracks, k)),
          ])),
        ))),
      ]));
      continue;
    }
    final mix = s['type'] == 'MIX_LIST';
    out.add(spShelf(context, title, height: mix ? 206 : 190, [
      for (final it in items)
        SpCard(
          art: xpUrlArt(it['image'] as String?, icon: it['kind'] == 'artist' ? Icons.person_rounded : Icons.album_rounded),
          title: (it['title'] ?? '').toString(),
          sub: it['kind'] == 'artist' ? 'Artist' : (it['artist'] ?? '').toString(),
          round: it['kind'] == 'artist',
          size: mix ? 156 : 140,
          onTap: () => lgOpenTidalItem(context, it),
        ),
    ]));
  }
  return out;
}

// ═══════════════════════════════ Lyrics backdrop ═══════════════════════════════

/// Deep colour from the cover for the lyrics screen.
class LLyricsBackdrop extends StatelessWidget {
  final TrackItem track;
  const LLyricsBackdrop({super.key, required this.track});
  @override
  Widget build(BuildContext context) => FutureBuilder<Color?>(
        future: spArtColor(track),
        initialData: spArtColorNow(track),
        builder: (context, snap) {
          final c = snap.data ?? const Color(0xFF2F4F9A);
          final top = _lgVivid(c, .36);
          final bottom = _lgVivid(c, .14);
          return TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: top),
            duration: lgDur(900),
            builder: (context, a, _) => DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [a ?? top, bottom]))),
          );
        },
      );
}

// ═══════════════════════════════ Save button ═══════════════════════════════

/// Spotify-style save: tap once to save to Liked songs (the circle fills with
/// a check), tap again to pick playlists (TIDAL, YouTube Music, this phone)
/// or remove it from Liked songs.
class LSaveButton extends StatelessWidget {
  final TrackItem track;
  final double size;
  final bool glass;
  const LSaveButton({super.key, required this.track, this.size = 44, this.glass = true});
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final saved = appState.isLiked(track.id);
        final icon = AnimatedSwitcher(
          duration: lgDur(320),
          transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut, reverseCurve: Curves.easeIn), child: c),
          child: saved
              ? Container(key: const ValueKey('on'), width: size * .58, height: size * .58,
                  decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: cs.primary.withOpacity(.5), blurRadius: 12)]),
                  child: Icon(Icons.check_rounded, size: size * .42, color: cs.onPrimary))
              : Container(key: const ValueKey('off'), width: size * .58, height: size * .58,
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: cs.onSurface, width: 1.8)),
                  child: Icon(Icons.add_rounded, size: size * .44, color: cs.onSurface)),
        );
        void tap() {
          if (appState.isLiked(track.id)) {
            showRevivedSaveSheet(context, track);
          } else {
            HapticFeedback.mediumImpact();
            audioHandler.ensureInLibrary(track);
            appState.toggleLike(track.id);
            xpSnack(context, 'Saved to Liked songs · tap again to add to a playlist');
          }
        }
        return Semantics(
          button: true,
          label: saved ? 'Saved. Add to playlist' : 'Save to Liked songs',
          child: XpPress(
            onTap: tap,
            child: glass
                ? LGlass(circle: true, width: size, height: size, shadow: false, child: Center(child: icon))
                : SizedBox(width: size, height: size, child: Center(child: icon)),
          ),
        );
      },
    );
  }
}
