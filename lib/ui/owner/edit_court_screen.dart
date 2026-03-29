import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/court_provider.dart';
import '../../data/models/court_model.dart';
import '../../data/models/court_service_model.dart';

class EditCourtScreen extends StatefulWidget {
  final Court court;
  const EditCourtScreen({super.key, required this.court});
  @override
  State<EditCourtScreen> createState() => _EditCourtScreenState();
}

class _EditCourtScreenState extends State<EditCourtScreen> {
  late final _nameCtrl = TextEditingController(text: widget.court.name);
  late final _addressCtrl = TextEditingController(text: widget.court.address);
  late final _cityCtrl = TextEditingController(text: widget.court.city ?? '');
  late final _latCtrl =
      TextEditingController(text: widget.court.latitude.toString());
  late final _lngCtrl =
      TextEditingController(text: widget.court.longitude.toString());
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;
  List<CourtService> _services = [];
  bool _loadingServices = true;

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadServices() async {
    setState(() => _loadingServices = true);
    try {
      final data = await Supabase.instance.client
          .from('court_services')
          .select()
          .eq('court_id', widget.court.id)
          .order('created_at');
      _services = (data as List).map((j) => CourtService.fromJson(j)).toList();
    } catch (e) {
      debugPrint('Load services: $e');
    } finally {
      if (mounted) setState(() => _loadingServices = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.from('courts').update({
        'name': _nameCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'city': _cityCtrl.text.trim().isEmpty ? null : _cityCtrl.text.trim(),
        'latitude':
            double.tryParse(_latCtrl.text.trim()) ?? widget.court.latitude,
        'longitude':
            double.tryParse(_lngCtrl.text.trim()) ?? widget.court.longitude,
      }).eq('id', widget.court.id);

      if (mounted) {
        await context.read<CourtProvider>().loadCourts();
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('✅ Court updated!')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ModernTheme.lightBg,
      appBar: AppBar(
        title: const Text('Edit Court',
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _label('Court Name *'),
            TextFormField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.sports_tennis_outlined)),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Required' : null),
            const SizedBox(height: 14),
            _label('Address *'),
            TextFormField(
                controller: _addressCtrl,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.location_on_outlined)),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Required' : null),
            const SizedBox(height: 14),
            _label('City'),
            TextFormField(
                controller: _cityCtrl,
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.location_city_outlined))),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    _label('Latitude *'),
                    TextFormField(
                        controller: _latCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if (double.tryParse(v) == null) return 'Invalid';
                          return null;
                        }),
                  ])),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    _label('Longitude *'),
                    TextFormField(
                        controller: _lngCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Required';
                          if (double.tryParse(v) == null) return 'Invalid';
                          return null;
                        }),
                  ])),
            ]),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('SAVE CHANGES',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, letterSpacing: 1)),
            ),
            const SizedBox(height: 24),
            if (_loadingServices)
              const Center(
                  child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator()))
            else ...[
              ExpansionTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [Color(0xFFDAA520), Color(0xFF8B9A46)]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.local_offer, color: Colors.white),
                ),
                title: const Text('Quản lý Dịch vụ',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Text(
                    '${_services.where((s) => s.isActive).length} dịch vụ hoạt động'),
                children: [
                  SizedBox(
                    height: 200,
                    child: _services.isEmpty
                        ? const Center(
                            child: Text('Chưa có dịch vụ nào. Nhấn + để thêm.'))
                        : ListView.builder(
                            itemCount: _services.length,
                            itemBuilder: (ctx, i) {
                              final s = _services[i];
                              return Dismissible(
                                key: ValueKey(s.id),
                                direction: DismissDirection.endToStart,
                                background: Container(
                                    color: Colors.red,
                                    child: const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.end,
                                        children: [
                                          Padding(
                                              padding: EdgeInsets.all(20),
                                              child: Icon(Icons.delete,
                                                  color: Colors.white))
                                        ])),
                                confirmDismiss: (_) => showDialog(
                                    context: context,
                                    builder: (_) => AlertDialog(
                                            title: const Text('Xóa?'),
                                            content: const Text(
                                                'Dịch vụ sẽ bị xóa vĩnh viễn.'),
                                            actions: [
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(context),
                                                  child: const Text('Hủy')),
                                              TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(
                                                          context, true),
                                                  child: const Text('Xóa'))
                                            ])),
                                onDismissed: (_) => _deleteService(s.id),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 20, vertical: 4),
                                  leading: CircleAvatar(
                                      backgroundColor: s.isActive
                                          ? Colors.green
                                          : Colors.grey,
                                      child: IconButton(
                                          icon: Icon(Icons.circle,
                                              color: s.isActive
                                                  ? Colors.white
                                                  : Colors.white
                                                      .withValues(alpha: 0.5),
                                              size: 20),
                                          onPressed: () =>
                                              _toggleService(s.id))),
                                  title: Text(s.name,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                      '${s.price.toStringAsFixed(0)}đ/${s.unit} ${s.description?.isNotEmpty == true ? '• ${s.description}' : ''}'),
                                  trailing: IconButton(
                                      icon: const Icon(Icons.edit),
                                      onPressed: () => _editService(s)),
                                ),
                              );
                            },
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: FloatingActionButton.extended(
                      onPressed: _addService,
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm dịch vụ'),
                      backgroundColor: const Color(0xFFDAA520),
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ]),
        ),
      ),
    );
  }

  Future<void> _addService() async {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final unitCtrl = TextEditingController(text: 'giờ');
    await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Thêm dịch vụ mới'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Tên dịch vụ',
                        prefixIcon: Icon(Icons.local_offer))),
                TextField(
                    controller: priceCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Giá (VNĐ)',
                        prefixIcon: Icon(Icons.attach_money)),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true)),
                TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Đơn vị (giờ/lượt)',
                        prefixIcon: Icon(Icons.category))),
                TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Mô tả',
                        prefixIcon: Icon(Icons.description))),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Hủy')),
                ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _upsertService(
                          '',
                          nameCtrl.text,
                          double.parse(priceCtrl.text),
                          unitCtrl.text,
                          descCtrl.text);
                    },
                    child: const Text('Thêm')),
              ],
            ));
  }

  Future<void> _editService(CourtService service) async {
    final nameCtrl = TextEditingController(text: service.name);
    final priceCtrl = TextEditingController(text: service.price.toString());
    final unitCtrl = TextEditingController(text: service.unit);
    final descCtrl = TextEditingController(text: service.description ?? '');
    await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
              title: const Text('Sửa dịch vụ'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Tên dịch vụ',
                        prefixIcon: Icon(Icons.local_offer))),
                TextField(
                    controller: priceCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Giá (VNĐ)',
                        prefixIcon: Icon(Icons.attach_money)),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true)),
                TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Đơn vị (giờ/lượt)',
                        prefixIcon: Icon(Icons.category))),
                TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Mô tả',
                        prefixIcon: Icon(Icons.description))),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Hủy')),
                ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await _upsertService(
                          service.id,
                          nameCtrl.text,
                          double.parse(priceCtrl.text),
                          unitCtrl.text,
                          descCtrl.text);
                    },
                    child: const Text('Cập nhật')),
              ],
            ));
  }

  Future<void> _upsertService(
      String id, String name, double price, String unit, String? desc) async {
    try {
      final data = {
        'court_id': widget.court.id,
        'name': name,
        'price': price,
        'unit': unit,
        if (desc != null && desc.isNotEmpty) 'description': desc,
        'is_active': true
      };
      if (id.isEmpty) {
        await Supabase.instance.client.from('court_services').insert(data);
      } else {
        await Supabase.instance.client
            .from('court_services')
            .update(data)
            .eq('id', id);
      }
      _loadServices();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }

  Future<void> _toggleService(String id) async {
    try {
      final s = _services.firstWhere((s) => s.id == id);
      await Supabase.instance.client
          .from('court_services')
          .update({'is_active': !s.isActive}).eq('id', id);
      _loadServices();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }

  Future<void> _deleteService(String id) async {
    try {
      await Supabase.instance.client
          .from('court_services')
          .delete()
          .eq('id', id);
      _loadServices();
    } catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: ModernTheme.textPremiumDark)),
      );
}
