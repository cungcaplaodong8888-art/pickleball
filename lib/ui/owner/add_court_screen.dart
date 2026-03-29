import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme/modern_theme.dart';
import '../../logic/court_provider.dart';
import 'package:provider/provider.dart';
import '../../core/utils/image_helper.dart';
import 'package:cached_network_image/cached_network_image.dart';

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
  final _latCtrl = TextEditingController();
  final _lngCtrl = TextEditingController();
  bool _saving = false;
  String? _imageUrl;
  bool _uploadingImage = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _latCtrl.dispose();
    _lngCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCourtImage() async {
    try {
      final file = await ImagePicker()
          .pickImage(source: ImageSource.gallery, imageQuality: 80);
      if (file == null) return;
      final compressedBytes = await ImageHelper.resizePostImage(file);
      if (compressedBytes == null) {
        throw 'Compression failed. Please try another image.';
      }
      if (!ImageHelper.isWithinLimit(compressedBytes, limitMb: 5)) {
        throw 'Image is too large after compression (max 5MB).';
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
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error. Please try again.'), backgroundColor: Colors.red));
    }
  }

  Future<void> _detectLocation() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permission denied.')));
        return;
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('📍 Getting location…'),
              duration: Duration(seconds: 1)));
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted) return;
      setState(() {
        _latCtrl.text = pos.latitude.toStringAsFixed(6);
        _lngCtrl.text = pos.longitude.toStringAsFixed(6);
      });
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ Location detected!'),
              duration: Duration(seconds: 2)));
    } catch (e, stack) {
      debugPrint("ERROR: $e");
      debugPrint(stack.toString());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Network error. Please try again.')));
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await Supabase.instance.client.from('courts').insert({
        'name': _nameCtrl.text.trim(),
        'address': _addressCtrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'latitude': double.tryParse(_latCtrl.text.trim()) ?? 21.0285,
        'longitude': double.tryParse(_lngCtrl.text.trim()) ?? 105.8542,
        if (_imageUrl != null) 'image_url': _imageUrl,
      });
      if (mounted) {
        await context.read<CourtProvider>().loadCourts();
        if (!mounted) return;
        Navigator.pop(context, true);
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('✅ Court added successfully!')));
      }
    } catch (e, stack) {
      debugPrint("ERROR: $e");
      debugPrint(stack.toString());
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Network error. Please try again.')));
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
        title: const Text('Add New Court',
            style: TextStyle(fontWeight: FontWeight.bold, color: ModernTheme.textPremiumDark)),
        backgroundColor: ModernTheme.surfaceWhite,
        foregroundColor: ModernTheme.textPremiumDark,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Icon
            Center(
              child: Container(
                width: 72, height: 72,
                decoration: BoxDecoration(
                  gradient: ModernTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(Icons.add_location_alt, color: Colors.white, size: 36),
              ),
            ),
            const SizedBox(height: 24),
            // Court photo
            GestureDetector(
              onTap: _pickCourtImage,
              child: Container(
                height: 140,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade300, width: 1.5),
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
                                color: Colors.black26,
                                borderRadius: BorderRadius.circular(14)))),
                        const Center(child: Icon(Icons.edit_rounded,
                            color: Colors.white, size: 28)),
                      ])
                    : Center(child: Column(mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _uploadingImage
                              ? const CircularProgressIndicator()
                              : Icon(Icons.add_photo_alternate_outlined,
                                  size: 36, color: Colors.grey.shade400),
                          const SizedBox(height: 8),
                          Text('Add Court Photo (optional)',
                              style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
                        ])),
              ),
            ),
            const SizedBox(height: 20),
            _FieldLabel('Court Name *'),
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                  hintText: 'e.g. Sân Pickleball Đống Đa',
                  prefixIcon: Icon(Icons.sports_tennis_outlined)),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Court name is required' : null,
            ),
            const SizedBox(height: 14),
            _FieldLabel('Address *'),
            TextFormField(
              controller: _addressCtrl,
              decoration: const InputDecoration(
                  hintText: 'Street address',
                  prefixIcon: Icon(Icons.location_on_outlined)),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Address is required' : null,
            ),
            const SizedBox(height: 14),
            _FieldLabel('City'),
            TextFormField(
              controller: _cityCtrl,
              decoration: const InputDecoration(
                  hintText: 'e.g. Hà Nội',
                  prefixIcon: Icon(Icons.location_city_outlined)),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _FieldLabel('Coordinates *')),
              TextButton.icon(
                onPressed: _detectLocation,
                icon: const Icon(Icons.my_location_rounded, size: 15),
                label: const Text('Use my location', style: TextStyle(fontSize: 12)),
                style: TextButton.styleFrom(
                    foregroundColor: ModernTheme.accentGreen,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)),
              ),
            ]),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _FieldLabel('Latitude *'),
                  TextFormField(
                    controller: _latCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(hintText: '21.0285'),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Required';
                      if (double.tryParse(v) == null) return 'Invalid number';
                      return null;
                    },
                  ),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _FieldLabel('Longitude *'),
                  TextFormField(
                    controller: _lngCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(hintText: '105.8542'),
                    validator: (v) {
                      if (v == null || v.isEmpty) return 'Required';
                      if (double.tryParse(v) == null) return 'Invalid number';
                      return null;
                    },
                  ),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            // Tip box
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
              ),
              child: Row(children: [
                const Icon(Icons.info_outline, size: 16, color: Colors.blue),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Find coordinates at maps.google.com — right-click your location → "What\'s here?"',
                    style: TextStyle(fontSize: 12, color: Colors.blue),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 28),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(height: 20, width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('ADD COURT',
                      style: TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
            ),
          ]),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  final String text;
  const _FieldLabel(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: ModernTheme.textPremiumDark)),
      );
}
