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

  static SeasonTheme get current => notifier.value;

  static SeasonTheme byId(String? id) {
    for (final t in all) {
      if (t.id == id) return t;
    }
    return newyear;
  }

  /// Saqlangan mavzuni yuklash (ilova boshlanganda bir marta).
  static Future<void> loadSaved() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      notifier.value = byId(prefs.getString(_prefsKey));
    } catch (_) {
      notifier.value = newyear;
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

  static ThemeData light() {
    final t = current;
    final scheme = ColorScheme.fromSeed(
      seedColor: t.seed,
      brightness: Brightness.light,
    ).copyWith(surface: Colors.white);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: t.accent.withValues(alpha: 0.28)),
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: t.backgroundTop,
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: Colors.white.withValues(alpha: 0.92),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: t.accent.withValues(alpha: 0.14)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.9),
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
        backgroundColor: Colors.white.withValues(alpha: 0.96),
        indicatorColor: t.accent.withValues(alpha: 0.18),
        elevation: 0,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: t.accent.withValues(alpha: 0.18),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: t.seed,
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

  @override
  void initState() {
    super.initState();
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
    return ValueListenableBuilder<SeasonTheme>(
      valueListenable: AppThemes.notifier,
      builder: (context, t, _) {
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [t.backgroundTop, t.backgroundBottom],
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(child: CustomPaint(painter: _MotifPainter(theme: t))),
              widget.child,
              IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _WeatherPainter(theme: t, frame: _frame),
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
    return ValueListenableBuilder<SeasonTheme>(
      valueListenable: AppThemes.notifier,
      builder: (context, t, _) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: t.accent.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(t.emblem, size: 14, color: t.accent),
              const SizedBox(width: 4),
              Text(
                t.badge,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.seed),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MotifPainter extends CustomPainter {
  _MotifPainter({required this.theme});

  final SeasonTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    // Belgilangan urug': naqsh har safar bir xil joyda turadi.
    final rnd = math.Random(7);
    final count = (size.width * size.height / 24000).clamp(16, 56).toInt();
    for (var i = 0; i < count; i++) {
      final center = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      final radius = 4 + rnd.nextDouble() * 9;
      final base = theme.motifColors[i % theme.motifColors.length];
      final color = base.withValues(alpha: 0.18 + rnd.nextDouble() * 0.22);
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
      ..strokeWidth = 1.6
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
      oldDelegate.theme.id != theme.id;
}

/// Jonli ob-havo: tushayotgan qor / yulduzchalar / gulbarglar va yuqorida
/// to'plangan qor qatlami. Bo'lim almashganda qatlam pastga surilib tushadi.
class _WeatherPainter extends CustomPainter {
  _WeatherPainter({required this.theme, required this.frame})
      : super(repaint: Listenable.merge([frame, AppThemes.sweepAt]));

  final SeasonTheme theme;
  final ValueNotifier<int> frame;

  static const double _sweepDuration = 1.6; // sekund
  static const double _growSeconds = 45; // qor qancha vaqtda to'liq to'planadi

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final now = AppThemes.weatherClock.elapsedMilliseconds / 1000.0;
    final since = now - AppThemes.sweepAt.value;
    if (theme.motif == MotifKind.snow) {
      _paintSnow(canvas, size, now, since);
    } else {
      _paintDrift(canvas, size, now);
    }
  }

  // ---------- Qish: qor ----------

  void _paintSnow(Canvas canvas, Size size, double now, double since) {
    final w = size.width;
    final h = size.height;
    final rnd = math.Random(11);
    final count = (w * h / 11000).clamp(45, 130).toInt();
    final span = h + 80;

    // 1. Tushayotgan qor parchalari (turli kattalik va tezlikda).
    for (var i = 0; i < count; i++) {
      final baseX = rnd.nextDouble() * w;
      final startY = rnd.nextDouble() * span;
      final speed = 26 + rnd.nextDouble() * 58;
      final radius = 1.4 + rnd.nextDouble() * 3.0;
      final sway = 10 + rnd.nextDouble() * 28;
      final phase = rnd.nextDouble() * math.pi * 2;
      final alpha = 0.55 + rnd.nextDouble() * 0.45;
      final y = ((startY + now * speed) % span) - 40;
      final x = baseX + math.sin(now * 0.9 + phase) * sway;
      _fluff(canvas, Offset(x, y), radius, alpha);
    }

    // 2. Yuqori chetda to'plangan qor qatlami (bo'limlar ustida).
    final double grow =
        ((since.isNaN ? 0.0 : since) / _growSeconds).clamp(0.0, 1.0).toDouble();
    final double sweepT = since.isNaN ? 99.0 : since;
    final sweeping = sweepT >= 0 && sweepT < _sweepDuration + 0.35;

    double heightAt(double x) {
      final u = x / w;
      final lump = 0.55 +
          0.27 * math.sin(u * 13.0 + 1.3) +
          0.13 * math.sin(u * 31.0 + 0.4) +
          0.05 * math.sin(u * 67.0 + 2.0);
      final double l = lump.clamp(0.12, 1.0).toDouble();
      return 3.5 + (8.0 + 30.0 * grow) * l;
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
      const steps = 28;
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

    // Qatlam ostidagi yumshoq soya (oq qor oq fonda ham ko'rinishi uchun).
    canvas.drawPath(
      bankPath(2.5),
      Paint()
        ..color = const Color(0xFF3B82F6).withValues(alpha: 0.16)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.drawPath(bankPath(0), Paint()..color = const Color(0xFFFFFFFF));
    // Qirradagi yengil ko'k soya.
    canvas.drawPath(
      bankPath(0),
      Paint()
        ..color = const Color(0xFFBFDBFE).withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // Supurish paytida qatlamdan uzilib tushayotgan qor bo'laklari.
    if (sweeping) {
      final clumpRnd = math.Random(29);
      for (var j = 0; j < 30; j++) {
        final px = (j + 0.5) / 30 * w + (clumpRnd.nextDouble() - 0.5) * 24;
        final double delay = (j / 30) * 0.28 + 0.12;
        final double lt = ((sweepT - delay) / 1.0).clamp(0.0, 1.0).toDouble();
        if (lt <= 0) continue;
        final py = lt * lt * (h + 130) + heightAt(px) + 2;
        _fluff(canvas, Offset(px, py), 2.2 + clumpRnd.nextDouble() * 2.6, 0.95);
      }
    }
  }

  /// Oq qor parchasi: yengil soya + oq yumshoq doira.
  void _fluff(Canvas canvas, Offset c, double r, double alpha) {
    canvas.drawCircle(
      c.translate(0.8, 1.2),
      r,
      Paint()
        ..color = const Color(0xFF3B82F6).withValues(alpha: 0.22 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
  }

  // ---------- Boshqa mavzular: sekin tushayotgan yulduzcha / gulbarg ----------

  void _paintDrift(Canvas canvas, Size size, double now) {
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
      final color = base.withValues(alpha: 0.25 + 0.35 * twinkle);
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
      oldDelegate.theme.id != theme.id;
}
