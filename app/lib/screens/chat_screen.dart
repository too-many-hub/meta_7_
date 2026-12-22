import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../format.dart";
import "../widgets/error_retry.dart";

class _Contact {
  const _Contact({required this.id, required this.name, required this.subtitle});

  final String id;
  final String name;
  final String subtitle;
}

/// Maxfiy chat: o'quvchi faqat o'z o'qituvchisi bilan, o'qituvchi faqat
/// o'z o'quvchilari bilan yozishadi. Xabarlarni boshqa hech kim ko'rmaydi (RLS).
class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.centerId,
    required this.profileId,
    required this.role,
  });

  final String centerId;
  final String profileId;
  final String role;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  List<_Contact> _contacts = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final c = Supabase.instance.client;
      final contacts = <_Contact>[];
      if (widget.role == "student") {
        final groups = await c.from("groups").select("teacher_id");
        final ids = groups
            .map((g) => g["teacher_id"]?.toString())
            .where((v) => v != null && v.isNotEmpty)
            .cast<String>()
            .toSet()
            .toList();
        if (ids.isNotEmpty) {
          final teachers = await c.from("profiles").select("id, full_name").inFilter("id", ids);
          for (final t in teachers) {
            contacts.add(_Contact(
              id: t["id"].toString(),
              name: (t["full_name"] ?? "").toString().isEmpty ? "O'qituvchi" : t["full_name"].toString(),
              subtitle: "O'qituvchi",
            ));
          }
        }
      } else if (widget.role == "teacher") {
        final students = await c
            .from("students")
            .select("profile_id, full_name")
            .not("profile_id", "is", null)
            .order("full_name");
        for (final s in students) {
          contacts.add(_Contact(
            id: s["profile_id"].toString(),
            name: s["full_name"]?.toString() ?? "",
            subtitle: "O'quvchi",
          ));
        }
      } else {
        final profiles = await c
            .from("profiles")
            .select("id, full_name, role")
            .eq("center_id", widget.centerId)
            .neq("id", widget.profileId)
            .order("full_name");
        for (final p in profiles) {
          contacts.add(_Contact(
            id: p["id"].toString(),
            name: (p["full_name"] ?? "").toString().isEmpty ? "Foydalanuvchi" : p["full_name"].toString(),
            subtitle: roleLabel(p["role"]?.toString() ?? ""),
          ));
        }
      }
      if (!mounted) return;
      setState(() {
        _contacts = contacts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  void _open(_Contact contact) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _ChatThreadScreen(
          centerId: widget.centerId,
          me: widget.profileId,
          other: contact,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorRetry(message: _error!, onRetry: _load);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text("Chat", style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            widget.role == "student"
                ? "O'qituvchingizga savol yozing. Xabarni faqat o'zingiz va o'qituvchi ko'radi."
                : "Tanlang va yozishingiz mumkin. Xabarlar maxfiy.",
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (_contacts.isEmpty)
            EmptyNote(
              text: widget.role == "student"
                  ? "Sizga hali o'qituvchi biriktirilmagan."
                  : "Hozircha bog'lanish uchun hisob yo'q. O'quvchi hisobini ro'yxatdan o'tkazing va uning profilini o'quvchiga bog'lang.",
            )
          else
            ..._contacts.map(
              (p) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(p.name.isEmpty ? "?" : p.name.characters.first.toUpperCase()),
                  ),
                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(p.subtitle),
                  trailing: const Icon(Icons.chat_bubble_outline),
                  onTap: () => _open(p),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChatThreadScreen extends StatefulWidget {
  const _ChatThreadScreen({
    required this.centerId,
    required this.me,
    required this.other,
  });

  final String centerId;
  final String me;
  final _Contact other;

  @override
  State<_ChatThreadScreen> createState() => _ChatThreadScreenState();
}

class _ChatThreadScreenState extends State<_ChatThreadScreen> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    _load();
    _subscribe();
  }

  void _subscribe() {
    final c = Supabase.instance.client;
    final channel = c.channel("chat-${widget.me}-${widget.other.id}");
    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: "public",
      table: "messages",
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: "center_id",
        value: widget.centerId,
      ),
      callback: (_) {
        if (mounted) _load(silent: true);
      },
    );
    channel.subscribe();
    _channel = channel;
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) Supabase.instance.client.removeChannel(channel);
    _controller.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final c = Supabase.instance.client;
      final rows = await c
          .from("messages")
          .select("id, sender_id, receiver_id, body, created_at, read_at")
          .or("and(sender_id.eq.${widget.me},receiver_id.eq.${widget.other.id}),"
              "and(sender_id.eq.${widget.other.id},receiver_id.eq.${widget.me})")
          .order("created_at");
      // O'qilmagan xabarlarni o'qilgan deb belgilaymiz.
      final unread = rows
          .where((m) => m["receiver_id"] == widget.me && m["read_at"] == null)
          .map((m) => m["id"])
          .toList();
      if (unread.isNotEmpty) {
        try {
          await c
              .from("messages")
              .update({"read_at": DateTime.now().toUtc().toIso8601String()})
              .inFilter("id", unread);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _messages = List<Map<String, dynamic>>.from(rows);
        _loading = false;
        _error = null;
      });
      _scrollToEnd();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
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

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    _controller.clear();
    try {
      await Supabase.instance.client.from("messages").insert({
        "center_id": widget.centerId,
        "sender_id": widget.me,
        "receiver_id": widget.other.id,
        "body": text,
      });
      await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _controller.text = text;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(widget.other.name)),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ErrorRetry(message: _error!, onRetry: _load)
                      : _messages.isEmpty
                          ? const EmptyNote(text: "Hozircha xabar yo'q. Birinchi xabarni yozing.")
                          : ListView.builder(
                              controller: _scroll,
                              padding: const EdgeInsets.all(12),
                              itemCount: _messages.length,
                              itemBuilder: (context, i) {
                                final m = _messages[i];
                                final mine = m["sender_id"] == widget.me;
                                return Align(
                                  alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                                  child: Container(
                                    constraints: BoxConstraints(
                                      maxWidth: MediaQuery.sizeOf(context).width * 0.78,
                                    ),
                                    margin: const EdgeInsets.only(bottom: 8),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: mine
                                          ? theme.colorScheme.primary
                                          : theme.colorScheme.surface.withValues(alpha: 0.95),
                                      borderRadius: BorderRadius.circular(14),
                                      border: mine
                                          ? null
                                          : Border.all(color: theme.colorScheme.outlineVariant),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        SelectableText(
                                          (m["body"] ?? "").toString(),
                                          style: TextStyle(
                                            color: mine
                                                ? theme.colorScheme.onPrimary
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          fmtTime(m["created_at"]),
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: mine
                                                ? theme.colorScheme.onPrimary.withValues(alpha: 0.75)
                                                : theme.colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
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
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(hintText: "Xabar yozing..."),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
