import "package:flutter/material.dart";
import "package:flutter/services.dart";

import "../support.dart";
import "../theme.dart";

/// "Biz bilan bog'lanish" sahifasi: aloqa ma'lumotlari va ko'p uchraydigan savollar.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  Future<void> _copy(BuildContext context, String label, String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("$label nusxalandi")),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Yordam va aloqa")),
      body: SeasonBackground(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              "Ilova yoki davomat bo'yicha muammo chiqsa, biz bilan quyidagicha bog'laning.",
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            _ContactCard(
              icon: Icons.phone_outlined,
              label: "Telefon",
              value: SupportInfo.phone,
              onCopy: () => _copy(context, "Telefon", SupportInfo.phone),
            ),
            _ContactCard(
              icon: Icons.email_outlined,
              label: "Email",
              value: SupportInfo.email,
              onCopy: () => _copy(context, "Email", SupportInfo.email),
            ),
            _ContactCard(
              icon: Icons.send_outlined,
              label: "Telegram",
              value: SupportInfo.telegram,
              onCopy: () => _copy(context, "Telegram", SupportInfo.telegram),
            ),
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.schedule_outlined),
                title: const Text("Ish vaqti"),
                subtitle: Text(SupportInfo.workingHours),
              ),
            ),
            const SizedBox(height: 16),
            Text("Ko'p so'raladigan savollar", style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            const _Faq(
              q: "Breloq (NFC karta) turniketda ishlamayapti",
              a: "1) Breloqni turniketning ko'rsatilgan joyiga yaqin tutib 1-2 sekund ushlab turing.\n"
                  "2) Direktor \"O'quvchilar\" bo'limida breloq UID raqami to'g'ri biriktirilganini tekshirsin.\n"
                  "3) Breloq yangi bo'lsa: turniketda o'qitib, so'ng ilovada o'quvchi kartasiga \"Yangi karta\" dan tanlang.\n"
                  "4) Breloq yo'qolgan bo'lsa, direktorga ayting — u boshqa breloqni biriktiradi.",
            ),
            const _Faq(
              q: "Ota-onaga Telegram xabar kelmayapti",
              a: "1) Ota-ona botda /boglash orqali farzandini bog'lagan bo'lishi kerak.\n"
                  "2) Botda /sozlamalar da xabarlar yoqilganini tekshiring.\n"
                  "3) Turniketda kirish/chiqish yozilganini \"Bosh sahifa\" dagi jonli davomatdan ko'ring.\n"
                  "4) Bot ishlamayotgan bo'lsa, texnik yordamga murojaat qiling.",
            ),
            const _Faq(
              q: "Parolni esdan chiqardim",
              a: "Direktor yoki markaz egasi Supabase boshqaruv panelidagi Authentication -> Users bo'limidan parolni tiklab beradi. "
                  "O'quvchi hisobini direktor yaratadi.",
            ),
            const _Faq(
              q: "Ilova eski ko'rinishda qolib ketdi",
              a: "Brauzerda sahifani yangilang (Ctrl+F5). Telefonda ilovani yopib, qayta oching. "
                  "Yangilanish saytga joylangach, ilova uni o'zi oladi.",
            ),
            const _Faq(
              q: "AI yordamchi javob bermayapti",
              a: "AI yordamchi internet talab qiladi. Agar \"AI sozlanmagan\" degan xabar chiqsa, markaz egasi AI kalitini o'rnatishi kerak.",
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                "${SupportInfo.appName} — o'quv markazi davomat tizimi",
                style: theme.textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onCopy,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(label),
        subtitle: SelectableText(value),
        trailing: IconButton(
          tooltip: "Nusxalash",
          icon: const Icon(Icons.copy_outlined),
          onPressed: onCopy,
        ),
      ),
    );
  }
}

class _Faq extends StatelessWidget {
  const _Faq({required this.q, required this.a});

  final String q;
  final String a;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
        title: Text(q, style: const TextStyle(fontWeight: FontWeight.w600)),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(a)],
      ),
    );
  }
}
