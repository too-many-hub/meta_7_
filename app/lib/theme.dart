import "dart:math" as math;

import "package:flutter/material.dart";
import "package:flutter/scheduler.dart";
import "package:shared_preferences/shared_preferences.dart";

enum MotifKind { snow, stars, petals }

/// Mavsum yoki tadbir mavzusi (ranglar, fon, belgi).
///
/// Foydalanuvchi ilovadagi "Tashqi ko'rinish" bo'limidan mavzuni o'zi tanlaydi.
/// Yangi mavzu qo'shish uchun [AppThemes] ichida yangi `SeasonTheme` yarating
/// va [AppThemes.all] ro'yxatiga qo'shing. Boshqa kod o'zgarmaydi.
class SeasonTheme {
  const SeasonTheme({
    required this.id,
    required this.name,
    required this.badge,
    required this.seed,
    required this.accent,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.emblem,
    required this.motifColors,
    this.motif = MotifKind.petals,
    this.nightTop,
    this.nightBottom,
  });

  final String id;
  final String name;
  final String badge;
  final Color seed;
  final Color accent;
  final Color backgroundTop;
  final Color backgroundBottom;
  final IconData emblem;
  final List<Color> motifColors;
  final MotifKind motif;

  /// Tungi (qorong'i) fon ranglari. Berilmasa, kunduzgi fondan hosil qilinadi.
  final Color? nightTop;
  final Color? nightBottom;

  Color get nightTopColor =>
      nightTop ?? Color.lerp(backgroundTop, const Color(0xFF070B14), 0.92)!;
  Color get nightBottomColor =>
      nightBottom ?? Color.lerp(backgroundBottom, const Color(0xFF070B14), 0.9)!;
}

class AppThemes {
  const AppThemes._();

  /// Yangi yil (bayram shukuhi): oltin yulduzchalar va rangli konfetti.
  static const SeasonTheme newyear = SeasonTheme(
    id: "newyear",
    name: "Yangi yil",
    badge: "Yangi yil shukuhi",
    seed: Color(0xFF1E3A8A),
    accent: Color(0xFFD4A017),
    backgroundTop: Color(0xFFEAF1FF),
    backgroundBottom: Color(0xFFFFF7E6),
    emblem: Icons.celebration,
    motif: MotifKind.stars,
    motifColors: [
      Color(0xFFF59E0B),
      Color(0xFFEF4444),
      Color(0xFFFBBF24),
      Color(0xFF60A5FA),
    ],
    nightTop: Color(0xFF0B1230),
    nightBottom: Color(0xFF1C1030),
  );

  static const SeasonTheme winter = SeasonTheme(
    id: "winter",
    name: "Qish",
    badge: "Qish mavsumi",
    seed: Color(0xFF1D4ED8),
    accent: Color(0xFF0284C7),
    backgroundTop: Color(0xFFE3F1FF),
    backgroundBottom: Color(0xFFF8FCFF),
    emblem: Icons.ac_unit,
    motif: MotifKind.snow,
    motifColors: [
      Color(0xFF60A5FA),
      Color(0xFF7DD3FC),
      Color(0xFF93C5FD),
      Color(0xFFA5B4FC),
    ],
    nightTop: Color(0xFF081226),
    nightBottom: Color(0xFF12294C),
  );

  static const SeasonTheme spring = SeasonTheme(
    id: "spring",
    name: "Bahor",
    badge: "Bahor mavsumi",
    seed: Color(0xFF16A34A),
    accent: Color(0xFF22C55E),
    backgroundTop: Color(0xFFEAFBF0),
    backgroundBottom: Color(0xFFFAFFFB),
    emblem: Icons.local_florist_outlined,
    motifColors: [
      Color(0xFF86EFAC),
      Color(0xFFFBCFE8),
      Color(0xFFBBF7D0),
    ],
    nightTop: Color(0xFF06160E),
    nightBottom: Color(0xFF0D2A1B),
  );

  static const SeasonTheme summer = SeasonTheme(
    id: "summer",
    name: "Yoz",
    badge: "Yoz mavsumi",
    seed: Color(0xFF0D9488),
    accent: Color(0xFFF59E0B),
    backgroundTop: Color(0xFFE6FAF8),
    backgroundBottom: Color(0xFFFFFDF5),
    emblem: Icons.wb_sunny_outlined,
    motifColors: [
      Color(0xFF5EEAD4),
      Color(0xFFFDE68A),
      Color(0xFF99F6E4),
    ],
    nightTop: Color(0xFF04181B),
    nightBottom: Color(0xFF0B2B2D),
  );

  static const SeasonTheme autumn = SeasonTheme(
    id: "autumn",
    name: "Kuz",
    badge: "Kuz mavsumi",
    seed: Color(0xFFC2410C),
    accent: Color(0xFFF97316),
    backgroundTop: Color(0xFFFFF1E6),
    backgroundBottom: Color(0xFFFFFBF5),
    emblem: Icons.park_outlined,
    motifColors: [
      Color(0xFFFDBA74),
      Color(0xFFFCA5A5),
      Color(0xFFFCD34D),
    ],
    nightTop: Color(0xFF170D07),
    nightBottom: Color(0xFF2A1A0E),
  );

  /// Tadbir mavzusi (masalan, bitiruv, marafon).
  static const SeasonTheme event = SeasonTheme(
    id: "event",
    name: "Tadbir",
    badge: "Tadbir",
    seed: Color(0xFF7C3AED),
    accent: Color(0xFFF59E0B),
    backgroundTop: Color(0xFFF3EDFF),
    backgroundBottom: Color(0xFFFFFBF0),
    emblem: Icons.auto_awesome,
    motif: MotifKind.stars,
    motifColors: [
      Color(0xFFC4B5FD),
      Color(0xFFFDE68A),
      Color(0xFFF9A8D4),
    ],
    nightTop: Color(0xFF120A24),
    nightBottom: Color(0xFF241538),
  );

  /// Tanlash mumkin bo'lgan barcha mavzular.
  static const List<SeasonTheme> all = [
    newyear,
    winter,
    spring,
    summer,
    autumn,
    event,
  ];

  static const String _prefsKey = "theme_id";
  static const String _nightKey = "night_mode";

  /// Qor uchun umumiy soat va oxirgi "supurish" vaqti (soniya).
  /// Bo'lim almashganda [sweep] chaqiriladi: ustida to'plangan qor pastga surilib tushadi.
  static final Stopwatch weatherClock = Stopwatch()..start();
  static final ValueNotifier<double> sweepAt = ValueNotifier<double>(-1000);

  static void sweep() {
    sweepAt.value = weatherClock.elapsedMilliseconds / 1000.0;
  }

  /// Joriy mavzu. O'zgarganda MaterialApp avtomatik yangilanadi.
  static final ValueNotifier<SeasonTheme> notifier =
      ValueNotifier<SeasonTheme>(newyear);

  /// Kunduzgi (false) yoki tungi (true) rejim.
  static final ValueNotifier<bool> nightNotifier = ValueNotifier<bool>(false);

  static SeasonTheme get current => notifier.value;
  static bool get isNight => nightNotifier.value;

  static SeasonTheme byId(String? id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return newyear;
  }

  /// Saqlangan mavzu va rejimni yuklash (ilova boshlanganda bir marta).
  static Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      notifier.value = byId(prefs.getString(_prefsKey));
      nightNotifier.value = prefs.getBool(_nightKey) ?? false;
    } catch (_) {
      notifier.value = newyear;
      nightNotifier.value = false;
    }
  }

  /// Mavzuni tanlash va eslab qolish.
  static Future<void> choose(String id) async {
    final t = byId(id);
    notifier.value = t;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, t.id);
    } catch (_) {
      // Eslab qolib bo'lmasa ham, joriy sessiyada ishlaydi.
    }
  }

  /// Kunduzgi / tungi rejimni tanlash va eslab qolish.
  static Future<void> setNight(bool value) async {
    nightNotifier.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_nightKey, value);
    } catch (_) {
      // Eslab qolib bo'lmasa ham, joriy sessiyada ishlaydi.
    }
  }

  /// Joriy rejimga mos mavzu (kunduzgi yoki tungi).
  static ThemeData themeData() => isNight ? dark() : light();

  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final t = current;
    final night = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: night ? t.accent : t.seed,
      brightness: brightness,
    ).copyWith(
      surface: night ? const Color(0xFF101A2C) : Colors.white,
      primary: night ? Color.lerp(t.accent, Colors.white, 0.18) : null,
    );
    final cardColor = night ? const Color(0xFF17243C) : Colors.white;
    final fieldColor = night ? const Color(0xFF17243C) : Colors.white;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: t.accent.withValues(alpha: night ? 0.42 : 0.28)),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: night ? t.nightTopColor : t.backgroundTop,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: cardColor.withValues(alpha: 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: t.accent.withValues(alpha: night ? 0.30 : 0.14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: fieldColor.withValues(alpha: night ? 0.86 : 0.9),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: BorderSide(color: t.accent, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: (night ? const Color(0xFF0D1628) : Colors.white)
            .withValues(alpha: 0.96),
        indicatorColor: t.accent.withValues(alpha: night ? 0.26 : 0.18),
        elevation: 0,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: t.accent.withValues(alpha: night ? 0.26 : 0.18),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: night ? const Color(0xFF17243C) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: night ? Color.lerp(t.seed, Colors.white, 0.12) : t.seed,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

/// Barcha ekranlar foni: mavzu gradienti, naqshlari va jonli ob-havo.
///
/// "Qish" mavzusida qor haqiqiydek yog'adi, yuqori chetda to'planadi va
/// bo'lim almashganda supurilgandek pastga surilib tushadi.
class SeasonBackground extends StatefulWidget {
  const SeasonBackground({super.key, required this.child});

  final Widget child;

  @override
  State<SeasonBackground> createState() => _SeasonBackgroundState();
}

class _SeasonBackgroundState extends State<SeasonBackground>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  late final Listenable _themeListenable;

  @override
  void initState() {
    super.initState();
    _themeListenable = Listenable.merge([AppThemes.notifier, AppThemes.nightNotifier]);
    _ticker = createTicker((_) => _frame.value++);
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _themeListenable,
      builder: (context, _) {
        final t = AppThemes.current;
        final night = AppThemes.isNight;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: night
                  ? [t.nightTopColor, t.nightBottomColor]
                  : [t.backgroundTop, t.backgroundBottom],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                child: CustomPaint(
                  painter: _MotifPainter(theme: t, night: night),
                ),
              ),
              widget.child,
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _WeatherPainter(theme: t, frame: _frame, night: night),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Kichik mavsum belgisi (masalan, "Yangi yil shukuhi").
class SeasonBadge extends StatelessWidget {
  const SeasonBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([AppThemes.notifier, AppThemes.nightNotifier]),
      builder: (context, _) {
        final t = AppThemes.current;
        final night = AppThemes.isNight;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: (night ? const Color(0xFF17243C) : Colors.white).withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: t.accent.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(t.emblem, size: 14, color: t.accent),
              const SizedBox(width: 4),
              Text(
                t.badge,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: night ? const Color(0xFFE2E8F0) : t.seed,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MotifPainter extends CustomPainter {
  _MotifPainter({required this.theme, required this.night});

  final SeasonTheme theme;
  final bool night;

  @override
  void paint(Canvas canvas, Size size) {
    // Belgilangan urug': naqsh har safar bir xil joyda turadi.
    final rnd = math.Random(7);
    final count = (size.width * size.height / 26000).clamp(14, 48).toInt();
    for (var i = 0; i < count; i++) {
      final center = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      final radius = 4 + rnd.nextDouble() * 8;
      final base = theme.motifColors[i % theme.motifColors.length];
      final color = night
          ? base.withValues(alpha: 0.22 + rnd.nextDouble() * 0.22)
          : base.withValues(alpha: 0.12 + rnd.nextDouble() * 0.16);
      switch (theme.motif) {
        case MotifKind.snow:
          _snowflake(canvas, center, radius, color);
        case MotifKind.stars:
          _sparkle(canvas, center, radius, color);
          if (i % 3 == 0) {
            canvas.drawCircle(center, radius * 0.28, Paint()..color = color.withValues(alpha: 0.3));
          }
        case MotifKind.petals:
          canvas.drawCircle(
            center,
            radius,
            Paint()..color = color.withValues(alpha: 0.3),
          );
      }
    }
  }

  void _sparkle(Canvas canvas, Offset c, double r, Color color) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + r * 0.18, c.dy - r * 0.18, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + r * 0.18, c.dy + r * 0.18, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - r * 0.18, c.dy + r * 0.18, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - r * 0.18, c.dy - r * 0.18, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _snowflake(Canvas canvas, Offset c, double r, Color color) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    for (var k = 0; k < 6; k++) {
      final angle = k * math.pi / 3;
      final dir = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(c, c + dir * r, paint);
      final mid = c + dir * (r * 0.62);
      for (final side in [-1, 1]) {
        final branch = angle + side * math.pi / 3.2;
        final tip = mid + Offset(math.cos(branch), math.sin(branch)) * (r * 0.34);
        canvas.drawLine(mid, tip, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MotifPainter oldDelegate) =>
      oldDelegate.theme.id != theme.id || oldDelegate.night != night;
}

/// Bitta qor parchasi (ekran o'lchamidan mustaqil, 0..1 nisbatda).
class _Flake {
  const _Flake(this.x, this.y, this.depth, this.phase, this.freq, this.sway);

  final double x; // 0..1
  final double y; // 0..1
  final double depth; // 0 = uzoqdagi mayda, 1 = yaqindagi yirik
  final double phase;
  final double freq;
  final double sway;
}

final List<_Flake> _snowFlakes = _makeFlakes(110);

/// Supurish paytida qatlamdan ajralib tushadigan mayin qor bo'laklari.
class _Clump {
  const _Clump(this.fx, this.delay, this.fall, this.size, this.sway, this.speed, this.phase);

  final double fx; // 0..1 (ekran kengligi bo'ylab)
  final double delay; // supurish boshlangandan keyingi kechikish (s)
  final double fall; // tushish davomiyligi (s)
  final double size;
  final double sway;
  final double speed; // 0.55..1.25 (tushish masofasi)
  final double phase;
}

final List<_Clump> _snowClumps = _makeClumps(90);

List<_Clump> _makeClumps(int count) {
  final rnd = math.Random(41);
  return List<_Clump>.generate(count, (_) {
    final fx = rnd.nextDouble();
    return _Clump(
      fx,
      fx * 0.35 + rnd.nextDouble() * 0.35,
      1.25 + rnd.nextDouble() * 0.8,
      2.2 + rnd.nextDouble() * 4.6,
      10 + rnd.nextDouble() * 30,
      0.55 + rnd.nextDouble() * 0.7,
      rnd.nextDouble() * math.pi * 2,
    );
  });
}

List<_Flake> _makeFlakes(int count) {
  final rnd = math.Random(23);
  return List<_Flake>.generate(count, (_) {
    final d = math.pow(rnd.nextDouble(), 1.5).toDouble();
    return _Flake(
      rnd.nextDouble(),
      rnd.nextDouble(),
      d,
      rnd.nextDouble() * math.pi * 2,
      0.45 + rnd.nextDouble() * 0.9,
      0.4 + rnd.nextDouble() * 0.9,
    );
  });
}

double _wrapX(double x, double w) {
  if (w <= 0) return 0;
  final m = x % w;
  return m < 0 ? m + w : m;
}

/// Jonli ob-havo: tushayotgan qor / yulduzchalar / gulbarglar va yuqorida
/// to'plangan qor qatlami. Bo'lim almashganda qatlam pastga surilib tushadi.
class _WeatherPainter extends CustomPainter {
  _WeatherPainter({required this.theme, required this.frame, required this.night})
      : super(repaint: Listenable.merge([frame, AppThemes.sweepAt]));

  final SeasonTheme theme;
  final ValueNotifier<int> frame;
  final bool night;

  static const double _sweepDuration = 2.9; // sekund
  static const double _growSeconds = 35; // qor qancha vaqtda to'liq to'planadi

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final now = AppThemes.weatherClock.elapsedMilliseconds / 1000.0;
    final since = now - AppThemes.sweepAt.value;
    if (theme.motif == MotifKind.snow) {
      _paintSnow(canvas, size, now, since, night);
    } else {
      _paintDrift(canvas, size, now, night);
    }
  }

  // ---------- Qish: mayin, haqiqiy qor ----------

  void _paintSnow(Canvas canvas, Size size, double now, double since, bool night) {
    final w = size.width;
    final h = size.height;
    final span = h + 80;

    // Yengil shamol: butun qor ohista yon tomonga suzadi.
    final wind = math.sin(now * 0.085) * 22 + math.sin(now * 0.029) * 12;

    // 1. Tushayotgan mayin qor: sekin, yumshoq, cheti xira.
    for (final f in _snowFlakes) {
      final d = f.depth;
      final speed = 9 + d * 34; // px/s — ohista tushadi
      final radius = 1.0 + d * 2.7;
      final alpha = ((night ? 0.36 : 0.38) + d * 0.38).clamp(0.0, 0.9).toDouble();
      final swayAmp = 7 + d * 22;
      final y = ((f.y * span + now * speed + d * 160) % span) - 40;
      final x = _wrapX(
        f.x * w + wind * (0.3 + d * 0.7) + math.sin(now * f.freq + f.phase) * swayAmp,
        w,
      );
      _softFlake(canvas, Offset(x, y), radius, alpha, d, night);
    }

    // 2. Yuqori chetda to'plangan yumshoq qor qatlami.
    final double grow =
        ((since.isNaN ? 0.0 : since) / _growSeconds).clamp(0.0, 1.0).toDouble();
    final double sweepT = since.isNaN ? 99.0 : since;
    final bool sweeping = sweepT >= 0 && sweepT < _sweepDuration;

    // Bo'lim almashganda qatlam qattiq jism bo'lib siljimaydi: u asta-sekin
    // bo'shashadi (balandligi kamayadi), bo'laklari esa mayin qor bo'lib
    // pastga suzib tushadi.
    final double release = sweeping
        ? Curves.easeInOutCubic
            .transform((sweepT / _sweepDuration * 1.6).clamp(0.0, 1.0).toDouble())
        : 0.0;
    final double bankGrow = grow * (1.0 - release);

    double heightAt(double x) {
      final u = x / w;
      final lump = 0.60 +
          0.24 * math.sin(u * 8.0 + 1.3) +
          0.13 * math.sin(u * 21.0 + 0.4) +
          0.06 * math.sin(u * 53.0 + 2.0);
      final double l = lump.clamp(0.18, 1.0).toDouble();
      return 2.0 + (8.0 + 25.0 * bankGrow) * l;
    }

    if (bankGrow > 0.01) {
      Path bankPath(double shiftY) {
        const steps = 40;
        final bottom = <Offset>[];
        for (var i = 0; i <= steps; i++) {
          final x = w * i / steps;
          bottom.add(Offset(x, shiftY + heightAt(x)));
        }
        final p = Path()
          ..moveTo(0, shiftY - 2)
          ..lineTo(w, shiftY - 2);
        for (final o in bottom.reversed) {
          p.lineTo(o.dx, o.dy);
        }
        p.close();
        return p;
      }

      // Qatlam ostidagi yumshoq ko'k soya (qorga hajm beradi).
      canvas.drawPath(
        bankPath(5),
        Paint()
          ..color = const Color(0xFF3B82F6).withValues(alpha: night ? 0.18 : 0.12)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      );
      // Qorning o'zi: cheti mayin, kukun kabi.
      canvas.drawPath(
        bankPath(0),
        Paint()
          ..color = Colors.white.withValues(alpha: night ? 0.94 : 0.97)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
      );
      // Pastki qirrada yumaloq, mayin do'mboqchalar.
      final puffRnd = math.Random(13);
      final puffs = (w / 30).floor().clamp(8, 48).toInt();
      for (var i = 0; i < puffs; i++) {
        final bx = (i + 0.2 + puffRnd.nextDouble() * 0.6) * w / puffs;
        final by = heightAt(bx) - 1.0;
        final br = 2.5 + puffRnd.nextDouble() * 4.5;
        _puff(canvas, Offset(bx, by), br, 0.84, night);
      }
    }

    // 3. Supurish: to'plangan qor bo'laklarga ajralib, mayin qor kabi
    //    ohista pastga suzib tushadi va yo'lda xiralashib yo'qoladi.
    if (sweeping) {
      for (final c in _snowClumps) {
        final double lt = (sweepT - c.delay) / c.fall;
        if (lt <= 0 || lt >= 1) continue;
        final fadeIn = (lt / 0.10).clamp(0.0, 1.0).toDouble();
        final fadeOut = (1.0 - (lt - 0.55) / 0.45).clamp(0.0, 1.0).toDouble();
        final fade = fadeIn * fadeOut;
        if (fade <= 0.01) continue;
        // Sekin boshlanib, ohista tezlashadi (mayin qor kabi).
        final fall = lt * lt * 0.35 + lt * 0.65;
        final x = c.fx * w + math.sin(lt * math.pi * 2.2 + c.phase) * c.sway * lt;
        final startY = 6 + 10 * bankGrow;
        final y = startY + fall * (h + 40) * c.speed;
        final r = c.size * (0.85 + 0.35 * lt);
        final a = fade * (night ? 0.9 : 0.85);
        // Bo'lak bir nechta yumshoq parchalardan iborat.
        _puff(canvas, Offset(x - r * 0.8, y + r * 0.4), r * 0.7, a * 0.7, night);
        _puff(canvas, Offset(x + r * 0.7, y - r * 0.2), r * 0.6, a * 0.62, night);
        _puff(canvas, Offset(x, y), r, a, night);
      }
    }
  }

  /// Yumshoq qor parchasi: oq, cheti xira; atrofida juda yengil sovuq nur.
  void _softFlake(Canvas canvas, Offset c, double r, double alpha, double depth, bool night) {
    // Atrofdagi juda yengil sovuq nur (parchani fondan ajratadi, lekin
    // qattiq "chiroq" bo'lib ko'rinmaydi).
    canvas.drawCircle(
      c,
      r * 1.9,
      Paint()
        ..color = (night ? const Color(0xFFCFE3FF) : const Color(0xFF9DBBEF))
            .withValues(alpha: (night ? 0.08 : 0.12) * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 1.5),
    );
    // Oq yadro: cheti keng xira, o'lchami chuqurlikka qarab.
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * (0.55 + depth * 0.35)),
    );
  }

  /// Mayin qor bo'lagi (kichik yumshoq bulutcha).
  void _puff(Canvas canvas, Offset c, double r, double alpha, bool night) {
    final a = alpha.clamp(0.0, 1.0).toDouble();
    // Kunduzgi och fonda bo'lak ko'rinishi uchun juda yengil sovuq soya.
    if (!night) {
      canvas.drawCircle(
        c.translate(0, r * 0.35),
        r * 1.05,
        Paint()
          ..color = const Color(0xFF93B4EC).withValues(alpha: 0.20 * a)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.85),
      );
    }
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white.withValues(alpha: a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.75),
    );
  }

  // ---------- Boshqa mavzular: sekin tushayotgan yulduzcha / gulbarg ----------

  void _paintDrift(Canvas canvas, Size size, double now, bool night) {
    final w = size.width;
    final h = size.height;
    final rnd = math.Random(5);
    final count = (w * h / 26000).clamp(14, 48).toInt();
    final span = h + 60;
    for (var i = 0; i < count; i++) {
      final baseX = rnd.nextDouble() * w;
      final startY = rnd.nextDouble() * span;
      final speed = 7 + rnd.nextDouble() * 14;
      final radius = 3.5 + rnd.nextDouble() * 6.5;
      final sway = 14 + rnd.nextDouble() * 26;
      final phase = rnd.nextDouble() * math.pi * 2;
      final y = ((startY + now * speed) % span) - 30;
      final x = baseX + math.sin(now * 0.5 + phase) * sway;
      final base = theme.motifColors[i % theme.motifColors.length];
      final twinkle = 0.5 + 0.5 * math.sin(now * 1.3 + phase);
      final color = base.withValues(alpha: (night ? 0.35 : 0.25) + 0.35 * twinkle);
      if (theme.motif == MotifKind.stars) {
        _drawSparkle(canvas, Offset(x, y), radius, color);
      } else {
        canvas.drawCircle(Offset(x, y), radius * 0.8, Paint()..color = color);
      }
    }
  }

  void _drawSparkle(Canvas canvas, Offset c, double r, Color color) {
    final paint = Paint()..color = color;
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..quadraticBezierTo(c.dx + r * 0.18, c.dy - r * 0.18, c.dx + r, c.dy)
      ..quadraticBezierTo(c.dx + r * 0.18, c.dy + r * 0.18, c.dx, c.dy + r)
      ..quadraticBezierTo(c.dx - r * 0.18, c.dy + r * 0.18, c.dx - r, c.dy)
      ..quadraticBezierTo(c.dx - r * 0.18, c.dy - r * 0.18, c.dx, c.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WeatherPainter oldDelegate) =>
      oldDelegate.theme.id != theme.id || oldDelegate.night != night;
}
