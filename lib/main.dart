import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'database_helper.dart';
import 'doctor_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const DentalLabApp());
}

class DentalLabApp extends StatelessWidget {
  const DentalLabApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'إدارة معمل الأسنان',
      theme: ThemeData(
        primarySwatch: Colors.teal,
        fontFamily: 'Roboto',
        useMaterial3: true,
      ),
      builder: (context, child) {
        return Directionality(textDirection: TextDirection.rtl, child: child!);
      },
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedYear = DateTime.now().year;
  List<int> _years = [];
  List<Map<String, dynamic>> _doctors = [];
  Map<int, Map<String, dynamic>> _doctorSummaries = {};
  Map<String, dynamic> _dashboardStats = {};
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    int curr = await DatabaseHelper.instance.getCurrentYear();
    List<int> yrs = await DatabaseHelper.instance.getAllYears();
    setState(() {
      _selectedYear = curr;
      _years = yrs;
    });
    await _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() => _isLoading = true);
    final docs = await DatabaseHelper.instance.getDoctorsByYear(_selectedYear);
    final stats =
        await DatabaseHelper.instance.getDashboardStats(_selectedYear);
    Map<int, Map<String, dynamic>> summaries = {};

    for (var d in docs) {
      int id = d['id'];
      summaries[id] = await DatabaseHelper.instance
          .getDoctorFinancialSummary(id, _selectedYear);
    }

    setState(() {
      _doctors = docs;
      _doctorSummaries = summaries;
      _dashboardStats = stats;
      _isLoading = false;
    });
  }

  void _showAddDoctorDialog() {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    String selectedCurrency = 'ريال يمني';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('إضافة طبيب جديد'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'اسم الطبيب *', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                    labelText: 'رقم الواتساب (اختياري)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: selectedCurrency,
                decoration: const InputDecoration(
                    labelText: 'العملة المعتمدة', border: OutlineInputBorder()),
                items: ['ريال يمني', 'ريال سعودي', 'دولار']
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (val) =>
                    setDialogState(() => selectedCurrency = val!),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal, foregroundColor: Colors.white),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await DatabaseHelper.instance.insertDoctor({
                  'name': nameCtrl.text.trim(),
                  'phone': phoneCtrl.text.trim(),
                  'currency': selectedCurrency,
                  'year': _selectedYear,
                  'opening_balance': 0.0,
                });
                if (mounted) Navigator.pop(ctx);
                _loadDashboard();
              },
              child: const Text('حفظ الطبيب'),
            ),
          ],
        ),
      ),
    );
  }

  void _showNewYearDialog() {
    bool carryOver = true;
    int nextYear = _selectedYear + 1;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('إغلاق عام $_selectedYear وبدء $nextYear'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                  'سيتم حفظ جميع سجلات وكشوفات السنة الحالية في الأرشيف وفتح صفحة نظيفة للسنة الجديدة.'),
              const SizedBox(height: 10),
              CheckboxListTile(
                title: const Text('ترحيل الديون المتبقية على الأطباء تلقائياً'),
                value: carryOver,
                onChanged: (val) =>
                    setDialogState(() => carryOver = val ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal, foregroundColor: Colors.white),
              onPressed: () async {
                await DatabaseHelper.instance
                    .startNewYear(_selectedYear, nextYear, carryOver);
                if (mounted) Navigator.pop(ctx);
                _initData();
              },
              child: const Text('تأكيد وبدء السنة الجديدة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportBackup() async {
    String path = await DatabaseHelper.instance.exportBackupToJson();
    await Share.shareXFiles([XFile(path)],
        text: 'نسخة احتياطية لبيانات معمل الأسنان');
  }

  @override
  Widget build(BuildContext context) {
    Map<String, double> totalsByCurrency =
        (_dashboardStats['totalsByCurrency'] as Map<String, double>?) ?? {};
    int pendingPiecesCount =
        (_dashboardStats['totalPendingPieces'] as int?) ?? 0;
    List<Map<String, dynamic>> urgentPieces =
        (_dashboardStats['urgentPieces'] as List<Map<String, dynamic>>?) ?? [];

    final filteredDoctors = _doctors.where((d) {
      return d['name']
          .toString()
          .toLowerCase()
          .contains(_searchQuery.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('إدارة معمل الأسنان'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          DropdownButton<int>(
            value: _selectedYear,
            dropdownColor: Colors.teal.shade700,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            underline: const SizedBox(),
            icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
            items: _years
                .map((y) => DropdownMenuItem(value: y, child: Text('سنة $y')))
                .toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedYear = val);
                _loadDashboard();
              }
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(color: Colors.teal),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Icon(Icons.medical_information,
                      color: Colors.white, size: 40),
                  SizedBox(height: 8),
                  Text('نظام إدارة معمل الأسنان',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.backup, color: Colors.teal),
              title: const Text('حفظ وإرسال نسخة احتياطية'),
              subtitle: const Text('إرسال ملف البيانات للواتساب للأمان'),
              onTap: () {
                Navigator.pop(context);
                _exportBackup();
              },
            ),
            ListTile(
              leading: const Icon(Icons.calendar_month, color: Colors.orange),
              title: const Text('إغلاق السنة وبدء سنة جديدة'),
              subtitle: const Text('أرشفة السنة الحالية وترحيل الأرصدة'),
              onTap: () {
                Navigator.pop(context);
                _showNewYearDialog();
              },
            ),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadDashboard,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Card(
                          color: Colors.teal.shade50,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                const Text('إجمالي الزلط المطلوب',
                                    style: TextStyle(
                                        fontSize: 13, color: Colors.black54)),
                                const SizedBox(height: 6),
                                if (totalsByCurrency.isEmpty)
                                  const Text('0',
                                      style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.teal))
                                else
                                  ...totalsByCurrency.entries.map((e) => Text(
                                        '${e.value} ${e.key}',
                                        style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.red),
                                      )),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Card(
                          color: Colors.amber.shade50,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              children: [
                                const Text('قطع قيد العمل بالمعمل',
                                    style: TextStyle(
                                        fontSize: 13, color: Colors.black54)),
                                const SizedBox(height: 6),
                                Text('$pendingPiecesCount قطعة',
                                    style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (urgentPieces.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.red.shade200)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('⚠️ قطع بمواعيد تسليم محددة:',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red)),
                          const SizedBox(height: 4),
                          ...urgentPieces.take(3).map((u) => Text(
                              '• ${u['patient_name']} (د. ${u['doctor_name']}) - التسليم: ${u['due_date']}')),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم الطبيب...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                  const SizedBox(height: 12),
                  const Text('قائمة الأطباء (العملاء):',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  if (filteredDoctors.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(30),
                      child: Center(
                          child: Text(
                              'لا يوجد أطباء مضافون بعد، اضغط على (+ إضافة طبيب) بالأسفل')),
                    )
                  else
                    ...filteredDoctors.map((doc) {
                      final sum = _doctorSummaries[doc['id']] ?? {};
                      double rem = sum['remaining'] ?? 0.0;
                      int pending = sum['pendingCount'] ?? 0;

                      return Card(
                        elevation: 2,
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Colors.teal,
                            foregroundColor: Colors.white,
                            child: Text(doc['name'].toString().substring(0, 1)),
                          ),
                          title: Text('د. ${doc['name']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16)),
                          subtitle: Text('قطع قيد العمل: $pending'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '$rem ${doc['currency']}',
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: rem > 0 ? Colors.red : Colors.green),
                              ),
                              const Text('المتبقي عليه',
                                  style: TextStyle(
                                      fontSize: 11, color: Colors.grey)),
                            ],
                          ),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => DoctorScreen(
                                      doctor: doc, year: _selectedYear)),
                            );
                            _loadDashboard();
                          },
                        ),
                      );
                    }),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        onPressed: _showAddDoctorDialog,
        icon: const Icon(Icons.person_add),
        label: const Text('إضافة طبيب'),
      ),
    );
  }
}
