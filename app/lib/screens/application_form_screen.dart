import "package:flutter/material.dart";
import "package:supabase_flutter/supabase_flutter.dart";

import "../errors.dart";
import "../theme.dart";

class _CenterOption {
  const _CenterOption(this.id, this.name);

  final String id;
  final String name;
}

/// Mehmon (ota-ona) uchun ariza: markazga yozilish uchun so'rov qoldiradi.
/// Kirish talab qilinmaydi.
class ApplicationFormScreen extends StatefulWidget {
  const ApplicationFormScreen({super.key});

  @override
  State<ApplicationFormScreen> createState() => _ApplicationFormScreenState();
}

class _ApplicationFormScreenState extends State<ApplicationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _child = TextEditingController();
  final _year = TextEditingController();
  final _note = TextEditingController();
  List<_CenterOption> _centers = [];
  String? _centerId;
  bool _loadingCenters = true;
  bool _sending = false;
  String? _error;
  String? _done;

  @override
  void initState() {
    super.initState();
    _loadCenters();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _child.dispose();
    _year.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadCenters() async {
    try {
      final rows = await Supabase.instance.client.rpc("list_public_centers");
      final list = (rows as List)
          .map((r) => _CenterOption(r["id"].toString(), r["name"].toString()))
          .toList();
      if (!mounted) return;
      setState(() {
        _centers = list;
        if (list.length == 1) _centerId = list.first.id;
        _loadingCenters = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loadingCenters = false;
      });
    }
  }

  Future<void> _submit() async {
    if (_sending) return;
    if (!_formKey.currentState!.validate()) return;
    if (_centerId == null) {
      setState(() => _error = "Markazni tanlang.");
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _error = null;
      _done = null;
    });
    try {
      final year = int.tryParse(_year.text.trim());
      await Supabase.instance.client.rpc("submit_application", params: {
        "p_center_id": _centerId,
        "p_full_name": _name.text.trim(),
        "p_phone": _phone.text.trim(),
        "p_child_name": _child.text.trim(),
        "p_child_birth_year": year,
        "p_note": _note.text.trim().isEmpty ? null : _note.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _done = "Arizangiz qabul qilindi. Markaz xodimi siz bilan tez orada bog'lanadi.";
        _name.clear();
        _phone.clear();
        _child.clear();
        _year.clear();
        _note.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Ariza qoldirish")),
      body: SeasonBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        "O'quv markaziga yozilish uchun ariza",
                        style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        "Formani to'ldiring. Markaz direktor arizani ko'rib, siz bilan bog'lanadi.",
                      ),
                      const SizedBox(height: 16),
                      if (_loadingCenters)
                        const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                      else if (_centers.isEmpty)
                        const Card(
                          child: Padding(
                            padding: EdgeInsets.all(16),
                            child: Text("Hozircha markaz ro'yxatga olinmagan. Keyinroq urinib ko'ring."),
                          ),
                        )
                      else ..._buildForm(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildForm() {
    final theme = Theme.of(context);
    return [
      if (_centers.length > 1) ...[
        DropdownButtonFormField<String>(
          initialValue: _centerId,
          decoration: const InputDecoration(labelText: "Markaz"),
          items: _centers
              .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
              .toList(),
          onChanged: (v) => setState(() => _centerId = v),
        ),
        const SizedBox(height: 12),
      ] else ...[
        Card(
          child: ListTile(
            leading: const Icon(Icons.business_outlined),
            title: const Text("Markaz"),
            subtitle: Text(_centers.first.name),
          ),
        ),
        const SizedBox(height: 12),
      ],
      TextFormField(
        controller: _name,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: "Ota-ona F.I.Sh"),
        validator: (v) => (v == null || v.trim().length < 3) ? "Ism va familiyani kiriting" : null,
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        decoration: const InputDecoration(labelText: "Telefon raqam", hintText: "+998 90 123 45 67"),
        validator: (v) => (v == null || v.trim().length < 7) ? "Telefon raqamni kiriting" : null,
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _child,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(labelText: "Farzandning F.I.Sh"),
        validator: (v) => (v == null || v.trim().length < 3) ? "Farzand ismini kiriting" : null,
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _year,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: "Tug'ilgan yil (ixtiyoriy)", hintText: "Masalan: 2012"),
      ),
      const SizedBox(height: 12),
      TextFormField(
        controller: _note,
        maxLines: 3,
        decoration: const InputDecoration(labelText: "Qo'shimcha izoh (ixtiyoriy)", hintText: "Qaysi fan, qaysi sinf..."),
      ),
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
      ],
      if (_done != null) ...[
        const SizedBox(height: 12),
        Card(
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.check_circle_outline),
                const SizedBox(width: 10),
                Expanded(child: Text(_done!)),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: 18),
      FilledButton(
        onPressed: _sending ? null : _submit,
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
        child: _sending
            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
            : const Text("Arizani yuborish"),
      ),
    ];
  }
}
