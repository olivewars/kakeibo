import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum TxType { income, expense, saving }

class Transaction {
  final int? id;
  final TxType type;
  final double amount;
  final String date; // yyyy-MM-dd
  final String desc;
  final int? routineId;
  final String? category; // 'harcama','fatura','kredi' (null = Genel)

  Transaction({
    this.id,
    required this.type,
    required this.amount,
    required this.date,
    required this.desc,
    this.routineId,
    this.category,
  });

  Map<String, dynamic> toMap() => {
        'type': type.index,
        'amount': amount,
        'date': date,
        'desc': desc,
        'routineId': routineId,
        'category': category,
      };

  factory Transaction.fromMap(Map<String, dynamic> m) => Transaction(
        id: m['id'],
        type: TxType.values[m['type']],
        amount: m['amount'],
        date: m['date'],
        desc: m['desc'],
        routineId: m['routineId'],
        category: m['category'],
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

class Investment {
  final int? id;
  final String assetType; // 'gold','silver','usd','eur','other'
  final double amount; // miktar (5 gram, 100 dolar vb.)
  final String unit; // 'gram','dolar','euro','adet'
  final String date; // yyyy-MM-dd
  final String? note;

  Investment({
    this.id,
    required this.assetType,
    required this.amount,
    required this.unit,
    required this.date,
    this.note,
  });

  Map<String, dynamic> toMap() => {
        'asset_type': assetType,
        'amount': amount,
        'unit': unit,
        'date': date,
        'note': note,
      };

  factory Investment.fromMap(Map<String, dynamic> m) => Investment(
        id: m['id'],
        assetType: m['asset_type'],
        amount: m['amount'],
        unit: m['unit'],
        date: m['date'],
        note: m['note'],
      );

  String get assetLabel {
    switch (assetType) {
      case 'gold': return 'Altın';
      case 'silver': return 'Gümüş';
      case 'usd': return 'Dolar';
      case 'eur': return 'Euro';
      default: return 'Diğer';
    }
  }

  String get unitShort {
    switch (assetType) {
      case 'gold': return 'gram';
      case 'silver': return 'gram';
      case 'usd': return 'dolar';
      case 'eur': return 'euro';
      default: return unit;
    }
  }

  IconData get assetIcon {
    switch (assetType) {
      case 'gold': return Icons.watch_outlined;
      case 'silver': return Icons.watch_outlined;
      case 'usd': return Icons.attach_money;
      case 'eur': return Icons.attach_money;
      default: return Icons.inventory;
    }
  }

  Color get assetColor {
    switch (assetType) {
      case 'gold': return const Color(0xFFBF9000);
      case 'silver': return const Color(0xFF607D8B);
      case 'usd': return const Color(0xFF1565C0);
      case 'eur': return const Color(0xFF1565C0);
      default: return const Color(0xFF5D4037);
    }
  }
}
