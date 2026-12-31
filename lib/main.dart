import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'models.dart';
import 'db.dart';

void main() {
  runApp(const KakeiboApp());
}

class KakeiboApp extends StatelessWidget {
  const KakeiboApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kakeibo',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF8A6D3B),
        brightness: Brightness.light,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final db = AppDatabase();
  String _month = DateFormat('yyyy-MM').format(DateTime.now());
  List<Transaction> _txs = [];
  List<Routine> _routines = [];
  Map<String, double> _totals = {'income': 0.0, 'expense': 0.0, 'saving': 0.0};
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // Seçili ayın her rutin ödemesi için o günün işlemi yoksa otomatik ekle.
  Future<void> _ensureRoutinesForCurrentMonth() async {
    final now = DateTime.now();
    final monthStr = DateFormat('yyyy-MM').format(now);
    final routines = await db.routines();
    for (final r in routines) {
      final date = DateTime(now.year, now.month, r.day);
      if (date.month != now.month) continue; // ayda olmayan gun (29/30/31)
      final exists = _txs.any(
        (t) => t.routineId == r.id && t.date == DateFormat('yyyy-MM-dd').format(date),
      );
      if (!exists) {
        await db.insertTransaction(Transaction(
          type: TxType.expense,
          amount: r.amount,
          date: DateFormat('yyyy-MM-dd').format(date),
          desc: 'Otomatik: ${r.name}',
          routineId: r.id,
        ));
      }
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    final txs = await db.transactionsForMonth(_month);
    final totals = await db.totalsForMonth(_month);
    final routines = await db.routines();
    setState(() {
      _txs = txs;
      _totals = totals;
      _routines = routines;
    });
  }

  Future<void> _load() async {
    await _ensureRoutinesForCurrentMonth();
    await _refresh();
    setState(() => _loaded = true);
  }

  double get _balance =>
      (_totals['income'] ?? 0) - (_totals['expense'] ?? 0) - (_totals['saving'] ?? 0);

  // Yarına düşen rutin ödemeler (hatırlatıcı)
  List<Routine> get _reminders {
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    return _routines.where((r) => r.day == tomorrow.day).toList();
  }

  Future<void> _pickMonth() async {
    final now = DateTime.now();
    final base = DateTime(now.year, now.month, 1);
    final months = List.generate(120, (i) {
      final ym = i - 60;
      final year = (ym + 5) ~/ 12 + 2000;
      final month = (ym % 12) + 1;
      return DateTime(year, month, 1);
    });
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ay Seç'),
        content: SizedBox(
          height: 400,
          child: ListView.builder(
            itemCount: months.length,
            itemBuilder: (_, i) {
              final d = months[i];
              final selected = d.year == DateTime.parse('$_month-01').year &&
                  d.month == DateTime.parse('$_month-01').month;
              return ListTile(
                title: Text(DateFormat('MMMM yyyy', 'tr_TR').format(d)),
                trailing: selected ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, d),
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('İptal'),
          ),
        ],
      ),
    );
    if (picked != null) {
      setState(() => _month = DateFormat('yyyy-MM').format(picked));
      await _load();
    }
  }

  Future<void> _addTx(TxType type) async {
    final amountC = TextEditingController();
    final descC = TextEditingController();
    DateTime selected = DateTime.now();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: MediaQuery.of(context).viewInsets,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  type == TxType.income
                      ? 'Gelir Ekle'
                      : type == TxType.saving
                          ? 'Birikim Ekle'
                          : 'Harcama Ekle',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountC,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Miktar (TL)',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descC,
                  decoration: const InputDecoration(
                    labelText: 'Açıklama',
                    prefixIcon: Icon(Icons.edit),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  leading: const Icon(Icons.calendar_today),
                  title: Text(DateFormat('dd.MM.yyyy', 'tr_TR').format(selected)),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    final p = await showDatePicker(
                      context: context,
                      initialDate: selected,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (p != null) setState(() => selected = p);
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('İptal'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          final amount = double.tryParse(
                                  amountC.text.replaceAll(',', '.')) ??
                              0;
                          final desc = descC.text.trim();
                          if (amount <= 0 || desc.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Lütfen geçerli miktar ve açıklama girin.')),
                            );
                            return;
                          }
                          await db.insertTransaction(Transaction(
                            type: type,
                            amount: amount,
                            date: DateFormat('yyyy-MM-dd').format(selected),
                            desc: desc,
                          ));
                          if (mounted) Navigator.pop(context);
                          await _load();
                        },
                        child: const Text('Kaydet'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _addRoutine() async {
    final nameC = TextEditingController();
    final amountC = TextEditingController();
    int day = DateTime.now().day.clamp(1, 28);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: MediaQuery.of(context).viewInsets,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Rutin Ödeme Tanımla',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameC,
                  decoration: const InputDecoration(
                    labelText: 'Ödeme adı (ör. Kredi Kartı, Kira)',
                    prefixIcon: Icon(Icons.payment),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: amountC,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Miktar (TL)',
                    prefixIcon: Icon(Icons.attach_money),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: TextEditingController(text: day.toString()),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Ayın kaçıncı günü? (1-28)',
                    prefixIcon: Icon(Icons.calendar_today),
                  ),
                  onChanged: (v) => day = int.tryParse(v) ?? day,
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('İptal'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () async {
                          final name = nameC.text.trim();
                          final amount = double.tryParse(
                                  amountC.text.replaceAll(',', '.')) ??
                              0;
                          if (name.isEmpty ||
                              amount <= 0 ||
                              day < 1 ||
                              day > 28) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Lütfen tüm alanları geçerli girin.')),
                            );
                            return;
                          }
                          await db.insertRoutine(
                            Routine(name: name, amount: amount, day: day),
                          );
                          if (mounted) Navigator.pop(context);
                          await _load();
                        },
                        child: const Text('Kaydet'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _deleteTx(int id) async {
    await db.deleteTransaction(id);
    await _load();
  }

  Future<void> _deleteRoutine(int id) async {
    await db.deleteRoutine(id);
    await _load();
  }

  Widget _statCard(String label, String value, Color color) {
    return Expanded(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 6),
              Text(value,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(color: color, fontWeight: FontWeight.bold)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inc = (_totals['income'] ?? 0).toDouble();
    final exp = (_totals['expense'] ?? 0).toDouble();
    final sav = (_totals['saving'] ?? 0).toDouble();
    final incColor = const Color(0xFF2E7D32);
    final expColor = const Color(0xFFC62828);
    final savColor = const Color(0xFF1565C0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kakeibo'),
        actions: [
          IconButton(
            icon: const Icon(Icons.calendar_month),
            onPressed: _pickMonth,
            tooltip: 'Ay seç',
          ),
        ],
      ),
      body: _loaded
          ? RefreshIndicator(
              onRefresh: () async => await _load(),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Özet kartları
                  Row(
                    children: [
                      _statCard('Gelir (Bu Ay)',
                          NumberFormat.currency(locale: 'tr_TR', symbol: 'TL')
                              .format(inc),
                          incColor),
                      const SizedBox(width: 8),
                      _statCard('Harcama (Bu Ay)',
                          NumberFormat.currency(locale: 'tr_TR', symbol: 'TL')
                              .format(exp),
                          expColor),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _statCard('Birikim (Bu Ay)',
                          NumberFormat.currency(locale: 'tr_TR', symbol: 'TL')
                              .format(sav),
                          savColor),
                      const SizedBox(width: 8),
                      _statCard('Kalan Bakiye',
                          NumberFormat.currency(locale: 'tr_TR', symbol: 'TL')
                              .format(_balance),
                          Colors.grey.shade800),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Yeni işlem butonları
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.arrow_upward),
                          label: const Text('Gelir'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: incColor,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _addTx(TxType.income),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.arrow_downward),
                          label: const Text('Harcama'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: expColor,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _addTx(TxType.expense),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.savings),
                          label: const Text('Birikim'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: savColor,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _addTx(TxType.saving),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // İşlem listesi
                  Text(
                    'İşlemler (${DateFormat('MMMM yyyy', 'tr_TR').format(DateTime.parse('$_month-01'))})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (_txs.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Bu ay için işlem yok.'),
                      ),
                    )
                  else
                    Column(
                      children: _txs.map((t) {
                        return ListTile(
                          leading: CircleAvatar(
                            child: Text(t.shortDate.split('.').first),
                          ),
                          title: Text(t.desc),
                          subtitle: Text('${t.shortDate} • ${t.label}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                t.money,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: t.type == TxType.income
                                      ? incColor
                                      : (t.type == TxType.saving ? savColor : expColor),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 20),
                                onPressed: () => _deleteTx(t.id!),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 24),

                  // Rutin ödemeler
                  Text(
                    'Rutin Ödemeler (Otomatik Aylık)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('Yeni Rutin Ödeme Tanımla'),
                    onPressed: _addRoutine,
                  ),
                  const SizedBox(height: 8),
                  if (_routines.isEmpty)
                    const Text('Tanımlanmış rutin ödeme yok.')
                  else
                    Column(
                      children: _routines.map((r) {
                        return ListTile(
                          title: Text(r.name),
                          subtitle: Text(
                              'Her ay ${r.day}. gün • ${NumberFormat.currency(locale: 'tr_TR', symbol: 'TL').format(r.amount)}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => _deleteRoutine(r.id!),
                          ),
                        );
                      }).toList(),
                    ),
                  const SizedBox(height: 24),

                  // Hatırlatıcılar
                  Text(
                    '⏰ Yaklaşan Ödemeler (1 Gün Önce Hatırlatıcı)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (_reminders.isEmpty)
                    const Text('Yaklaşan ödeme hatırlatıcısı yok.')
                  else
                    Column(
                      children: _reminders.map((r) {
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.notifications, color: Colors.orange),
                            title: Text(r.name),
                            subtitle: Text('Yarın ödenecek: ${DateFormat('dd.MM', 'tr_TR').format(DateTime.now().add(const Duration(days: 1)))}'),
                            trailing: Text(
                              NumberFormat.currency(locale: 'tr_TR', symbol: 'TL').format(r.amount),
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.orange),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ),
            )
          : const Center(child: CircularProgressIndicator()),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.add),
        label: const Text('İşlem Ekle'),
        onPressed: () => showModalBottomSheet(
          context: context,
          builder: (_) => Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.arrow_upward),
                title: const Text('Gelir Ekle'),
                onTap: () {
                  Navigator.pop(context);
                  _addTx(TxType.income);
                },
              ),
              ListTile(
                leading: const Icon(Icons.arrow_downward),
                title: const Text('Harcama Ekle'),
                onTap: () {
                  Navigator.pop(context);
                  _addTx(TxType.expense);
                },
              ),
              ListTile(
                leading: const Icon(Icons.savings),
                title: const Text('Birikim Ekle'),
                onTap: () {
                  Navigator.pop(context);
                  _addTx(TxType.saving);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
