import "dart:convert";

import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../theme.dart";
import "../widgets/error_retry.dart";

/// AI o'qituvchi yordamchisi (Google Gemini, Supabase Edge Function orqali).
/// O'quvchi savol beradi, AI xatoni tushuntiradi va yechimni qadam-baqadam aytadi.
class AiScreen extends StatefulWidget {
  const AiScreen({
    super.key,
    required this.centerId,
    required this.profileId,
    required this.role,
  });

  final String centerId;
  final String profileId;
  final String role;

  @override
  State<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends State<AiScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  String? _chatId;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  static const _suggestions = [
    "Kasrlar bilan misol yechishga yordam ber",
    "Ingliz tilida Present Simple ni tushuntir",
    "Kvadrat tenglamani yechishni o'rgat",
    "Fizikada tezlik masalasini tushuntir",
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = Supabase.instance.client;
      var chat = await c
          .from("ai_chats")
          .select("id")
          .eq("profile_id", widget.profileId)
          .order("created_at", ascending: false)
          .limit(1)
          .maybeSingle();
      chat ??= await c
          .from("ai_chats")
          .insert({
            "center_id": widget.centerId,
            "profile_id": widget.profileId,
            "title": "AI suhbat",
          })
          .select("id")
          .single();
      final chatId = chat["id"].toString();
      final rows = await c
          .from("ai_messages")
          .select("id, role, content, created_at")
          .eq("chat_id", chatId)
          .order("created_at");
      if (!mounted) return;
      setState(() {
        _chatId = chatId;
        _messages = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _aiError(e);
        _loading = false;
      });
    }
  }

  String _aiError(Object e) {
    final raw = e.toString();
    final low = raw.toLowerCase();
    if (low.contains("gemini_api_key") ||
        low.contains("openai_api_key") ||
        low.contains("kaliti o'rnatilmagan") ||
        low.contains("not found") ||
        low.contains("404")) {
      return "AI yordamchi hali ulanmagan.\n\n"
          "Supabase Dashboard -> Edge Functions -> ai-chat funksiyasini joylashtiring va "
          "Secrets ga GEMINI_API_KEY (yoki OPENAI_API_KEY) qo'shing (README 6.2).";
    }
    if (low.contains("failed to fetch") || low.contains("functionexception") || low.contains("non-2xx")) {
      return "AI serveri javob bermadi.\n\n"
          "Supabase -> Edge Functions -> ai-chat joylashtirilganini va kalit qo'yilganini tekshiring (README 6.2).";
    }
    if (low.contains("failed host lookup") || low.contains("socketexception") || low.contains("clientexception")) {
      return "Internetga ulanib bo'lmadi. Aloqani tekshiring.";
    }
    return "AI xatosi: $raw";
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _controller.text).trim();
    if (text.isEmpty || _sending || _chatId == null) return;
    final c = Supabase.instance.client;
    setState(() {
      _sending = true;
      _error = null;
    });
    _controller.clear();
    final optimistic = {
      "id": "tmp-${DateTime.now().microsecondsSinceEpoch}",
      "role": "user",
      "content": text,
      "created_at": DateTime.now().toUtc().toIso8601String(),
    };
    setState(() => _messages = [..._messages, optimistic]);
    _scrollToEnd();
    try {
      await c.from("ai_messages").insert({
        "chat_id": _chatId,
        "role": "user",
        "content": text,
      });
      final payload = [
        for (final m in _messages)
          {
            "role": m["role"] == "assistant" ? "assistant" : "user",
            "content": (m["content"] ?? "").toString(),
          },
      ];
      final res = await c.functions.invoke("ai-chat", body: {"messages": payload});
      String? reply;
      final data = res.data;
      if (data is Map) {
        reply = data["reply"]?.toString();
      } else if (data is String) {
        try {
          final decoded = jsonDecode(data);
          if (decoded is Map) reply = decoded["reply"]?.toString();
        } catch (_) {}
      }
      if (reply == null || reply.trim().isEmpty) {
        throw Exception("AI javob qaytarmadi.");
      }
      await c.from("ai_messages").insert({
        "chat_id": _chatId,
        "role": "assistant",
        "content": reply,
      });
      if (!mounted) return;
      setState(() {
        _messages = [
          ..._messages,
          {
            "id": "tmp-a-${DateTime.now().microsecondsSinceEpoch}",
            "role": "assistant",
            "content": reply,
            "created_at": DateTime.now().toUtc().toIso8601String(),
          },
        ];
        _sending = false;
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages = _messages.where((m) => m["id"] != optimistic["id"]).toList();
        _sending = false;
        _error = _aiError(e);
      });
      _controller.text = text;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("AI yordamchi", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(
                      "Tushunmagan mavzuni so'rang: AI xatoni tushuntiradi va qadam-baqadam yechadi.",
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SeasonBadge(),
            ],
          ),
        ),
        Expanded(
          child: _error != null && _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.smart_toy_outlined, size: 44, color: theme.colorScheme.primary),
                        const SizedBox(height: 12),
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 14),
                        FilledButton(onPressed: _init, child: const Text("Qayta urinish")),
                      ],
                    ),
                  ),
                )
              : _messages.isEmpty
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const EmptyNote(text: "Savolingizni yozing. Masalan: \"5/6 + 1/3 ni qanday qo'shaman?\""),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _suggestions
                              .map((s) => ActionChip(label: Text(s), onPressed: () => _send(s)))
                              .toList(),
                        ),
                      ],
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      itemCount: _messages.length + (_sending ? 1 : 0),
                      itemBuilder: (context, i) {
                        if (i == _messages.length) {
                          return const Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: EdgeInsets.all(10),
                              child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                            ),
                          );
                        }
                        final m = _messages[i];
                        final mine = m["role"] == "user";
                        return Align(
                          alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.sizeOf(context).width * 0.82,
                            ),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            decoration: BoxDecoration(
                              color: mine
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.surface.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(14),
                              border: mine
                                  ? null
                                  : Border.all(color: theme.colorScheme.outlineVariant),
                            ),
                            child: SelectableText(
                              (m["content"] ?? "").toString(),
                              style: TextStyle(
                                color: mine ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
                                height: 1.35,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
        ),
        if (_error != null && _messages.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Text(_error!, style: TextStyle(color: theme.colorScheme.error, fontSize: 12)),
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 12),
          color: theme.colorScheme.surface.withValues(alpha: 0.9),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  minLines: 1,
                  maxLines: 4,
                  enabled: !_sending,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: const InputDecoration(hintText: "Savolingizni yozing..."),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _send(),
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
