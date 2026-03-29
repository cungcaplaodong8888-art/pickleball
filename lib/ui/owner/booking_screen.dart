import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../logic/booking_provider.dart';
import '../../logic/common/provider_listener_mixin.dart';

class BookingScreen extends StatefulWidget {
  const BookingScreen({super.key});

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen>
    with ProviderListenerMixin<BookingProvider> {

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setupProviderListener(context.read<BookingProvider>());
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BookingProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Quản lý Đặt sân')),
      body: buildWithLoading(
        isLoading: provider.isLoading,
        child: const Center(
          child: Text('Chức năng đặt sân đang được phát triển.'),
        ),
      ),
    );
  }
}
