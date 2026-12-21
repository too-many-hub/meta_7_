import "package:flutter/material.dart";

import "../format.dart";

class AttendanceTile extends StatelessWidget {
  const AttendanceTile({
    super.key,
    required this.name,
    required this.kind,
    required this.scannedAt,
  });

  factory AttendanceTile.fromRow(Map<String, dynamic> row) {
    final student = row["students"];
    final name = student is Map ? (student["full_name"]?.toString() ?? "") : "";
    return AttendanceTile(
      name: name,
      kind: row["kind"]?.toString(),
      scannedAt: row["scanned_at"],
    );
  }

  final String name;
  final String? kind;
  final dynamic scannedAt;

  @override
  Widget build(BuildContext context) {
    final isIn = kind == "in";
    final isOut = kind == "out";
    final label = isIn ? "Kirdi" : (isOut ? "Chiqdi" : "—");
    final color = isIn
        ? Colors.green.shade700
        : (isOut ? Colors.orange.shade800 : Colors.grey.shade700);
    final bg = isIn
        ? Colors.green.shade50
        : (isOut ? Colors.orange.shade50 : Colors.grey.shade200);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: bg,
          child: Icon(isIn ? Icons.login : Icons.logout, color: color),
        ),
        title: Text(name.isEmpty ? label : name),
        subtitle: name.isEmpty ? null : Text(label),
        trailing: Text(fmtTime(scannedAt)),
      ),
    );
  }
}
