import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'models.dart';
import 'db.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  initializeDateFormatting('tr_TR');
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
    String? expenseCategory; // sadece harcamalar icin: 'harcama','fatura','kredi'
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
                if (type == TxType.expense) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: expenseCategory ?? 'harcama',
                    decoration: const InputDecoration(
                      labelText: 'Kategori',
                      prefixIcon: Icon(Icons.label),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'harcama', child: Text('Normal Harcama')),
                      DropdownMenuItem(value: 'fatura', child: Text('Fatura')),
                      DropdownMenuItem(value: 'kredi', child: Text('Kredi Ödemi')),
                    ],
                    onChanged: (v) => expenseCategory = v,
                  ),
                ],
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
                            category: type == TxType.expense ? expenseCategory : null,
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

  // ---- Yeni bölüm: rapor sayfalarina gitme ----
  void _openReport({
    required String title,
    required IconData icon,
    required Color color,
    required String? category, // null => typeFilter kullanilir
    required TxType? typeFilter,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _ReportPage(
          title: title,
          icon: icon,
          color: color,
          category: category,
          typeFilter: typeFilter,
        ),
      ),
    );
  }

  void _openInvestments() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const _InvestmentsPage()),
    );
  }

  Widget _reportIcon(String label, IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 100,
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 70,
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color, size: 32),
            ),
            const SizedBox(height: 8),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            const SizedBox(height: 4),
            Text('Döküm',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
          ],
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
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final scale = constraints.maxWidth / 740;
                        final moneyFmt = NumberFormat.currency(
                            locale: 'tr_TR', symbol: 'TL');
                        return Stack(
                          children: [
                            Image.asset(
                              'assets/anasayfaa.jpeg',
                              width: constraints.maxWidth,
                              fit: BoxFit.fitWidth,
                            ),
                            // Toplam Gelir
                            Positioned(
                              left: 150 * scale,
                              top: 418 * scale,
                              width: 210 * scale,
                              child: Text(
                                moneyFmt.format(inc),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22 * scale,
                                  fontWeight: FontWeight.bold,
                                  color: incColor,
                                ),
                              ),
                            ),
                            // Toplam Gider
                            Positioned(
                              left: 470 * scale,
                              top: 418 * scale,
                              width: 210 * scale,
                              child: Text(
                                moneyFmt.format(exp),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22 * scale,
                                  fontWeight: FontWeight.bold,
                                  color: expColor,
                                ),
                              ),
                            ),
                            // Kalan Bütçe
                            Positioned(
                              left: 150 * scale,
                              top: 544 * scale,
                              width: 210 * scale,
                              child: Text(
                                moneyFmt.format(_balance),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22 * scale,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade800,
                                ),
                              ),
                            ),
                            // Birikim Hedefi
                            Positioned(
                              left: 470 * scale,
                              top: 544 * scale,
                              width: 210 * scale,
                              child: Text(
                                moneyFmt.format(sav),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 22 * scale,
                                  fontWeight: FontWeight.bold,
                                  color: savColor,
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 24),

                  // ---- Hizli erisim ikonlari (yeni bolumler) ----
                  Text(
                    'Hızlı Raporlar',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 170,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _reportIcon('Faturalarım', Icons.receipt,
                            const Color(0xFFC62828), () => _openReport(
                              title: 'Faturalarım',
                              icon: Icons.receipt,
                              color: const Color(0xFFC62828),
                              category: 'fatura',
                              typeFilter: null)),
                        _reportIcon('Krediler', Icons.payment,
                            const Color(0xFF6A1B9A), () => _openReport(
                              title: 'Krediler',
                              icon: Icons.payment,
                              color: const Color(0xFF6A1B9A),
                              category: 'kredi',
                              typeFilter: null)),
                        _reportIcon('Birikimler', Icons.savings,
                            const Color(0xFF1565C0), () => _openReport(
                              title: 'Birikimler',
                              icon: Icons.savings,
                              color: const Color(0xFF1565C0),
                              category: null,
                              typeFilter: TxType.saving)),
                        _reportIcon('Yatırımlar', Icons.stacked_line_chart,
                            const Color(0xFF33691E), _openInvestments),
                        _reportIcon('Harcama Defteri', Icons.list_alt,
                            const Color(0xFF5D4037), () => _openReport(
                              title: 'Harcama Defteri',
                              icon: Icons.list_alt,
                              color: const Color(0xFF5D4037),
                              category: 'harcama',
                              typeFilter: null)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Yeni islem butonlari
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

                  // Islem listesi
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

                  // Rutin odemeler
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

                  // Hatirlaticilar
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

// ============================================================================
// RAPOR SAYFALARI (Faturalar, Krediler, Birikimler, Harcama Defteri)
// ============================================================================

class _ReportPage extends StatefulWidget {
  final String title;
  final IconData icon;
  final Color color;
  final String? category; // 'fatura','kredi','harcama' (null => typeFilter)
  final TxType? typeFilter; // TxType.saving icin

  const _ReportPage({
    required this.title,
    required this.icon,
    required this.color,
    this.category,
    this.typeFilter,
  });

  @override
  State<_ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<_ReportPage> {
  final db = AppDatabase();
  List<Transaction> _items = [];
  double _total = 0;
  bool _loading = false;

  // Filtre modu: 'thisMonth','last1','last3','last6','last12','custom'
  String _mode = 'thisMonth';
  DateTime? _rangeStart;
  DateTime? _rangeEnd;

  String _dbDate(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  DateTime _rangeStartDate() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_mode) {
      case 'thisMonth':
        return DateTime(now.year, now.month, 1);
      case 'last1':
        return today.subtract(const Duration(days: 30));
      case 'last3':
        return today.subtract(const Duration(days: 90));
      case 'last6':
        return today.subtract(const Duration(days: 180));
      case 'last12':
        return today.subtract(const Duration(days: 365));
      case 'custom':
        return _rangeStart ?? today;
      default:
        return DateTime(now.year, now.month, 1);
    }
  }

  DateTime _rangeEndDate() {
    if (_mode == 'custom' && _rangeEnd != null) {
      return DateTime(_rangeEnd!.year, _rangeEnd!.month, _rangeEnd!.day, 23, 59, 59);
    }
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, 23, 59, 59);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final d = await AppDatabase.db;
    final clauses = <String>['date >= ?', 'date <= ?'];
    final args = <Object?>[_dbDate(_rangeStartDate()), _dbDate(_rangeEndDate())];
    if (widget.category != null) {
      clauses.add('category = ?');
      args.add(widget.category);
    }
    if (widget.typeFilter != null) {
      clauses.add('type = ?');
      args.add(widget.typeFilter!.index);
    }
    final maps = await d.query(
      'transactions',
      where: clauses.join(' AND '),
      whereArgs: args,
      orderBy: 'date DESC, id DESC',
    );
    final items = maps.map((m) => Transaction.fromMap(m)).toList();
    final total = items.fold<double>(0, (sum, t) => sum + t.amount);
    if (mounted) {
      setState(() {
        _items = items;
        _total = total;
        _loading = false;
      });
    }
  }

  Future<void> _pickFilter() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dönem Seç'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: const Text('Bu Ay'), onTap: () => Navigator.pop(ctx, 'thisMonth')),
            ListTile(title: const Text('Son 1 Ay'), onTap: () => Navigator.pop(ctx, 'last1')),
            ListTile(title: const Text('Son 3 Ay'), onTap: () => Navigator.pop(ctx, 'last3')),
            ListTile(title: const Text('Son 6 Ay'), onTap: () => Navigator.pop(ctx, 'last6')),
            ListTile(title: const Text('Son 12 Ay'), onTap: () => Navigator.pop(ctx, 'last12')),
            ListTile(title: const Text('Tarih Aralığı'), onTap: () => Navigator.pop(ctx, 'custom')),
          ],
        ),
      ),
    );
    if (choice == null) return;
    if (!mounted) return;
    if (choice == 'custom') {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (range == null) return;
      setState(() {
        _mode = 'custom';
        _rangeStart = range.start;
        _rangeEnd = range.end;
      });
    } else {
      setState(() {
        _mode = choice;
        _rangeStart = null;
        _rangeEnd = null;
      });
    }
    await _load();
  }

  Color _typeColor(TxType t) {
    switch (t) {
      case TxType.income: return const Color(0xFF2E7D32);
      case TxType.saving: return const Color(0xFF1565C0);
      case TxType.expense: return const Color(0xFFC62828);
    }
  }

  Widget _buildItem(Transaction t) {
    final color = _typeColor(t.type);
    return ListTile(
      leading: CircleAvatar(child: Text(t.shortDate.split('.').first)),
      title: Text(t.desc),
      subtitle: Text(t.shortDate),
      trailing: SizedBox(
        width: 150,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(t.money,
                style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            const SizedBox(width: 8),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: () async {
                await db.deleteTransaction(t.id!);
                await _load();
              },
            ),
          ],
        ),
      ),
    );
  }

  String _modeLabel() {
    switch (_mode) {
      case 'thisMonth': return 'Bu Ay';
      case 'last1': return 'Son 1 Ay';
      case 'last3': return 'Son 3 Ay';
      case 'last6': return 'Son 6 Ay';
      case 'last12': return 'Son 12 Ay';
      case 'custom':
        return '${_dbDate(_rangeStart ?? DateTime.now())} – ${_dbDate(_rangeEnd ?? DateTime.now())}';
      default: return 'Bu Ay';
    }
  }

  @override
  Widget build(BuildContext context) {
    final moneyFmt = NumberFormat.currency(locale: 'tr_TR', symbol: 'TL');
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: _pickFilter,
            tooltip: 'Filtrele',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: widget.color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Icon(widget.icon, color: widget.color),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Toplam: ${moneyFmt.format(_total)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 17)),
                            Text('Dönem: ${_modeLabel()}',
                                style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Gösterilecek kayıt yok.')),
                  )
                else
                  Column(children: _items.map(_buildItem).toList()),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}

// ============================================================================
// YATIRIMLAR SAYFASI (Altin, Gümüş, Dolar tum yillardaki toplam)
// ============================================================================

class _InvestmentsPage extends StatefulWidget {
  const _InvestmentsPage();

  @override
  State<_InvestmentsPage> createState() => _InvestmentsPageState();
}

class _InvestmentsPageState extends State<_InvestmentsPage> {
  final db = AppDatabase();
  List<Investment> _items = [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await db.investments();
    if (mounted) setState(() { _items = items; _loading = false; });
  }

  double _total(String assetType) =>
      _items.where((i) => i.assetType == assetType).fold<double>(0, (s, i) => s + i.amount);

  void _addInvestment() {
    final assetC = ValueNotifier<String>('gold');
    final amountC = TextEditingController();
    final noteC = TextEditingController();
    DateTime selected = DateTime.now();
    showModalBottomSheet(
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
                const Text('Yatırım Ekle',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ValueListenableBuilder<String>(
                  valueListenable: assetC,
                  builder: (_, asset, __) {
                    return DropdownButtonFormField<String>(
                      value: asset,
                      decoration: const InputDecoration(
                        labelText: 'Varlık türü',
                        prefixIcon: Icon(Icons.account_balance_wallet),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'gold', child: Text('Altın (gram)')),
                        DropdownMenuItem(value: 'silver', child: Text('Gümüş (gram)')),
                        DropdownMenuItem(value: 'usd', child: Text('Dolar')),
                        DropdownMenuItem(value: 'eur', child: Text('Euro')),
                        DropdownMenuItem(value: 'other', child: Text('Diğer')),
                      ],
                      onChanged: (v) => assetC.value = v!,
                    );
                  },
                ),
                const SizedBox(height: 12),
                ValueListenableBuilder<String>(
                  valueListenable: assetC,
                  builder: (_, asset, __) {
                    return TextField(
                      controller: amountC,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Miktar ($_unitFor(asset))',
                        prefixIcon: const Icon(Icons.attach_money),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteC,
                  decoration: const InputDecoration(
                    labelText: 'Not (isteğe bağlı)',
                    prefixIcon: Icon(Icons.note),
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
                    if (p != null) selected = p;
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
                          final amount = double.tryParse(amountC.text.replaceAll(',', '.')) ?? 0;
                          if (amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Geçerli miktar girin.')),
                            );
                            return;
                          }
                          await db.insertInvestment(Investment(
                            assetType: assetC.value,
                            amount: amount,
                            unit: _unitFor(assetC.value),
                            date: DateFormat('yyyy-MM-dd').format(selected),
                            note: noteC.text.trim().isEmpty ? null : noteC.text.trim(),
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

  String _unitFor(String asset) {
    switch (asset) {
      case 'gold': return 'gram';
      case 'silver': return 'gram';
      case 'usd': return 'dolar';
      case 'eur': return 'euro';
      default: return 'adet';
    }
  }

  IconData _iconFor(String asset) {
    switch (asset) {
      case 'gold': return Icons.watch_outlined;
      case 'silver': return Icons.watch_outlined;
      case 'usd': return Icons.attach_money;
      case 'eur': return Icons.attach_money;
      default: return Icons.inventory;
    }
  }

  Color _colorFor(String asset) {
    switch (asset) {
      case 'gold': return const Color(0xFFBF9000);
      case 'silver': return const Color(0xFF607D8B);
      case 'usd': return const Color(0xFF1565C0);
      case 'eur': return const Color(0xFF1565C0);
      default: return const Color(0xFF5D4037);
    }
  }

  Widget _assetCard(String label, double total, String unit, IconData icon, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Icon(icon, color: color, size: 36),
            const SizedBox(height: 8),
            Text(label,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 6),
            Text('${total.toStringAsFixed(2)} $unit',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gold = _total('gold');
    final silver = _total('silver');
    final usd = _total('usd');
    final eur = _total('eur');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Yatırımlar'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _addInvestment,
            tooltip: 'Yatırım ekle',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Tüm Yıllardaki Toplam',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _assetCard('Altın', gold, 'gram', _iconFor('gold'), _colorFor('gold'))),
                    const SizedBox(width: 12),
                    Expanded(child: _assetCard('Gümüş', silver, 'gram', _iconFor('silver'), _colorFor('silver'))),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _assetCard('Dolar', usd, 'dolar', _iconFor('usd'), _colorFor('usd'))),
                    const SizedBox(width: 12),
                    Expanded(child: _assetCard('Euro', eur, 'euro', _iconFor('eur'), _colorFor('eur'))),
                  ],
                ),
                const SizedBox(height: 20),
                const Text('Yatırım Kayıtları',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                if (_items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('Yatırım kaydı yok.')),
                  )
                else
                  Column(
                    children: _items.map((i) {
                      return ListTile(
                        leading: Icon(i.assetIcon, color: i.assetColor),
                        title: Text(i.assetLabel),
                        subtitle: Text('${i.date} ${i.note != null ? '• ' + i.note! : ''}'),
                        trailing: Text(
                          '${i.amount.toStringAsFixed(2)} ${i.unitShort}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }
}
