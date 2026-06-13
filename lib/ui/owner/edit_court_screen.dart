import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/constants/court_metadata.dart';
import '../../core/theme/app_theme.dart';
import '../../logic/court_provider.dart';
import '../../data/models/court_model.dart';
import '../../data/models/court_cluster_model.dart';
import '../../data/models/court_service_model.dart';
import 'package:latlong2/latlong.dart';
import 'package:intl/intl.dart';
import 'map_picker_screen.dart';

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
  late List<CourtUnit> _units = List.from(widget.court.units);
  late String _courtType = widget.court.courtType ?? kCourtTypeOutdoor;
  late final Set<String> _selectedAmenities =
      widget.court.amenities.toSet();
  bool _saving = false;
  List<CourtService> _services = [];
  bool _loadingServices = true;
  final GlobalKey<AnimatedListState> _listKey = GlobalKey<AnimatedListState>();
  // ── Cluster ───────────────────────────────────────────────────
  String? _selectedClusterId;

  void _closeForm([String? result]) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.pop(context, result);
  }

  @override
  void initState() {
    super.initState();
    _selectedClusterId = widget.court.clusterId;
    _loadServices();
    // Load clusters for the current owner
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.court.ownerId != null) {
        context.read<CourtProvider>().loadClusters(widget.court.ownerId!);
      }
    });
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

  Future<void> _deleteVenue() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Xác nhận xóa', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Bạn có chắc muốn xóa mục này và toàn bộ sân con bên trong? Thao tác này không thể hoàn tác.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Xóa sân này'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _saving = true);
      final user = Supabase.instance.client.auth.currentUser;
      final courtProvider = context.read<CourtProvider>();
      final ok =
          await courtProvider.deleteCourt(widget.court.id, ownerId: user?.id);
      
      if (ok && mounted) {
        _closeForm('deleted');
      } else if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể xóa sân. Vui lòng thử lại.')),
        );
      }
    }
  }

  void _removeUnit(int index) {
    final removedItem = _units[index];
    _listKey.currentState?.removeItem(
      index,
      (context, animation) => _buildUnitCard(removedItem, index, animation),
      duration: const Duration(milliseconds: 300),
    );
    setState(() {
      _units.removeAt(index);
    });
  }

  Widget _buildUnitCard(CourtUnit u, int i, Animation<double> animation) {
    final fmt = NumberFormat('#,###', 'vi_VN');
    final peakSummary = u.peakPrices.isEmpty
        ? ''
        : ' - ${fmt.format(u.peakPrices.first.price)} (Vàng)';

    return SizeTransition(
      sizeFactor: animation,
      child: FadeTransition(
        opacity: animation,
        child: Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          elevation: 2,
          shadowColor: Colors.black12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: ModernTheme.mossGreen.withValues(alpha: 0.1)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(
              '${fmt.format(u.pricePerHour)} (Thường)$peakSummary\nGiờ: ${u.openTime} - ${u.closeTime}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => _showUnitDialog(unit: u, index: i),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.redAccent),
                  onPressed: () => _removeUnit(i),
                ),
              ],
            ),
          ),
        ),
      ),
    );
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
        'court_type': _courtType,
        'amenities': _selectedAmenities.toList(),
        'units_data': _units.map((u) => u.toJson()).toList(),
        'cluster_id': _selectedClusterId,
      }).eq('id', widget.court.id);

      if (mounted) {
        final courtProvider = context.read<CourtProvider>();
        await courtProvider.loadCourts(ownerId: widget.court.ownerId);
        _closeForm('updated');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Không thể cập nhật sân. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }


  @override
  Widget build(BuildContext context) {
    return PopScope(
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => _closeForm(),
          ),
          title: const Text('Chỉnh sửa sân'),
          backgroundColor: AppColors.surfaceL1,
          foregroundColor: AppColors.textPrimary,
          elevation: 0,
          iconTheme: const IconThemeData(color: AppColors.textPrimary),
        ),
        body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.base),
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

            // ── SECTION A: Cụm sân ───────────────────────────────
            _EditSectionHeader('A. Cụm sân'),
            const SizedBox(height: AppSpacing.sm),
            // Context: show which cluster this venue currently belongs to
            _ClusterContextBanner(
              currentClusterId: _selectedClusterId,
              currentClusterName: widget.court.clusterName,
            ),
            const SizedBox(height: AppSpacing.md),
            _EditFieldLabel('Đổi cụm sân cho cơ sở này'),
            _EditClusterPickerField(
              selectedClusterId: _selectedClusterId,
              ownerId: widget.court.ownerId,
              onChanged: (id) => setState(() => _selectedClusterId = id),
            ),

            const SizedBox(height: AppSpacing.xl),
            // ── SECTION B: Thông tin cơ sở ───────────────────────
            _EditSectionHeader('B. Thông tin cơ sở'),
            const SizedBox(height: AppSpacing.md),
            _EditFieldLabel('Tên cơ sở *'),
            TextFormField(
                controller: _nameCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                    hintText: 'VD: Sân Pickleball Đống Đa',
                    hintStyle: AppTextStyles.caption,
                    prefixIcon: Icon(Icons.sports_tennis_outlined,
                        color: AppColors.textMuted)),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Bắt buộc' : null),
            const SizedBox(height: AppSpacing.md),
            _EditFieldLabel('Địa chỉ *'),
            TextFormField(
                controller: _addressCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                    hintText: 'Địa chỉ chi tiết',
                    hintStyle: AppTextStyles.caption,
                    prefixIcon: Icon(Icons.location_on_outlined,
                        color: AppColors.textMuted)),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Bắt buộc' : null),
            const SizedBox(height: AppSpacing.md),
            _EditFieldLabel('Thành phố'),
            TextFormField(
                controller: _cityCtrl,
                style: const TextStyle(color: AppColors.textPrimary),
                decoration: InputDecoration(
                    hintText: 'VD: Hà Nội',
                    hintStyle: AppTextStyles.caption,
                    prefixIcon: Icon(Icons.location_city_outlined,
                        color: AppColors.textMuted))),

            const SizedBox(height: AppSpacing.xl),
            // ── SECTION C: Cấu hình sân ──────────────────────────
            _EditSectionHeader('C. Cấu hình sân'),
            const SizedBox(height: AppSpacing.md),
            _EditFieldLabel('Loại sân'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: kCourtTypeOptions.map((type) {
                final selected = _courtType == type;
                return ChoiceChip(
                  label: Text(courtTypeLabel(type)),
                  selected: selected,
                  onSelected: (_) => setState(() => _courtType = type),
                  selectedColor: AppColors.accent.withValues(alpha: 0.18),
                  backgroundColor: AppColors.surfaceL2,
                  side: BorderSide(
                    color: selected ? AppColors.accent : AppColors.divider,
                  ),
                  labelStyle: TextStyle(
                    color: selected ? AppColors.accent : AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),
            _EditFieldLabel('Dịch vụ đi kèm'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: kCourtAmenityOptions.map((amenity) {
                final selected = _selectedAmenities.contains(amenity);
                return FilterChip(
                  label: Text(amenityLabel(amenity)),
                  selected: selected,
                  onSelected: (value) {
                    setState(() {
                      if (value) {
                        _selectedAmenities.add(amenity);
                      } else {
                        _selectedAmenities.remove(amenity);
                      }
                    });
                  },
                  selectedColor: AppColors.accent.withValues(alpha: 0.18),
                  backgroundColor: AppColors.surfaceL2,
                  side: BorderSide(
                    color: selected ? AppColors.accent : AppColors.divider,
                  ),
                  checkmarkColor: AppColors.accent,
                  labelStyle: TextStyle(
                    color: selected ? AppColors.accent : AppColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                );
              }).toList(),
            ),

            const SizedBox(height: AppSpacing.xl),
            // ── SECTION D: Vị trí trên bản đồ ────────────────────
            _EditSectionHeader('D. Vị trí trên bản đồ'),
            const SizedBox(height: AppSpacing.md),
            Row(children: [
              Expanded(child: _EditFieldLabel('Tọa độ *')),
              TextButton.icon(
                onPressed: () async {
                  double lat = double.tryParse(_latCtrl.text.trim()) ?? widget.court.latitude;
                  double lng = double.tryParse(_lngCtrl.text.trim()) ?? widget.court.longitude;
                  final LatLng? result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MapPickerScreen(initialPosition: LatLng(lat, lng)),
                    ),
                  );
                  if (result != null) {
                    setState(() {
                      _latCtrl.text = result.latitude.toStringAsFixed(6);
                      _lngCtrl.text = result.longitude.toStringAsFixed(6);
                    });
                  }
                },
                icon: Icon(Icons.map_rounded, size: 15, color: AppColors.accent),
                label: Text('Chọn trên bản đồ',
                    style: TextStyle(fontSize: 12, color: AppColors.accent)),
                style: TextButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4)),
              ),
            ]),
            Row(children: [
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    _EditFieldLabel('Vĩ độ *'),
                    TextFormField(
                        controller: _latCtrl,
                        style: const TextStyle(color: AppColors.textPrimary),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            hintText: 'Nhập vĩ độ',
                            hintStyle: AppTextStyles.caption),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Bắt buộc';
                          if (double.tryParse(v) == null) return 'Không hợp lệ';
                          return null;
                        }),
                  ])),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    _EditFieldLabel('Kinh độ *'),
                    TextFormField(
                        controller: _lngCtrl,
                        style: const TextStyle(color: AppColors.textPrimary),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            hintText: 'Nhập kinh độ',
                            hintStyle: AppTextStyles.caption),
                        validator: (v) {
                          if (v == null || v.isEmpty) return 'Bắt buộc';
                          if (double.tryParse(v) == null) return 'Không hợp lệ';
                          return null;
                        }),
                  ])),
            ]),

            const SizedBox(height: AppSpacing.xxl),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              style: AppButtonStyles.primaryCyan,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Text('LƯU THAY ĐỔI',
                      style: TextStyle(
                          fontWeight: FontWeight.bold, letterSpacing: 1)),
            ),
            const SizedBox(height: AppSpacing.xl),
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
              const SizedBox(height: 12),
              
              // ── Sub-units Management Section ────────────────────────
              ExpansionTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: ModernTheme.indochinaGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.grid_view_rounded, color: Colors.white),
                ),
                title: const Text('Quản lý Sân con',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                subtitle: Text('${_units.length} sân nhỏ đã thiết lập'),
                children: [
                  if (_units.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                        child: Column(
                          children: [
                            Icon(Icons.grid_off_rounded, size: 48, color: Colors.grey.withValues(alpha: 0.3)),
                            const SizedBox(height: 12),
                            const Text('Chưa có sân con nào', 
                              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
                            const Text('Nhấn nút bên dưới để thiết lập sân con đầu tiên', 
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: Colors.grey)),
                          ],
                        ),
                      ),
                    )
                  else
                    AnimatedList(
                      key: _listKey,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      initialItemCount: _units.length,
                      itemBuilder: (context, i, animation) {
                        final u = _units[i];
                        return _buildUnitCard(u, i, animation);
                      },
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: OutlinedButton.icon(
                      onPressed: () => _showUnitDialog(),
                      icon: const Icon(Icons.add_circle_outline),
                      label: const Text('Thêm sân con mới'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: ModernTheme.mossGreen,
                        side: const BorderSide(color: ModernTheme.mossGreen),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Redesigned Delete Button
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    child: OutlinedButton.icon(
                      onPressed: _saving ? null : _deleteVenue,
                      icon: const Icon(Icons.delete_forever_rounded, size: 20),
                      label: const Text('XÓA SÂN NÀY', 
                        style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent, width: 1.5),
                        backgroundColor: Colors.redAccent.withValues(alpha: 0.05),
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ],
          ]),
        ),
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

  void _showUnitDialog({CourtUnit? unit, int? index}) {
    final nameCtrl = TextEditingController(text: unit?.name ?? 'Sân ${_units.length + 1}');
    // Inherited pricing logic
    final defaultPrice = widget.court.pricePerHour ?? 100000;
    final priceCtrl = TextEditingController(text: unit?.pricePerHour.toString() ?? defaultPrice.toString());
    final openTimeCtrl = TextEditingController(text: unit?.openTime ?? widget.court.openTime ?? '06:00');
    final closeTimeCtrl = TextEditingController(text: unit?.closeTime ?? widget.court.closeTime ?? '22:00');
    List<PeakPrice> tempPeaks = unit != null ? List.from(unit.peakPrices) : [];

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Icon(unit == null ? Icons.add_circle_outline : Icons.edit_note_rounded, 
                  color: ModernTheme.mossGreen),
              const SizedBox(width: 10),
              Text(unit == null ? 'Thêm sân con' : 'Sửa sân con',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Tên sân (ví dụ: Sân 1)*'),
                TextField(controller: nameCtrl, decoration: const InputDecoration(hintText: 'Sân 1')),
                const SizedBox(height: 12),
                Row(children: [
                   Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _label('Mở cửa*'),
                      TextField(controller: openTimeCtrl, decoration: const InputDecoration(hintText: '06:00')),
                   ])),
                   const SizedBox(width: 12),
                   Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _label('Đóng cửa*'),
                      TextField(controller: closeTimeCtrl, decoration: const InputDecoration(hintText: '22:00')),
                   ])),
                ]),
                const SizedBox(height: 12),
                _label('Giá cơ bản (VNĐ/giờ)*'),
                TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: '100000')),
                
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Divider(),
                ),
                
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Khung giờ cao điểm', style: TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.goldAccent)),
                    IconButton(
                      icon: const Icon(Icons.add_circle, color: ModernTheme.goldAccent),
                      onPressed: () {
                        setDialogState(() => tempPeaks.add(PeakPrice(start: '17:00', end: '22:00', price: 150000)));
                      },
                    ),
                  ],
                ),
                
                ...tempPeaks.asMap().entries.map((entry) {
                  int idx = entry.key;
                  PeakPrice p = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: ModernTheme.goldAccent.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: ModernTheme.goldAccent.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      children: [
                        Row(children: [
                           Expanded(child: TextField(
                             onChanged: (v) => tempPeaks[idx] = PeakPrice(start: v, end: p.end, price: p.price),
                             decoration: const InputDecoration(labelText: 'Từ', isDense: true),
                             controller: TextEditingController(text: p.start),
                           )),
                           const SizedBox(width: 8),
                           Expanded(child: TextField(
                             onChanged: (v) => tempPeaks[idx] = PeakPrice(start: p.start, end: v, price: p.price),
                             decoration: const InputDecoration(labelText: 'Đến', isDense: true),
                             controller: TextEditingController(text: p.end),
                           )),
                           IconButton(icon: const Icon(Icons.remove_circle_outline, color: Colors.grey, size: 20), 
                            onPressed: () => setDialogState(() => tempPeaks.removeAt(idx))),
                        ]),
                        TextField(
                          onChanged: (v) => tempPeaks[idx] = PeakPrice(start: p.start, end: p.end, price: int.tryParse(v) ?? p.price),
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Giá cao điểm (VNĐ)', isDense: true),
                          controller: TextEditingController(text: p.price.toString()),
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: () {
                // Validation
                if (nameCtrl.text.isEmpty) return;
                
                // Inherit price from parent if not set
                int price = int.tryParse(priceCtrl.text) ?? widget.court.pricePerHour ?? 100000;

                final newUnit = CourtUnit(
                  id: unit?.id ?? '${DateTime.now().millisecondsSinceEpoch}',
                  name: nameCtrl.text,
                  openTime: openTimeCtrl.text,
                  closeTime: closeTimeCtrl.text,
                  pricePerHour: price,
                  peakPrices: tempPeaks,
                );

                setState(() {
                  if (index == null) {
                    _units.add(newUnit);
                    _listKey.currentState?.insertItem(_units.length - 1);
                  } else {
                    _units[index] = newUnit;
                  }
                });
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: Text(unit == null ? 'THÊM NGAY' : 'CẬP NHẬT'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: AppTextStyles.cardSubtitle.copyWith(
                color: AppColors.textSecondary, fontFamily: null)),
      );
}

// ── Edit screen helper widgets ────────────────────────────────────────────────

class _EditSectionHeader extends StatelessWidget {
  final String text;
  const _EditSectionHeader(this.text);
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(text, style: AppTextStyles.sectionSubtitle),
        ],
      );
}

class _EditFieldLabel extends StatelessWidget {
  final String text;
  const _EditFieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: AppTextStyles.cardSubtitle.copyWith(
                color: AppColors.textSecondary, fontFamily: null)),
      );
}

/// Shows the current cluster membership of the venue being edited.
class _ClusterContextBanner extends StatelessWidget {
  final String? currentClusterId;
  final String? currentClusterName;

  const _ClusterContextBanner({
    required this.currentClusterId,
    required this.currentClusterName,
  });

  @override
  Widget build(BuildContext context) {
    if (currentClusterId == null || currentClusterId!.isEmpty) {
      // Venue has no cluster
      return Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: AppDecorations.cardSubtle,
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded,
                size: 16, color: AppColors.textMuted),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Cơ sở này chưa thuộc cụm sân nào. '
                'Bạn có thể chọn hoặc tạo cụm sân bên dưới.',
                style: AppTextStyles.caption
                    .copyWith(color: AppColors.textMuted),
              ),
            ),
          ],
        ),
      );
    }

    // Venue belongs to a cluster
    final name = currentClusterName?.isNotEmpty == true
        ? currentClusterName!
        : 'Cụm sân đã chọn';
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.08),
        borderRadius: AppRadius.chipBR,
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(Icons.business_rounded, size: 16, color: AppColors.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Đang thuộc cụm sân',
                    style: AppTextStyles.meta.copyWith(
                        color: AppColors.accent.withValues(alpha: 0.7))),
                Text(
                  name,
                  style: AppTextStyles.cardTitle
                      .copyWith(color: AppColors.accent, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          Text(
            'Thay đổi bên dưới',
            style: AppTextStyles.meta
                .copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

// ── Edit screen cluster picker ────────────────────────────────────────────────
class _EditClusterPickerField extends StatelessWidget {
  final String? selectedClusterId;
  final String? ownerId;
  final ValueChanged<String?> onChanged;

  const _EditClusterPickerField({
    required this.selectedClusterId,
    required this.ownerId,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CourtProvider>();
    final clusters = provider.clusters;
    final loading = provider.loadingClusters;

    if (loading) {
      return const SizedBox(
        height: 48,
        child: Center(
            child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          value: selectedClusterId,
          decoration: InputDecoration(
            hintText: clusters.isEmpty
                ? 'Chưa có cụm sân — tạo mới bên dưới'
                : 'Chọn cụm sân hoặc để trống',
            hintStyle: AppTextStyles.caption,
            prefixIcon:
                Icon(Icons.business_rounded, color: AppColors.textMuted),
          ),
          items: [
            const DropdownMenuItem<String>(
              value: null,
              child: Text('— Không thuộc cụm nào —'),
            ),
            ...clusters.map((c) => DropdownMenuItem<String>(
                  value: c.id,
                  child: Row(
                    children: [
                      Icon(Icons.business_outlined,
                          size: 14, color: AppColors.accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(c.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: AppColors.textPrimary)),
                      ),
                    ],
                  ),
                )),
          ],
          onChanged: onChanged,
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: () => _showCreateClusterDialog(context),
          icon: const Icon(Icons.add_rounded, size: 16),
          label: const Text('Tạo cụm sân mới'),
          style: AppButtonStyles.smallCyan,
        ),
      ],
    );
  }

  Future<void> _showCreateClusterDialog(BuildContext context) async {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final result = await showDialog<CourtCluster>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceL2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.business_rounded, color: AppColors.accent),
            const SizedBox(width: 10),
            const Text('Tạo cụm sân mới',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppColors.textPrimary)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tên cụm sân *',
                style: AppTextStyles.cardSubtitle.copyWith(
                    color: AppColors.textSecondary, fontFamily: null)),
            const SizedBox(height: 6),
            TextField(
              controller: nameCtrl,
              autofocus: true,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'VD: Pickleball Đống Đa',
                hintStyle: AppTextStyles.caption,
                prefixIcon:
                    Icon(Icons.business_outlined, color: AppColors.textMuted),
              ),
            ),
            const SizedBox(height: 12),
            Text('Mô tả (tùy chọn)',
                style: AppTextStyles.cardSubtitle.copyWith(
                    color: AppColors.textSecondary, fontFamily: null)),
            const SizedBox(height: 6),
            TextField(
              controller: descCtrl,
              maxLines: 2,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Mô tả ngắn về cụm sân',
                hintStyle: AppTextStyles.caption,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (nameCtrl.text.trim().isEmpty) return;
              final cluster =
                  await context.read<CourtProvider>().createCluster(
                        name: nameCtrl.text.trim(),
                        ownerId: user.id,
                        description: descCtrl.text.trim().isEmpty
                            ? null
                            : descCtrl.text.trim(),
                      );
              if (ctx.mounted) Navigator.pop(ctx, cluster);
            },
            style: ElevatedButton.styleFrom(
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('TẠO NGAY'),
          ),
        ],
      ),
    );

    if (result != null) {
      onChanged(result.id);
    }
  }
}
