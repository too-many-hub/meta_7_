import "dart:async";
import "dart:convert";

import "package:camera/camera.dart";
import "package:face_detection_tflite/face_detection_tflite.dart";
import "package:flutter/foundation.dart";
import "package:flutter/material.dart";
import "package:shared_preferences/shared_preferences.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../theme.dart";

/// Eshik oldidagi planshet rejimi: NFC tegishdan keyin o'quvchi yuzini
/// kamerada tekshiradi. 2 daqiqada tasdiqlanmasa yozuv avtomatik bekor qilinadi.
class FaceKioskScreen extends StatefulWidget {
  const FaceKioskScreen({
    super.key,
    required this.centerId,
    required this.role,
  });

  final String centerId;
  final String role;

  @override
  State<FaceKioskScreen> createState() => _FaceKioskScreenState();
}

class _LiveCapture {
  const _LiveCapture(this.face, this.bytes);

  final Face face;
  final Uint8List bytes;
}

class _FaceKioskScreenState extends State<FaceKioskScreen> {
  static const _bucket = "student-faces";
  static const _threshold = 0.34;

  CameraController? _camera;
  FaceDetector? _detector;
  RealtimeChannel? _channel;
  Timer? _timer;
  bool _initializing = true;
  String? _initError;
  String _status = "Kamera tayyor. O'quvchi breloqni tekkizsin.";
  bool _unsupported = false;

  Map<String, dynamic>? _pending;
  DateTime? _deadline;
  DateTime? _autoRetryAt;
  int _leftSeconds = 120;
  bool _verifying = false;
  bool _resultOk = false;
  int _pollCount = 0;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _unsupported = true;
      _initializing = false;
      _status =
          "Yuz bilan tekshirish faqat Android planshetda ishlaydi. "
          "Veb brauzerdan foydalanayotganda o'quvchini \"Davomat\" bo'limida qo'lda tekshiring.";
      return;
    }
    _init();
    _subscribe();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  Future<void> _init() async {
    try {
      if (mounted) {
        setState(() => _status = "Yuz modeli yuklanmoqda. Biroz kuting...");
      }
      final models = FaceModels.download();
      final files = FaceDetector.modelFilesFor(
        model: FaceDetectionModel.frontCamera,
        withEmbedding: true,
      );
      final missing = await models.missing(files);
      if (missing.isNotEmpty) {
        await models.download(files);
      }
      final detector = await FaceDetector.create(
        models: models,
        model: FaceDetectionModel.frontCamera,
        minScore: 0.6,
        minFaceSize: 0.15,
      );
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw Exception("Kamera topilmadi");
      }
      final front = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        front,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        await detector.dispose();
        return;
      }
      setState(() {
        _detector = detector;
        _camera = controller;
        _initializing = false;
        _initError = null;
        _status = "Kamera tayyor. O'quvchi breloqni tekkizsin.";
      });
      _pollPending();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initError = "Kamera yoki yuz modelini ishga tushirib bo'lmadi: $e";
        _status = "Kamera ishlamadi. Xodim \"Davomat\" bo'limidan tekshirsin.";
      });
    }
  }

  void _subscribe() {
    final c = Supabase.instance.client;
    final channel = c.channel("center-${widget.centerId}-face-kiosk");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: "public",
      table: "attendance",
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: "center_id",
        value: widget.centerId,
      ),
      callback: (_) {
        if (mounted && !_verifying) _pollPending();
      },
    );
    channel.subscribe();
    _channel = channel;
  }

  void _onTick() {
    if (!mounted) return;
    final deadline = _deadline;
    if (deadline != null) {
      final left = deadline.difference(DateTime.now()).inSeconds;
      if (left <= 0 && _pending != null && !_verifying) {
        final name = _studentOf(_pending!)?["full_name"]?.toString() ?? "O'quvchi";
        setState(() {
          _pending = null;
          _deadline = null;
          _leftSeconds = 0;
          _autoRetryAt = null;
          _status = "⏱ $name — vaqt tugadi. Yozuv avtomatik bekor qilinadi.";
        });
      } else if (left != _leftSeconds) {
        setState(() => _leftSeconds = left < 0 ? 0 : left);
      }
    }
    _pollCount++;
    if (_pending == null && _pollCount % 2 == 0 && !_initializing) {
      _pollPending();
    } else if (_pending != null && !_verifying) {
      final retryAt = _autoRetryAt;
      if (retryAt != null && DateTime.now().isAfter(retryAt)) {
        _autoRetryAt = null;
        _verify(_pending!);
      }
    }
  }

  Future<void> _pollPending() async {
    if (_verifying || _initializing || kIsWeb) return;
    try {
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final rows = await Supabase.instance.client
          .from("attendance")
          .select(
              "id, kind, scanned_at, verification_status, verify_deadline, verification_attempts, students(full_name, face_photo_path)")
          .eq("center_id", widget.centerId)
          .inFilter("verification_status", ["pending", "no_photo"])
          .isFilter("voided_at", null)
          .gt("verify_deadline", nowIso)
          .order("scanned_at", ascending: false)
          .limit(1);
      if (!mounted || _verifying) return;
      if (rows.isEmpty) {
        if (_pending != null && !_resultOk) {
          setState(() {
            _pending = null;
            _deadline = null;
            _leftSeconds = 120;
            _autoRetryAt = null;
            _status = "Kamera tayyor. O'quvchi breloqni tekkizsin.";
          });
        }
        return;
      }
      final row = Map<String, dynamic>.from(rows.first);
      final id = row["id"].toString();
      if (_pending != null && _pending!["id"].toString() == id) {
        return;
      }
      final deadline = DateTime.tryParse(
          (row["verify_deadline"] ?? "").toString().replaceFirst("Z", "+00:00"));
      setState(() {
        _pending = row;
        _deadline = deadline?.toLocal();
        _leftSeconds = deadline == null
            ? 120
            : deadline.difference(DateTime.now().toUtc()).inSeconds.clamp(0, 120);
        _autoRetryAt = DateTime.now();
        _resultOk = false;
        _status = "Shaxs tekshirilmoqda...";
      });
      _verify(row);
    } catch (_) {
      // Keyingi timer tekshiruvida qayta urinamiz.
    }
  }

  Map<String, dynamic>? _studentOf(Map<String, dynamic> row) {
    final s = row["students"];
    if (s is Map) return Map<String, dynamic>.from(s);
    return null;
  }

  Future<Float32List?> _referenceEmbedding(
    FaceDetector detector,
    String path,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = "face_emb_v3_$path";
    final cached = prefs.getString(key);
    if (cached != null && cached.isNotEmpty) {
      try {
        final raw = base64Decode(cached);
        if (raw.length == 256 * 4) {
          final out = Float32List(256);
          final bd = ByteData.sublistView(raw);
          for (var i = 0; i < 256; i++) {
            out[i] = bd.getFloat32(i * 4, Endian.host);
          }
          return out;
        }
      } catch (_) {
        // Kesh buzilgan bo'lsa, rasmni qaytadan yuklaymiz.
      }
    }
    final bytes = await Supabase.instance.client.storage
        .from(_bucket)
        .download(path);
    final faces = await detector.detectFacesFromBytes(
      bytes,
      mode: FaceDetectionMode.full,
    );
    if (faces.isEmpty) {
      throw Exception(
        "O'quvchining yuz rasmi noto'g'ri: rasmda yuz topilmadi. Administrator rasmni yangilasin.",
      );
    }
    final refFace = faces.reduce(
      (a, b) => a.widthFraction >= b.widthFraction ? a : b,
    );
    final embedding = await detector.getFaceEmbedding(refFace, bytes);
    final raw = embedding.buffer.asUint8List(
      embedding.offsetInBytes,
      embedding.lengthInBytes,
    );
    await prefs.setString(key, base64Encode(raw));
    return embedding;
  }

  Future<_LiveCapture?> _captureLive(
    FaceDetector detector,
    CameraController camera,
    DateTime? deadline, {
    void Function(String note)? onDiag,
  }) async {
    final end = DateTime.now().add(const Duration(seconds: 6));
    var sawOpen = false;
    var sawClosed = false;
    var bestEye = -1.0;
    Uint8List? bestBytes;
    Face? bestFace;
    var note = "yuz topilmadi";

    while (mounted &&
        DateTime.now().isBefore(end) &&
        (deadline == null || DateTime.now().isBefore(deadline))) {
      if (_pending == null) return null;
      final file = await camera.takePicture();
      final bytes = await file.readAsBytes();
      final faces = await detector.detectFacesFromBytes(
        bytes,
        mode: FaceDetectionMode.full,
      );
      if (faces.isNotEmpty) {
        final f = faces.reduce(
          (a, b) => a.widthFraction >= b.widthFraction ? a : b,
        );
        final leftOpen = f.leftEyeOpenProbability;
        final rightOpen = f.rightEyeOpenProbability;
        final hasEye = leftOpen != null && rightOpen != null;
        final eye = hasEye ? (leftOpen + rightOpen) / 2 : 1.0;
        note = "yuzlar: ${faces.length}, kenglik: ${f.widthFraction.toStringAsFixed(2)}, "
            "ko'z: ${hasEye ? eye.toStringAsFixed(2) : "yo'q"}";
        if (f.widthFraction >= 0.10) {
          if (!hasEye || eye >= 0.5) sawOpen = true;
          if (hasEye && eye <= 0.45) sawClosed = true;
          if (eye > bestEye) {
            bestEye = eye;
            bestBytes = bytes;
            bestFace = f;
          }
          if (sawOpen && sawClosed && bestBytes != null && bestFace != null) {
            return _LiveCapture(bestFace, bestBytes);
          }
        }
      }
      await Future.delayed(const Duration(milliseconds: 220));
    }
    onDiag?.call(note);
    // Ko'z yumib-ochish aniqlanmasa ham, ochiq ko'zli kadr bo'lsa solishtiramiz.
    if (bestFace != null && bestBytes != null && sawOpen) {
      return _LiveCapture(bestFace, bestBytes);
    }
    return null;
  }

  Future<void> _verify(Map<String, dynamic> row) async {
    if (_verifying || !mounted) return;
    final detector = _detector;
    final camera = _camera;
    final student = _studentOf(row);
    final name = student?["full_name"]?.toString() ?? "O'quvchi";
    final photoPath = (student?["face_photo_path"] ?? "").toString().trim();

    if (photoPath.isEmpty) {
      setState(() {
        _status =
            "$name uchun yuz rasmi yuklanmagan. Administrator \"O'quvchilar\" bo'limida rasm qo'shsin. "
            "2 daqiqada tasdiqlanmasa yozuv bekor qilinadi.";
        _verifying = false;
        _autoRetryAt = null;
      });
      return;
    }
    if (detector == null || camera == null) {
      setState(() {
        _status = "Kamera tayyor emas.";
        _verifying = false;
        _autoRetryAt = null;
      });
      return;
    }

    setState(() {
      _verifying = true;
      _resultOk = false;
      _status = "$name — kameraga qarang va ko'zingizni bir marta yumib-oching.";
    });
    var retry = false;
    var diag = "";
    try {
      final reference = await _referenceEmbedding(detector, photoPath);
      if (reference == null) throw Exception("Rasm o'qilmadi");
      final capture = await _captureLive(
        detector,
        camera,
        _deadline,
        onDiag: (n) => diag = n,
      );
      if (capture == null) {
        if (!mounted) return;
        setState(() {
          _verifying = false;
          _status = "Yuz ko'rinmadi. Kameraga to'g'ri qarang va ko'zingizni yumib-oching."
              "${diag.isEmpty ? "" : " ($diag)"}";
          _autoRetryAt = DateTime.now().add(const Duration(seconds: 1));
        });
        return;
      }
      final live = await detector.getFaceEmbedding(capture.face, capture.bytes);
      final similarity = FaceDetector.compareFaces(reference, live);
      final score = similarity.toStringAsFixed(2);
      final res = await Supabase.instance.client.rpc(
        "verify_attendance",
        params: {
          "p_attendance_id": row["id"],
          "p_matched": similarity >= _threshold,
          "p_score": similarity,
        },
      );
      final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      final status = map["status"]?.toString();
      if (!mounted) return;
      if (status == "ok") {
        setState(() {
          _verifying = false;
          _pending = null;
          _deadline = null;
          _autoRetryAt = null;
          _resultOk = true;
          _status = "✅ $name tasdiqlandi. Xush kelibsiz!";
        });
        return;
      }
      if (status == "retry") {
        final left = int.tryParse((map["attempts_left"] ?? 1).toString()) ?? 1;
        setState(() {
          _verifying = false;
          _status = "❌ Yuz mos kelmadi (o'xshashlik: $score, kerak $_threshold). "
              "Qayta urinib ko'ring ($left urinish qoldi).";
          _autoRetryAt = DateTime.now().add(const Duration(seconds: 1));
        });
        return;
      }
      if (status == "voided") {
        setState(() {
          _verifying = false;
          _pending = null;
          _deadline = null;
          _autoRetryAt = null;
          _resultOk = false;
          _status = "⛔ $name — shaxs tasdiqlanmadi (o'xshashlik: $score). "
              "Yozuv avtomatik bekor qilindi.";
        });
        return;
      }
      if (status == "expired") {
        setState(() {
          _verifying = false;
          _pending = null;
          _deadline = null;
          _autoRetryAt = null;
          _status = "⏱ Vaqt tugadi. Yozuv avtomatik bekor qilindi.";
        });
        return;
      }
      if (status == "error" && map["message"] == "already_voided") {
        setState(() {
          _verifying = false;
          _pending = null;
          _deadline = null;
          _autoRetryAt = null;
          _status = "Yozuv allaqachon bekor qilingan.";
        });
        return;
      }
      retry = true;
      setState(() {
        _verifying = false;
        _status = "❌ Tekshirib bo'lmadi. Qayta urinib ko'ring.";
        _autoRetryAt = DateTime.now().add(const Duration(seconds: 1));
      });
    } catch (e) {
      if (!mounted) return;
      retry = true;
      setState(() {
        _verifying = false;
        _status = "Tekshirib bo'lmadi: $e";
        _autoRetryAt = DateTime.now().add(const Duration(seconds: 2));
      });
    } finally {
      if (retry && mounted && _pending != null && _deadline != null) {
        if (!DateTime.now().isBefore(_deadline!)) {
          setState(() {
            _autoRetryAt = null;
            _status = "⏱ Vaqt tugadi. Yozuv tez orada bekor qilinadi.";
          });
        }
      }
    }
  }

  Future<void> _manualVerify() async {
    final row = _pending;
    if (row == null || _verifying) return;
    setState(() {
      _verifying = true;
      _status = "Xodim tasdig'i yuborilmoqda...";
    });
    try {
      final res = await Supabase.instance.client.rpc(
        "verify_attendance",
        params: {
          "p_attendance_id": row["id"],
          "p_matched": true,
          "p_score": 1.0,
        },
      );
      final map = res is Map ? Map<String, dynamic>.from(res) : <String, dynamic>{};
      if (!mounted) return;
      if (map["status"] == "ok") {
        final name = _studentOf(row)?["full_name"]?.toString() ?? "O'quvchi";
        setState(() {
          _pending = null;
          _deadline = null;
          _verifying = false;
          _resultOk = true;
          _status = "✅ $name xodim tomonidan tasdiqlandi.";
        });
      } else {
        setState(() {
          _verifying = false;
          _status = "Tasdiqlab bo'lmadi: ${map["message"] ?? "xato"}";
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _status = errorText(e);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    final channel = _channel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    final camera = _camera;
    if (camera != null) unawaited(camera.dispose());
    final detector = _detector;
    if (detector != null) unawaited(detector.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final student = _pending == null ? null : _studentOf(_pending!);
    final name = student?["full_name"]?.toString() ?? "";
    final isIn = _pending?["kind"] == "in";
    final statusColor = _resultOk
        ? Colors.green.shade700
        : (_pending != null ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant);

    return Scaffold(
      appBar: AppBar(title: const Text("Yuz bilan tasdiqlash")),
      body: SeasonBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              "Planshet eshik oldida turadi. O'quvchi breloqni tekkizadi va kamera yuzini tekshiradi. "
              "2 daqiqada tasdiqlanmasa yoki yuz 3 marta mos kelmasa yozuv avtomatik bekor qilinadi.",
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    if (_pending != null) ...[
                      Text(
                        name.isEmpty ? "O'quvchi" : name,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isIn ? "Kirish" : "Chiqish",
                        style: TextStyle(
                          color: isIn ? Colors.green.shade700 : Colors.orange.shade800,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Qolgan vaqt: ${_leftSeconds ~/ 60}:${(_leftSeconds % 60).toString().padLeft(2, "0")}",
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (_unsupported)
                      const Padding(
                        padding: EdgeInsets.all(24),
                        child: Icon(Icons.camera_alt_outlined, size: 72),
                      )
                    else if (_initializing)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      )
                    else if (_initError == null && _camera != null)
                      AspectRatio(
                        aspectRatio: 1 / 1,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: CameraPreview(_camera!),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Icon(Icons.no_photography_outlined,
                                size: 56, color: theme.colorScheme.error),
                            const SizedBox(height: 8),
                            Text(
                              _initError ?? "Kamera topilmadi.",
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _status,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleSmall?.copyWith(color: statusColor),
                      ),
                    ),
                    if (_pending != null && !_verifying) ...[
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _manualVerify,
                        icon: const Icon(Icons.verified_user_outlined),
                        label: const Text("Xodim ko'rib tasdiqladi (zaxira)"),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              "Eslatma: yuz rasmi \"O'quvchilar\" bo'limida har bir o'quvchiga yuklanishi kerak. "
              "Rasm bo'lmasa, yozuv 2 daqiqadan keyin bekor qilinadi.",
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
