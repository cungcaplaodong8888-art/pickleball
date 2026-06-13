import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:latlong2/latlong.dart';
import '../../core/constants/court_metadata.dart';
import '../../core/utils/image_helper.dart';
import '../../core/theme/app_theme.dart';
import '../../logic/court_provider.dart';
import '../../core/utils/location_helper.dart';
import '../../data/models/court_cluster_model.dart';
import 'map_picker_screen.dart';

class AddCourtScreen extends StatefulWidget {
  const AddCourtScreen({super.key});
  @override
  State<AddCourtScreen> createState() => _AddCourtScreenState();
}

class _AddCourtScreenState extends State<AddCourtScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _latCtrl = TextEditingController(text: '');
  final _lngCtrl = TextEditingController(text: '');
  final _priceCtrl = TextEditingController(text: '50000');
  final _courtsCountCtrl = TextEditingController(text: '2');
  TimeOfDay _openTime = const TimeOfDay(hour: 6, minute: 0);
  TimeOfDay _closeTime = const TimeOfDay(hour: 22, minute: 0);
  String _courtType = kCourtTypeOutdoor;
  final Set<String> _selectedAmenities = <String>{};
  bool _saving = false;
  String? _imageUrl;
  bool _uploadingImage = false;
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      getCurrentLocation();
      // Load clusters for the current owner
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        context.read<CourtProvider>().loadClusters(user.id);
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
    _priceCtrl.dispose();
    _courtsCountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCourtImage() async {
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (file == null) return;
      final compressedBytes = await ImageHelper.resizePostImage(file);
      if (compressedBytes == null) {
        throw 'Nén ảnh thất bại. Vui lòng thử ảnh khác.';
      }
      if (!ImageHelper.isWithinLimit(compressedBytes, limitMb: 5)) {
        throw 'Ảnh quá lớn sau khi nén (tối đa 5MB).';
      }

      final path = 'courts/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await Supabase.instance.client.storage.from('post-images').uploadBinary(
        path, compressedBytes, fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
      final url = Supabase.instance.client.storage.from('post-images').getPublicUrl(path);
      if (mounted) setState(() { _imageUrl = url; _uploadingImage = false; });
    } catch (e, stack) {
      debugPrint("ERROR: $e");
      debugPrint(stack.toString());
      if (mounted) setState(() => _uploadingImage = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Lỗi kết nối. Vui lòng thử lại.'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> getCurrentLocation() async {
    try {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('📍 Đang xác định vị trí...'),
              duration: Duration(seconds: 2)));
      }

      // Use platform-optimized LocationHelper
      final pos = await LocationHelper.getCurrentPosition();
          
      if (pos == null) {
        // FALLBACK TO HANOI AS REQUESTED
        _latCtrl.text = "21.028500";
        _lngCtrl.text = "105.854200";
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('GPS quá lâu. Đã nhảy về tâm Hà Nội.'), 
            backgroundColor: Colors.orange));
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        
        // Correct coordinate filling: Format 6 decimal places & Instant validation
        _latCtrl.text = pos.latitude.toStringAsFixed(6);
        _lngCtrl.text = pos.longitude.toStringAsFixed(6);
      }
      
      setState(() {
        _formKey.currentState?.validate();
      });
      
      if (pos != null) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ Đã cập nhật tọa độ GPS!'),
                duration: Duration(seconds: 2)));
      }
    } catch (e) {
      debugPrint("ERROR getCurrentLocation: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.redAccent));
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    setState(() => _saving = true);
    try {
      final courtProvider = context.read<CourtProvider>();
      final ok = await courtProvider.createCourt(
            name: _nameCtrl.text.trim(),
            address: _addressCtrl.text.trim(),
            city: _cityCtrl.text.trim(),
            latitude: double.tryParse(_latCtrl.text.trim()) ?? 0.0,
            longitude: double.tryParse(_lngCtrl.text.trim()) ?? 0.0,
            subCourtCount: int.tryParse(_courtsCountCtrl.text.trim()) ?? 1,
            pricePerHour: int.tryParse(_priceCtrl.text.trim()) ?? 0,
            openTime:
                '${_openTime.hour.toString().padLeft(2, '0')}:${_openTime.minute.toString().padLeft(2, '0')}',
            closeTime:
                '${_closeTime.hour.toString().padLeft(2, '0')}:${_closeTime.minute.toString().padLeft(2, '0')}',
            courtType: _courtType,
            amenities: _selectedAmenities.toList(),
            imageUrl: _imageUrl,
            ownerId: user.id,
            clusterId: _selectedClusterId,
          );

      if (ok && mounted) {
        _closeForm('created');
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Lỗi mạng. Vui lòng kiểm tra lại.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Lỗi kết nối. Vui lòng thử lại.')));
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
          title: const Text('Thêm sân mới'),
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
            // Icon
            Center(
              child: Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: Icon(Icons.add_location_alt, color: AppColors.primary, size: 36),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: AppDecorations.cardSubtle,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 16, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Bạn đang thêm một mục sân để quản lý và có thể khai báo nhiều sân con trong mục này.',
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            // Court photo
            GestureDetector(
              onTap: _pickCourtImage,
              child: Container(
                height: 140,
                decoration: BoxDecoration(
                  color: AppColors.surfaceL2,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.divider, width: 1.5),
                  image: _imageUrl != null
                      ? DecorationImage(
                          image: CachedNetworkImageProvider(_imageUrl!),
                          fit: BoxFit.cover)
                      : null,
                ),
                child: _imageUrl != null
                    ? Stack(children: [
                        Positioned.fill(child: Container(
                            decoration: BoxDecoration(
                                color: Colors.black38,
                                borderRadius: BorderRadius.circular(14)))),
                        const Center(child: Icon(Icons.edit_rounded,
                            color: Colors.white, size: 28)),
                      ])
                    : Center(child: Column(mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _uploadingImage
                              ? CircularProgressIndicator(color: AppColors.primary)
                              : Icon(Icons.add_photo_alternate_outlined,
                                  size: 36, color: AppColors.textMuted),
                          const SizedBox(height: 8),
                          Text('Thêm ảnh sân (tùy chọn)',
                              style: AppTextStyles.caption),
                        ])),
              ),
            ),
            const SizedBox(height: AppSpacing.base),
            // ── SECTION A: Thông tin sân ───────────────────────
            _SectionHeader('A. Thông tin sân'),
            const SizedBox(height: AppSpacing.md),
            _FieldLabel('Tên sân *'),
            TextFormField(
              controller: _nameCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                  hintText: 'VD: Sân Pickleball Đống Đa',
                  hintStyle: AppTextStyles.caption,
                  prefixIcon: Icon(Icons.sports_tennis_outlined, color: AppColors.textMuted)),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Tên sân không được để trống' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            _FieldLabel('Địa chỉ *'),
            TextFormField(
              controller: _addressCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                  hintText: 'Địa chỉ chi tiết',
                  hintStyle: AppTextStyles.caption,
                  prefixIcon: Icon(Icons.location_on_outlined, color: AppColors.textMuted)),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Địa chỉ không được để trống' : null,
            ),
            const SizedBox(height: AppSpacing.md),
            _FieldLabel('Thành phố'),
            TextFormField(
              controller: _cityCtrl,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                  hintText: 'VD: Hà Nội',
                  hintStyle: AppTextStyles.caption,
                  prefixIcon: Icon(Icons.location_city_outlined, color: AppColors.textMuted)),
            ),
            const SizedBox(height: AppSpacing.xl),
            // ── SECTION B: Cấu hình sân ──────────────────────────
            _SectionHeader('B. Cấu hình sân'),
            const SizedBox(height: AppSpacing.md),
            // Giá và số sân
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _FieldLabel('Giá/giờ (VNĐ) *'),
                TextFormField(
                  controller: _priceCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                      hintText: '50000',
                      hintStyle: AppTextStyles.caption,
                      prefixIcon: Icon(Icons.attach_money_rounded, color: AppColors.textMuted)),
                  validator: (v) => (v == null || v.isEmpty) ? 'Bắt buộc' : null,
                ),
              ])),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _FieldLabel('Số sân con *'),
                TextFormField(
                  controller: _courtsCountCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                      hintText: '2',
                      hintStyle: AppTextStyles.caption,
                      prefixIcon: Icon(Icons.grid_view_rounded, color: AppColors.textMuted)),
                  validator: (v) => (v == null || v.isEmpty) ? 'Bắt buộc' : null,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Ví dụ: Sân A, Sân B trong cơ sở này',
                  style: AppTextStyles.caption
                      .copyWith(color: AppColors.textMuted),
                ),
              ])),
            ]),
            const SizedBox(height: AppSpacing.xl),
            // ── SECTION C: Loại sân & Dịch vụ ────────────────────
            _SectionHeader('C. Loại sân & Dịch vụ'),
            const SizedBox(height: AppSpacing.md),
            _FieldLabel('Loại sân'),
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
            _FieldLabel('Dịch vụ đi kèm'),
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
            // ── SECTION D: Thời gian hoạt động ───────────────────
            _SectionHeader('D. Thời gian hoạt động'),
            const SizedBox(height: AppSpacing.md),
            // Giờ mở/đóng
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _FieldLabel('Giờ mở cửa'),
                InkWell(
                  onTap: () async {
                    final t = await showTimePicker(context: context, initialTime: _openTime);
                    if (t != null) setState(() => _openTime = t);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.access_time, color: AppColors.textMuted),
                    ),
                    child: Text(
                      '${_openTime.hour.toString().padLeft(2,'0')}:${_openTime.minute.toString().padLeft(2,'0')}',
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  ),
                ),
              ])),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _FieldLabel('Giờ đóng cửa'),
                InkWell(
                  onTap: () async {
                    final t = await showTimePicker(context: context, initialTime: _closeTime);
                    if (t != null) setState(() => _closeTime = t);
                  },
                  child: InputDecorator(
                    decoration: InputDecoration(
                      prefixIcon: Icon(Icons.access_time_filled, color: AppColors.textMuted),
                    ),
                    child: Text(
                      '${_closeTime.hour.toString().padLeft(2,'0')}:${_closeTime.minute.toString().padLeft(2,'0')}',
                      style: const TextStyle(color: AppColors.textPrimary),
                    ),
                  ),
                ),
              ])),
            ]),
            const SizedBox(height: AppSpacing.xl),
            // ── SECTION E: Vị trí trên bản đồ ────────────────────
            _SectionHeader('E. Vị trí trên bản đồ'),
            const SizedBox(height: AppSpacing.md),
            Row(children: [
              Expanded(child: _FieldLabel('Tọa độ *')),
              TextButton.icon(
                onPressed: () async {
                  double lat = double.tryParse(_latCtrl.text.trim()) ?? 0.0;
                  double lng = double.tryParse(_lngCtrl.text.trim()) ?? 0.0;
                  final LatLng? result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MapPickerScreen(initialPosition: LatLng(lat, lng)),
                    ),
                  );
                  if (result != null) {
                    _latCtrl.text = result.latitude.toStringAsFixed(6);
                    _lngCtrl.text = result.longitude.toStringAsFixed(6);
                    setState(() {
                      _formKey.currentState?.validate();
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
              TextButton.icon(
                onPressed: getCurrentLocation,
                icon: Icon(Icons.my_location_rounded, size: 15, color: AppColors.accent),
                label: Text('Vị trí của tôi',
                    style: TextStyle(fontSize: 12, color: AppColors.accent)),
                style: TextButton.styleFrom(
                    foregroundColor: AppColors.accent,
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4)),
              ),
            ]),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _FieldLabel('Vĩ độ *'),
                  TextFormField(
                    controller: _latCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Nhập vĩ độ',
                      hintStyle: AppTextStyles.caption,
                    ),
                    onChanged: (val) {
                      _latCtrl.text = val;
                      _formKey.currentState?.validate();
                    },
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Bắt buộc';
                      return null;
                    },
                  ),
                ]),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _FieldLabel('Kinh độ *'),
                  TextFormField(
                    controller: _lngCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(color: AppColors.textPrimary),
                    decoration: InputDecoration(
                      hintText: 'Nhập kinh độ',
                      hintStyle: AppTextStyles.caption,
                    ),
                    onChanged: (val) {
                      _lngCtrl.text = val;
                      _formKey.currentState?.validate();
                    },
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Bắt buộc';
                      return null;
                    },
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: AppSpacing.sm),
            // Tip box
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: AppDecorations.chipCyan,
              child: Row(children: [
                Icon(Icons.info_outline, size: 16, color: AppColors.primary),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Tìm tọa độ tại maps.google.com — chuột phải vào vị trí → "What\'s here?"',
                    style: AppTextStyles.caption.copyWith(color: AppColors.primary),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: AppSpacing.xxl),
            _SectionHeader('F. Tùy chọn: Nhóm vào cụm sân'),
            const SizedBox(height: AppSpacing.sm),
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: AppDecorations.cardSubtle,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 16, color: AppColors.primary),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Nếu cần, bạn có thể nhóm sân này vào một cụm quản lý chung. Không bắt buộc phải chọn trước.',
                      style: AppTextStyles.caption
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _FieldLabel('Tùy chọn: Nhóm vào cụm sân'),
            _ClusterPickerField(
              selectedClusterId: _selectedClusterId,
              onChanged: (id) => setState(() => _selectedClusterId = id),
            ),
            const SizedBox(height: AppSpacing.xxl),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              style: AppButtonStyles.primaryCyan,
              child: _saving
                  ? const SizedBox(height: 20, width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('TẠO SÂN MỚI',
                      style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
            ),
            const SizedBox(height: AppSpacing.xxl),
          ]),
        ),
      ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String text;
  const _SectionHeader(this.text);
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

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: AppTextStyles.cardSubtitle.copyWith(
          color: AppColors.textSecondary,
          fontFamily: null, // use default font, not monospace
        )),
      );
}

// ── Selected cluster banner ───────────────────────────────────────────────────
/// Shows the currently selected cluster with a clear/change affordance.
class _SelectedClusterBanner extends StatelessWidget {
  final CourtCluster cluster;
  final VoidCallback onClear;

  const _SelectedClusterBanner({
    required this.cluster,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md, vertical: AppSpacing.sm + 2),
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
                Text('Cụm sân đã chọn',
                    style: AppTextStyles.meta
                        .copyWith(color: AppColors.accent.withValues(alpha: 0.7))),
                Text(
                  cluster.name,
                  style: AppTextStyles.cardTitle.copyWith(
                    color: AppColors.accent,
                    fontSize: 13,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: onClear,
            child: Icon(Icons.close_rounded,
                size: 16, color: AppColors.accent.withValues(alpha: 0.6)),
          ),
        ],
      ),
    );
  }
}

// ── Cluster picker ────────────────────────────────────────────────────────────
class _ClusterPickerField extends StatelessWidget {
  final String? selectedClusterId;
  final ValueChanged<String?> onChanged;

  const _ClusterPickerField({
    required this.selectedClusterId,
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
        // Selected cluster banner — shown when a cluster is chosen
        if (selectedClusterId != null) ...[
          _SelectedClusterBanner(
            cluster: clusters.firstWhere(
              (c) => c.id == selectedClusterId,
              orElse: () => CourtCluster(
                id: selectedClusterId!,
                name: 'Cụm đã chọn',
                ownerId: '',
                createdAt: DateTime.now(),
              ),
            ),
            onClear: () => onChanged(null),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        // Dropdown for existing clusters
        DropdownButtonFormField<String>(
          value: selectedClusterId,
          decoration: InputDecoration(
            hintText: clusters.isEmpty
                ? 'Chưa có cụm sân — tạo mới bên dưới'
                : 'Chọn cụm sân có sẵn',
            hintStyle: AppTextStyles.caption,
            prefixIcon: Icon(Icons.business_rounded, color: AppColors.textMuted),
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
        // Create new cluster inline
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
                style: AppTextStyles.cardSubtitle
                    .copyWith(color: AppColors.textSecondary, fontFamily: null)),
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
                style: AppTextStyles.cardSubtitle
                    .copyWith(color: AppColors.textSecondary, fontFamily: null)),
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
