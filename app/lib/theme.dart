import "dart:math" as math;

import "package:flutter/material.dart";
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

/// Barcha ekranlar foni: mavzu gradienti va naqshlari (qishda qor, bayramda yulduz).
class SeasonBackground extends StatelessWidget {
  const SeasonBackground({super.key, required this.child});

  final Widget child;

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
              child,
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
