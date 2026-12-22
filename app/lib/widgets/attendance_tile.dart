import "package:flutter/material.dart";

import "../format.dart";

class AttendanceTile extends StatelessWidget {
  const AttendanceTile({
    super.key,
    required this.name,
    required this.kind,
    required this.scannedAt,
    this.voided = false,
    this.voidReason,
    this.onVoid,
  });

  factory AttendanceTile.fromRow(
    Map<String, dynamic> row, {
    VoidCallback? onVoid,
  }) {
    final student = row["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    return AttendanceTile(
      name: name,
      kind: row["kind"]?.toString(),
      scannedAt: row["scanned_at"],
      voided: row["voided_at"] != null,
      voidReason: row["void_reason"]?.toString(),
      onVoid: onVoid,
    );
  }

  final String name;
  final String? kind;
  final dynamic scannedAt;
  final bool voided;
  final String? voidReason;
  final VoidCallback? onVoid;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIn = kind == "in";
    final isOut = kind == "out";
    final label = isIn ? "Kirdi" : (isOut ? "Chiqdi" : "—");
    final color = voided
        ? theme.colorScheme.onSurfaceVariant
        : (isIn
            ? Colors.green.shade700
            : (isOut ? Colors.orange.shade800 : Colors.grey.shade700));
    final bg = voided
        ? theme.colorScheme.surfaceContainerHighest
        : (isIn
            ? Colors.green.shade50
            : (isOut ? Colors.orange.shade50 : Colors.grey.shade200));
    final reason = (voidReason ?? "").trim();
    final subtitle = voided
        ? (reason.isEmpty ? "Bekor qilindi" : "Bekor qilindi. Sabab: $reason")
        : (name.isEmpty ? null : label);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: bg,
          child: Icon(voided ? Icons.block : (isIn ? Icons.login : Icons.logout), color: color),
        ),
        title: Text(
          name.isEmpty ? label : name,
          style: voided
              ? TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  decoration: TextDecoration.lineThrough,
                )
              : null,
        ),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(fmtTime(scannedAt)),
            if (onVoid != null && !voided)
              IconButton(
                icon: const Icon(Icons.block),
                color: theme.colorScheme.error,
                tooltip: "Bekor qilish",
                onPressed: onVoid,
              ),
          ],
        ),
      ),
    );
  }
}
