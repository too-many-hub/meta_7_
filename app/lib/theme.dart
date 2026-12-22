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

final List<_Flake> _snowFlakes = _makeFlakes(130);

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

  static const double _sweepDuration = 1.6; // sekund
  static const double _growSeconds = 45; // qor qancha vaqtda to'liq to'planadi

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

  // ---------- Qish: yumshoq, haqiqiy qor ----------

  void _paintSnow(Canvas canvas, Size size, double now, double since, bool night) {
    final w = size.width;
    final h = size.height;
    final span = h + 60;

    // Yengil shamol: butun qor biroz yon tomonga suzadi.
    final wind = math.sin(now * 0.11) * 24 + math.sin(now * 0.037) * 12;

    // 1. Tushayotgan qor parchalari: uzoqdagilari mayda va sekin,
    //    yaqindagilari yirikroq va tezroq (chuqurlik hissi).
    for (final f in _snowFlakes) {
      final d = f.depth;
      final speed = 16 + d * 76;
      final radius = 0.9 + d * 2.8;
      final alpha = ((night ? 0.55 : 0.42) + d * (night ? 0.40 : 0.42)).clamp(0.0, 1.0).toDouble();
      final swayAmp = 10 + d * 34;
      final y = ((f.y * span + now * speed + d * 220) % span) - 30;
      final x = _wrapX(
        f.x * w + wind * (0.35 + d) + math.sin(now * f.freq + f.phase) * swayAmp,
        w,
      );
      _softFlake(canvas, Offset(x, y), radius, alpha, d);
    }

    // 2. Yuqori chetda to'plangan qor qatlami (bo'limlar ustida).
    final double grow =
        ((since.isNaN ? 0.0 : since) / _growSeconds).clamp(0.0, 1.0).toDouble();
    final double sweepT = since.isNaN ? 99.0 : since;
    final sweeping = sweepT >= 0 && sweepT < _sweepDuration + 0.35;

    double heightAt(double x) {
      final u = x / w;
      final lump = 0.58 +
          0.25 * math.sin(u * 11.0 + 1.3) +
          0.12 * math.sin(u * 27.0 + 0.4) +
          0.05 * math.sin(u * 63.0 + 2.0);
      final double l = lump.clamp(0.16, 1.0).toDouble();
      return 2.0 + (7.0 + 27.0 * grow) * l;
    }

    // Supurish: chapdan o'ngga qarab qatlam tezlashib pastga tushadi.
    double offsetAt(double x) {
      if (!sweeping) return 0;
      final double delay = (x / w) * 0.28;
      final double t =
          ((sweepT - delay) / (_sweepDuration - 0.28)).clamp(0.0, 1.0).toDouble();
      return t * t * (h + 140);
    }

    Path bankPath(double shiftY) {
      const steps = 30;
      final bottom = <Offset>[];
      final top = <Offset>[];
      for (var i = 0; i <= steps; i++) {
        final x = w * i / steps;
        final off = offsetAt(x) + shiftY;
        bottom.add(Offset(x, off + heightAt(x)));
        top.add(Offset(x, off));
      }
      final p = Path()..moveTo(top.first.dx, top.first.dy);
      for (final o in top.skip(1)) {
        p.lineTo(o.dx, o.dy);
      }
      for (final o in bottom.reversed) {
        p.lineTo(o.dx, o.dy);
      }
      p.close();
      return p;
    }

    // Qatlam ostidagi yumshoq ko'k soya (qor qatlamiga hajm beradi).
    canvas.drawPath(
      bankPath(3.5),
      Paint()
        ..color = Color(0xFF3B82F6).withValues(alpha: night ? 0.22 : 0.14)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    // Qorning o'zi: cheti yumshoq, yumaloq bo'lakli.
    canvas.drawPath(
      bankPath(0),
      Paint()
        ..color = Colors.white.withValues(alpha: night ? 0.96 : 0.98)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.1),
    );
    // Ustki qirrada yumshoq kichik do'mboqchalar.
    final bumpRnd = math.Random(13);
    final bumps = (w / 26).floor().clamp(8, 60).toInt();
    for (var i = 0; i < bumps; i++) {
      final bx = (i + bumpRnd.nextDouble() * 0.8) * w / bumps;
      final by = offsetAt(bx) + heightAt(bx) - 1.0;
      final br = 2.0 + bumpRnd.nextDouble() * 3.4;
      canvas.drawCircle(
        Offset(bx, by),
        br,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.95)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.4),
      );
    }

    // Supurish paytida qatlamdan uzilib tushayotgan yumshoq qor bo'laklari.
    if (sweeping) {
      final clumpRnd = math.Random(29);
      for (var j = 0; j < 26; j++) {
        final px = (j + 0.5) / 26 * w + (clumpRnd.nextDouble() - 0.5) * 24;
        final double delay = (j / 26) * 0.28 + 0.12;
        final double lt = ((sweepT - delay) / 1.1).clamp(0.0, 1.0).toDouble();
        if (lt <= 0) continue;
        final py = lt * lt * (h + 130) + heightAt(px) + 2;
        _softFlake(canvas, Offset(px, py), 1.2 + clumpRnd.nextDouble() * 2.2, 0.9, 0.6);
      }
    }
  }

  /// Yumshoq qor parchasi: keng xira nur + oq yumaloq yadro.
  void _softFlake(Canvas canvas, Offset c, double r, double alpha, double depth) {
    // Yengil ko'k-kulrang nur: kunduzgi och fonda ham qor ko'rinadi.
    canvas.drawCircle(
      c,
      r * 2.4,
      Paint()
        ..color = (night ? const Color(0xFFBFDBFE) : const Color(0xFF7FA8E8))
            .withValues(alpha: (night ? 0.14 : 0.18) * alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 1.5 + 0.5),
    );
    // Oq yadro, cheti xira (yaqindagi yirik parchalarda yana yumshoqroq).
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * (0.45 + depth * 0.35)),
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
