import 'package:intl/intl.dart';

enum TxType { income, expense, saving }

class Transaction {
  final int? id;
  final TxType type;
  final double amount;
  final String date; // yyyy-MM-dd
  final String desc;
  final int? routineId;

  Transaction({
    this.id,
    required this.type,
    required this.amount,
    required this.date,
    required this.desc,
    this.routineId,
  });

  Map<String, dynamic> toMap() => {
        'type': type.index,
        'amount': amount,
        'date': date,
        'desc': desc,
        'routineId': routineId,
      };

  factory Transaction.fromMap(Map<String, dynamic> m) => Transaction(
        id: m['id'],
        type: TxType.values[m['type']],
        amount: m['amount'],
        date: m['date'],
        desc: m['desc'],
        routineId: m['routineId'],
      );

  String get label {
    switch (type) {
      case TxType.income: return 'Gelir';
      case TxType.expense: return 'Harcama';
      case TxType.saving: return 'Birikim';
    }
  }

  String get money {
    final f = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL');
    return '${type == TxType.income ? '+' : '-'} ${f.format(amount)}';
  }

  String get shortDate {
    final d = DateTime.parse(date);
    return DateFormat('dd.MM.yyyy', 'tr_TR').format(d);
  }
}

class Routine {
  final int? id;
  final String name;
  final double amount;
  final int day; // 1-28

  Routine({this.id, required this.name, required this.amount, required this.day});

  Map<String, dynamic> toMap() => {
        'name': name,
        'amount': amount,
        'day': day,
      };

  factory Routine.fromMap(Map<String, dynamic> m) => Routine(
        id: m['id'],
        name: m['name'],
        amount: m['amount'],
        day: m['day'],
      );
}
