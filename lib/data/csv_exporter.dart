import 'dart:convert';
import '../domain/models.dart';
import '../domain/money.dart';

abstract final class CsvExporter {
  static String escapeCell(String value) {
    final trimmed = value;
    // Mitigate spreadsheet formula injection for untrusted text fields.
    final safe = (trimmed.isNotEmpty &&
            (trimmed.startsWith('=') ||
                trimmed.startsWith('+') ||
                trimmed.startsWith('-') ||
                trimmed.startsWith('@')))
        ? "'$trimmed"
        : trimmed;
    if (safe.contains(',') || safe.contains('"') || safe.contains('\n')) {
      return '"${safe.replaceAll('"', '""')}"';
    }
    return safe;
  }

  static String buildPersonalCsv({
    required List<PersonalTransaction> transactions,
    required Map<String, Category> categoriesById,
  }) {
    final buf = StringBuffer()
      ..writeln('Date,Kind,Category,Amount (INR),Amount (Paise),Note');

    for (final t in transactions) {
      final catName = categoriesById[t.categoryId]?.name ?? 'Other';
      buf.writeln([
        escapeCell(t.txnDate),
        escapeCell(t.kind.label),
        escapeCell(catName),
        Money.toEditableString(t.amountPaise),
        '${t.amountPaise}',
        escapeCell(t.note),
      ].join(','));
    }
    return buf.toString();
  }

  static String buildGroupCsv({
    required Group group,
    required List<Expense> expenses,
    required List<Settlement> settlements,
    required Map<String, GroupMember> membersById,
    required Map<String, Category> categoriesById,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Record Type,Date,Title/Detail,Category,Split Type,Amount (INR),Paid By,Split Breakdown,Note',
      );

    for (final e in expenses) {
      final catName = categoriesById[e.categoryId]?.name ?? 'Other';
      final payersStr = e.payers
          .map((p) =>
              '${membersById[p.memberId]?.displayName ?? 'Member'}: ${Money.toEditableString(p.paidPaise)}')
          .join('; ');
      final splitsStr = e.splits
          .map((s) =>
              '${membersById[s.memberId]?.displayName ?? 'Member'}: ${Money.toEditableString(s.owedPaise)}')
          .join('; ');
      buf.writeln([
        'Expense',
        escapeCell(e.expenseDate),
        escapeCell(e.title),
        escapeCell(catName),
        escapeCell(e.splitType.label),
        Money.toEditableString(e.totalPaise),
        escapeCell(payersStr),
        escapeCell(splitsStr),
        escapeCell(e.note),
      ].join(','));
    }

    for (final s in settlements) {
      if (!s.isCompleted) continue;
      final fromName = membersById[s.fromMemberId]?.displayName ?? 'Member';
      final toName = membersById[s.toMemberId]?.displayName ?? 'Member';
      buf.writeln([
        'Settlement',
        escapeCell(s.settledOn),
        escapeCell('$fromName -> $toName'),
        '',
        '',
        Money.toEditableString(s.amountPaise),
        escapeCell(fromName),
        escapeCell('Received by $toName'),
        escapeCell(s.note),
      ].join(','));
    }

    return buf.toString();
  }

  static String buildJsonExport({
    required UserProfile user,
    required List<PersonalTransaction> personalTransactions,
    required List<Contact> contacts,
    required List<Loan> loans,
    required List<LoanPayment> loanPayments,
    required List<Group> groups,
  }) {
    final payload = {
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'user': {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'timezone': user.timezone,
        'currency': user.currency,
      },
      'personalTransactions':
          personalTransactions.map((e) => e.toJson()).toList(),
      'contacts': contacts.map((e) => e.toJson()).toList(),
      'loans': loans.map((e) => e.toJson()).toList(),
      'loanPayments': loanPayments.map((e) => e.toJson()).toList(),
      'groups': groups.map((e) => e.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}
