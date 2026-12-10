import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'database_helper.dart';

class DoctorScreen extends StatefulWidget {
  final Map<String, dynamic> doctor;
  final int year;

  const DoctorScreen({super.key, required this.doctor, required this.year});

  @override
  State<DoctorScreen> createState() => _DoctorScreenState();
}

class _DoctorScreenState extends State<DoctorScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _pendingPieces = [];
  List<Map<String, dynamic>> _deliveredPieces = [];
  List<Map<String, dynamic>> _payments = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _refreshData();
  }

  Future<void> _refreshData() async {
    setState(() => _isLoading = true);
    int docId = widget.doctor['id'];
    final summary = await DatabaseHelper.instance
        .getDoctorFinancialSummary(docId, widget.year);
    final pending = await DatabaseHelper.instance
        .getPiecesByDoctor(docId, widget.year, 'pending');
    final delivered = await DatabaseHelper.instance
        .getPiecesByDoctor(docId, widget.year, 'delivered');
    final payments =
        await DatabaseHelper.instance.getPaymentsByDoctor(docId, widget.year);

    setState(() {
      _summary = summary;
      _pendingPieces = pending;
      _deliveredPieces = delivered;
      _payments = payments;
      _isLoading = false;
    });
  }

  void _showAddPieceDialog() {
    final patientCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final typeCtrl = TextEditingController();
    final dueCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? imagePath;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('إضافة قطعة جديدة للمعمل',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center),
                const SizedBox(height: 12),
                TextField(
                  controller: patientCtrl,
                  decoration: const InputDecoration(
                      labelText: 'اسم المريض * (إجباري)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText:
                        'السعر (${widget.doctor['currency']}) * (إجباري)',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: typeCtrl,
                  decoration: const InputDecoration(
                      labelText: 'نوع القطعة (اختياري - مثال: زيركون)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dueCtrl,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'موعد التسليم المتوقع (اختياري)',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  onTap: () async {
                    DateTime? picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().add(const Duration(days: 2)),
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked != null) {
                      setModalState(() {
                        dueCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                      labelText: 'ملاحظة طبية / درجة اللون (اختياري)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    ElevatedButton.icon(
                      onPressed: () async {
                        final picker = ImagePicker();
                        final XFile? photo = await picker.pickImage(
                            source: ImageSource.camera,
                            imageQuality: 45,
                            maxWidth: 800);
                        if (photo != null) {
                          setModalState(() => imagePath = photo.path);
                        }
                      },
                      icon: const Icon(Icons.camera_alt),
                      label: Text(imagePath == null
                          ? 'تصوير الورقة/الحالة (اختياري)'
                          : 'تم التقاط الصورة ✓'),
                    ),
                    if (imagePath != null)
                      IconButton(
                        icon: const Icon(Icons.delete, color: Colors.red),
                        onPressed: () => setModalState(() => imagePath = null),
                      )
                  ],
                ),
                const SizedBox(height: 14),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () async {
                    if (patientCtrl.text.trim().isEmpty ||
                        priceCtrl.text.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                          content: Text('يرجى إدخال اسم المريض والسعر فقط')));
                      return;
                    }
                    double price =
                        double.tryParse(priceCtrl.text.trim()) ?? 0.0;
                    await DatabaseHelper.instance.insertPiece({
                      'doctor_id': widget.doctor['id'],
                      'patient_name': patientCtrl.text.trim(),
                      'piece_type': typeCtrl.text.trim(),
                      'price': price,
                      'received_date':
                          DateFormat('yyyy-MM-dd').format(DateTime.now()),
                      'due_date': dueCtrl.text.trim(),
                      'delivered_date': null,
                      'status': 'pending',
                      'notes': notesCtrl.text.trim(),
                      'image_path': imagePath,
                      'year': widget.year,
                    });
                    if (mounted) Navigator.pop(ctx);
                    _refreshData();
                  },
                  child: const Text('حفظ القطعة وإضافتها للحساب',
                      style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAddPaymentDialog() {
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل دفعة مالية (زلط)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                  labelText: 'المبلغ المستلم (${widget.doctor['currency']}) *',
                  border: const OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notesCtrl,
              decoration: const InputDecoration(
                  labelText: 'ملاحظة (نقداً / حوالة - اختياري)',
                  border: OutlineInputBorder()),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal, foregroundColor: Colors.white),
            onPressed: () async {
              double amount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
              if (amount <= 0) return;
              await DatabaseHelper.instance.insertPayment({
                'doctor_id': widget.doctor['id'],
                'amount': amount,
                'payment_date': DateFormat('yyyy-MM-dd').format(DateTime.now()),
                'notes': notesCtrl.text.trim(),
                'year': widget.year,
              });
              if (mounted) Navigator.pop(ctx);
              _refreshData();
            },
            child: const Text('خصم من الحساب'),
          ),
        ],
      ),
    );
  }

  void _showPieceDetails(Map<String, dynamic> piece) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('المريض: ${piece['patient_name']}'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                  'النوع: ${(piece['piece_type'] ?? '').isEmpty ? 'غير محدد' : piece['piece_type']}'),
              Text('السعر: ${piece['price']} ${widget.doctor['currency']}'),
              Text('تاريخ الاستلام: ${piece['received_date']}'),
              if ((piece['due_date'] ?? '').isNotEmpty)
                Text('موعد التسليم: ${piece['due_date']}'),
              if (piece['delivered_date'] != null)
                Text('تاريخ التسليم الفعلي: ${piece['delivered_date']}'),
              if ((piece['notes'] ?? '').isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('ملاحظات طبية: ${piece['notes']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.teal)),
              ],
              if (piece['image_path'] != null &&
                  File(piece['image_path']).existsSync()) ...[
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.file(File(piece['image_path']),
                      height: 200, fit: BoxFit.cover),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await DatabaseHelper.instance.deletePiece(piece['id']);
              if (mounted) Navigator.pop(ctx);
              _refreshData();
            },
            child:
                const Text('حذف القطعة', style: TextStyle(color: Colors.red)),
          ),
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  Future<void> _shareReport(bool isFinancial) async {
    final allPieces = await DatabaseHelper.instance
        .getAllPiecesByDoctor(widget.doctor['id'], widget.year);
    String curr = widget.doctor['currency'];
    StringBuffer sb = StringBuffer();

    if (!isFinancial) {
      sb.writeln('📋 *كشف حركة القطع - معمل الأسنان*');
      sb.writeln('الطبيب: د. ${widget.doctor['name']}');
      sb.writeln('السنة: ${widget.year}');
      sb.writeln('--------------------------');
      for (var p in allPieces) {
        String statusText = p['status'] == 'delivered'
            ? '✅ سُلمت (${p['delivered_date']})'
            : '⏳ قيد العمل';
        sb.writeln(
            '• المريض: ${p['patient_name']} ${(p['piece_type'] ?? '').isNotEmpty ? "(${p['piece_type']})" : ""}');
        sb.writeln('  استلام: ${p['received_date']} | $statusText');
      }
      sb.writeln('--------------------------');
      sb.writeln('إجمالي المستلم: ${allPieces.length} قطعة');
      sb.writeln(
          'المُسلم: ${_deliveredPieces.length} | المتبقي بالمعمل: ${_pendingPieces.length}');
    } else {
      sb.writeln('💰 *كشف حساب مالي - معمل الأسنان*');
      sb.writeln('الطبيب: د. ${widget.doctor['name']}');
      sb.writeln('العملة: $curr | السنة: ${widget.year}');
      sb.writeln('--------------------------');
      if ((_summary['opening'] ?? 0) > 0) {
        sb.writeln('رصيد مرحل من عام سابق: ${_summary['opening']} $curr');
      }
      sb.writeln('*الأعمال والقطع:*');
      for (var p in allPieces) {
        sb.writeln(
            '• ${p['patient_name']} (${p['received_date']}): ${p['price']} $curr');
      }
      sb.writeln('--------------------------');
      sb.writeln('*الدفعات المستلمة (الواصل):*');
      if (_payments.isEmpty) {
        sb.writeln('لا توجد دفعات مسجلة');
      } else {
        for (var pay in _payments) {
          sb.writeln(
              '• دفعة بتاريخ ${pay['payment_date']}: ${pay['amount']} $curr');
        }
      }
      sb.writeln('--------------------------');
      sb.writeln('إجمالي الحساب: ${_summary['totalDue']} $curr');
      sb.writeln('إجمالي الواصل: ${_summary['totalPaid']} $curr');
      sb.writeln('*المتبقي المطلوب: ${_summary['remaining']} $curr*');
    }

    await Share.share(sb.toString());
  }

  void _showShareOptions() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.medical_services, color: Colors.teal),
            title: const Text('إرسال كشف حركة القطع (واتساب)'),
            subtitle: const Text('تفاصيل القطع وتواريخ الاستلام والتسليم'),
            onTap: () {
              Navigator.pop(ctx);
              _shareReport(false);
            },
          ),
          ListTile(
            leading:
                const Icon(Icons.account_balance_wallet, color: Colors.green),
            title: const Text('إرسال كشف الحساب المالي (واتساب)'),
            subtitle: const Text('الأسعار، الدفعات المستلمة، والرصيد المتبقي'),
            onTap: () {
              Navigator.pop(ctx);
              _shareReport(true);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    String curr = widget.doctor['currency'];
    return Scaffold(
      appBar: AppBar(
        title: Text('د. ${widget.doctor['name']}'),
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.share),
            tooltip: 'مشاركة كشف واتساب',
            onPressed: _showShareOptions,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.amber,
          tabs: [
            Tab(text: 'قيد العمل (${_pendingPieces.length})'),
            Tab(text: 'المُسلّمة (${_deliveredPieces.length})'),
            const Tab(text: 'الحسابات والزلط'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _pendingPieces.isEmpty
                    ? const Center(child: Text('لا توجد قطع قيد العمل حالياً'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: _pendingPieces.length,
                        itemBuilder: (ctx, i) {
                          final p = _pendingPieces[i];
                          return Card(
                            child: ListTile(
                              onTap: () => _showPieceDetails(p),
                              title: Text(
                                  '${p['patient_name']} ${(p['piece_type'] ?? '').isNotEmpty ? "- ${p['piece_type']}" : ""}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                  'السعر: ${p['price']} $curr | استلام: ${p['received_date']}${p['due_date'] != '' ? '\nموعد التسليم: ${p['due_date']}' : ''}'),
                              trailing: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    foregroundColor: Colors.white),
                                onPressed: () async {
                                  String today = DateFormat('yyyy-MM-dd')
                                      .format(DateTime.now());
                                  await DatabaseHelper.instance
                                      .markPieceDelivered(p['id'], today);
                                  _refreshData();
                                },
                                child: const Text('تم التسليم'),
                              ),
                            ),
                          );
                        },
                      ),
                _deliveredPieces.isEmpty
                    ? const Center(child: Text('لا توجد قطع مُسلّمة بعد'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: _deliveredPieces.length,
                        itemBuilder: (ctx, i) {
                          final p = _deliveredPieces[i];
                          return Card(
                            color: Colors.grey.shade100,
                            child: ListTile(
                              onTap: () => _showPieceDetails(p),
                              title: Text(p['patient_name'],
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold)),
                              subtitle: Text(
                                  'السعر: ${p['price']} $curr | سُلمت: ${p['delivered_date']}'),
                              trailing: TextButton.icon(
                                icon: const Icon(Icons.undo,
                                    size: 18, color: Colors.orange),
                                label: const Text('تعديل',
                                    style: TextStyle(color: Colors.orange)),
                                onPressed: () async {
                                  await DatabaseHelper.instance
                                      .returnPieceForAdjustment(p['id']);
                                  _refreshData();
                                },
                              ),
                            ),
                          );
                        },
                      ),
                Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      color: Colors.teal.shade50,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _statBox(
                              'إجمالي الحساب',
                              '${_summary['totalDue'] ?? 0} $curr',
                              Colors.black87),
                          _statBox(
                              'الواصل (المدفوع)',
                              '${_summary['totalPaid'] ?? 0} $curr',
                              Colors.green),
                          _statBox(
                              'المتبقي عليه',
                              '${_summary['remaining'] ?? 0} $curr',
                              Colors.red),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.teal,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 45)),
                        icon: const Icon(Icons.add_card),
                        label: const Text('تسجيل دفعة مالية مستلمة (زلط)'),
                        onPressed: _showAddPaymentDialog,
                      ),
                    ),
                    const Divider(),
                    Expanded(
                      child: _payments.isEmpty
                          ? const Center(
                              child: Text('لم يتم تسجيل أي دفعات مالية بعد'))
                          : ListView.builder(
                              itemCount: _payments.length,
                              itemBuilder: (ctx, i) {
                                final pay = _payments[i];
                                return ListTile(
                                  leading: const Icon(Icons.payments,
                                      color: Colors.green),
                                  title: Text('مبلغ: ${pay['amount']} $curr',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold)),
                                  subtitle: Text(
                                      'التاريخ: ${pay['payment_date']} ${(pay['notes'] ?? '').isNotEmpty ? "(${pay['notes']})" : ""}'),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline,
                                        color: Colors.red),
                                    onPressed: () async {
                                      await DatabaseHelper.instance
                                          .deletePayment(pay['id']);
                                      _refreshData();
                                    },
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.teal,
        foregroundColor: Colors.white,
        onPressed: _showAddPieceDialog,
        icon: const Icon(Icons.add),
        label: const Text('إضافة قطعة'),
      ),
    );
  }

  Widget _statBox(String title, String val, Color color) {
    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(val,
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}
