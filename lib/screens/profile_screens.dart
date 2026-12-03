import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../common.dart';
import '../services/history_service.dart';
import '../services/supabase_service.dart';
import 'cart_screens.dart';

// HALAMAN PROFIL

class ProfileView extends StatefulWidget {
  static const Color primaryColor = Color(0xFF19352B);

  final DemoUser user;
  final VoidCallback onLogout;

  const ProfileView({
    super.key,
    required this.user,
    required this.onLogout,
  });

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  late String _userName;
  late String _userEmail;
  String _userPhone = '-';
  String? _userPhotoUrl;

  @override
  void initState() {
    super.initState();
    _userName = widget.user.name;
    _userEmail = widget.user.email;
    _loadUserProfile();
  }

  Future<void> _loadUserProfile() async {
    if (!SupabaseService.isInitialized) return;

    try {
      final profile = await SupabaseService.fetchUserProfile(_userEmail);
      if (profile != null && mounted) {
        setState(() {
          if (profile['nama'] != null &&
              profile['nama'].toString().isNotEmpty) {
            _userName = profile['nama'].toString();
            widget.user.name = _userName;
          }
          if (profile['no_telp'] != null &&
              profile['no_telp'].toString().isNotEmpty) {
            _userPhone = profile['no_telp'].toString();
          }
          if (profile['foto'] != null &&
              profile['foto'].toString().isNotEmpty) {
            _userPhotoUrl = profile['foto'].toString();
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading user profile: $e');
    }
  }

  void _confirmLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Keluar dari akun?'),
          content:
          const Text('Apakah Anda yakin ingin keluar dari IBC Dining?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                widget.onLogout();
              },
              child: const Text('Keluar'),
            ),
          ],
        );
      },
    );
  }

  void _openEditProfile() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF7F8F6),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => EditProfileView(
        initialName: _userName,
        initialEmail: _userEmail,
        initialPhone: _userPhone == '-' ? '' : _userPhone,
        initialPhotoUrl: _userPhotoUrl,
        onSave: (newName, newPhone, newPhotoUrl) {
          final cleanedName = newName.trim();
          if (cleanedName.isEmpty) return;
          setState(() {
            _userName = cleanedName;
            widget.user.name = cleanedName;
            cartController.customerName = cleanedName;
            _userPhone = newPhone.trim().isEmpty ? '-' : newPhone.trim();
            if (newPhotoUrl != null) {
              _userPhotoUrl = newPhotoUrl;
            }
          });
        },
      ),
    );
  }

  void _openOrderHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrderHistoryView(userEmail: _userEmail),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        children: [
          const Text(
            'Profil',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w500,
              fontFamily: 'Times New Roman',
              color: ProfileView.primaryColor,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              // Avatar Foto Profil User
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7ECE8),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFD7DED9), width: 2),
                  image: (_userPhotoUrl != null && _userPhotoUrl!.isNotEmpty)
                      ? DecorationImage(
                    image: NetworkImage(_userPhotoUrl!),
                    fit: BoxFit.cover,
                  )
                      : null,
                ),
                child: (_userPhotoUrl == null || _userPhotoUrl!.isEmpty)
                    ? const Icon(Icons.person_outline,
                    color: ProfileView.primaryColor, size: 28)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Halo,',
                        style: TextStyle(fontSize: 11, color: Colors.grey)),
                    const SizedBox(height: 2),
                    Text(
                      _userName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: ProfileView.primaryColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$_userEmail${_userPhone != '-' ? ' • $_userPhone' : ''}',
                      style:
                      TextStyle(fontSize: 12, color: Colors.grey.shade600),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: _openEditProfile,
                style: OutlinedButton.styleFrom(
                  foregroundColor: ProfileView.primaryColor,
                  side: const BorderSide(color: Color(0xFFD8DED9)),
                  backgroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  textStyle: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600),
                ),
                child: const Text('Edit Profil'),
              ),
            ],
          ),
          const SizedBox(height: 28),
          const Text(
            'Akun',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: ProfileView.primaryColor),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _openOrderHistory,
            style: OutlinedButton.styleFrom(
              foregroundColor: ProfileView.primaryColor,
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFD8DED9)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            ),
            child: const Row(
              children: [
                Icon(Icons.receipt_long_outlined, size: 18),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Riwayat Pesanan',
                      style:
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                ),
                Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _confirmLogout(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: ProfileView.primaryColor,
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFD8DED9)),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.logout, size: 16),
                SizedBox(width: 10),
                Text('Keluar dari Akun',
                    style:
                    TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// HALAMAN RIWAYAT PESANAN (PICKUP + RESERVASI REGULAR & EVENT)

class OrderHistoryView extends StatefulWidget {
  final String? userEmail;

  const OrderHistoryView({super.key, this.userEmail});

  @override
  State<OrderHistoryView> createState() => _OrderHistoryViewState();
}

class _OrderHistoryViewState extends State<OrderHistoryView> {
  String _selectedFilter = 'Semua'; // 'Semua', 'Pesanan', 'Reservasi', 'Batal'
  bool _isLoadingReservations = false;
  List<UserReservationHistoryItem> _reservations = [];

  @override
  void initState() {
    super.initState();
    _loadReservations();
  }

  Future<void> _loadReservations() async {
    if (!SupabaseService.isInitialized) return;
    setState(() => _isLoadingReservations = true);

    try {
      final items = await ReservationHistoryService.fetchHistory(
        idUser: SupabaseService.activeUserId,
        email: widget.userEmail,
      );
      if (!mounted) return;
      setState(() {
        _reservations = items;
      });
    } catch (e) {
      debugPrint('[OrderHistoryView] Error _loadReservations: $e');
    } finally {
      if (mounted) setState(() => _isLoadingReservations = false);
    }
  }

  void _showReservationDetail(UserReservationHistoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  item.code,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: kGreen,
                  ),
                ),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: item.isCancelled
                        ? Colors.red.withValues(alpha: 0.12)
                        : const Color(0xFFE8EEE9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    item.statusLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: item.isCancelled ? Colors.red : kGreen,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _detailRow('Jenis Reservasi', item.jenisReservasi),
            _detailRow('Cabang', item.cabang),
            _detailRow('Jadwal', '${item.tanggal} · ${item.waktu}'),
            _detailRow('Rincian', item.detailSingkat),
            if (item.totalEstimasi > 0)
              _detailRow('Total Estimasi', rupiah(item.totalEstimasi)),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(label,
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: kGreen),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, color: kGreen),
                  ),
                  const SizedBox(width: 4),
                  const Expanded(
                    child: Text(
                      'Riwayat Pesanan',
                      style: TextStyle(
                        fontSize: 25,
                        fontFamily: 'Times New Roman',
                        color: kGreen,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _loadReservations,
                    icon: const Icon(Icons.refresh, color: kGreen),
                    tooltip: 'Muat ulang histori',
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: Row(
                children: [
                  for (final filter in const [
                    'Semua',
                    'Pesanan',
                    'Reservasi',
                    'Batal',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter, style: const TextStyle(fontSize: 12)),
                        selected: _selectedFilter == filter,
                        selectedColor: kGreen,
                        labelStyle: TextStyle(
                          color: _selectedFilter == filter
                              ? Colors.white
                              : kGreen,
                          fontWeight: FontWeight.w600,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedFilter = filter),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: cartController,
                builder: (context, _) {
                  final List<Widget> entries = [];

                  // 1. Histori Pesanan Pickup
                  if (_selectedFilter == 'Semua' ||
                      _selectedFilter == 'Pesanan' ||
                      _selectedFilter == 'Batal') {
                    for (final order in cartController.orders) {
                      final isOrderCancelled =
                      order.status.label.toLowerCase().contains('batal');
                      if (_selectedFilter == 'Batal' && !isOrderCancelled) {
                        continue;
                      }

                      entries.add(
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => OrderStatusView(order: order),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(Icons.takeout_dining_outlined,
                                          color: kGreen, size: 19),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${order.reference} · Pickup',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: kGreen),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: isOrderCancelled
                                              ? Colors.red.withValues(alpha: 0.12)
                                              : const Color(0xFFE8EEE9),
                                          borderRadius:
                                          BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          order.status.label,
                                          style: TextStyle(
                                              fontSize: 10,
                                              color: isOrderCancelled
                                                  ? Colors.red
                                                  : kGreen,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Text(fmtDateTime(order.createdAt),
                                      style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade600)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  }

                  // 2. Histori Reservasi (Regular & Event, Berhasil & Batal)
                  if (_selectedFilter == 'Semua' ||
                      _selectedFilter == 'Reservasi' ||
                      _selectedFilter == 'Batal') {
                    for (final rsv in _reservations) {
                      if (_selectedFilter == 'Batal' && !rsv.isCancelled) {
                        continue;
                      }

                      entries.add(
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () => _showReservationDetail(rsv),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        rsv.jenisReservasi == 'Regular'
                                            ? Icons.table_restaurant_outlined
                                            : Icons.celebration_outlined,
                                        color: rsv.isCancelled
                                            ? Colors.red
                                            : kGreen,
                                        size: 19,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${rsv.code} · Reservasi ${rsv.jenisReservasi}',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: kGreen),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        decoration: BoxDecoration(
                                          color: rsv.isCancelled
                                              ? Colors.red.withValues(alpha: 0.12)
                                              : const Color(0xFFE8EEE9),
                                          borderRadius:
                                          BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          rsv.statusLabel,
                                          style: TextStyle(
                                              fontSize: 10,
                                              color: rsv.isCancelled
                                                  ? Colors.red
                                                  : kGreen,
                                              fontWeight: FontWeight.w600),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    rsv.detailSingkat,
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: Colors.black87),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${rsv.cabang} · ${rsv.tanggal} (${rsv.waktu})',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }
                  }

                  if (_isLoadingReservations && entries.isEmpty) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  if (entries.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.receipt_long_outlined,
                                size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 16),
                            const Text(
                              'Belum Ada Riwayat',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: kGreen),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Riwayat pesanan dan reservasi (baik berhasil maupun batal) akan muncul di halaman ini.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 13,
                                  color: Colors.grey.shade600,
                                  height: 1.4),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) => entries[index],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// HALAMAN EDIT PROFIL

class EditProfileView extends StatefulWidget {
  final String initialName;
  final String initialEmail;
  final String initialPhone;
  final String? initialPhotoUrl;
  final Function(String newName, String newPhone, String? newPhotoUrl) onSave;

  const EditProfileView({
    super.key,
    required this.initialName,
    required this.initialEmail,
    required this.initialPhone,
    this.initialPhotoUrl,
    required this.onSave,
  });

  @override
  State<EditProfileView> createState() => _EditProfileViewState();
}

class _EditProfileViewState extends State<EditProfileView> {
  late TextEditingController _nameController;
  late TextEditingController _phoneController;
  String? _currentPhotoUrl;
  bool _isUploading = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _phoneController = TextEditingController(text: widget.initialPhone);
    _currentPhotoUrl = widget.initialPhotoUrl;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickAndUploadPhoto() async {
    try {
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      setState(() => _isUploading = true);

      final uploadedUrl = await SupabaseService.uploadProfilePicture(
        email: widget.initialEmail,
        imageFile: pickedFile,
      );

      if (mounted) {
        setState(() {
          _currentPhotoUrl = uploadedUrl;
          _isUploading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Foto profil berhasil diunggah!'),
            backgroundColor: Color(0xFF19352B),
          ),
        );
      }
    } catch (e) {
      debugPrint('Gagal upload foto: $e');
      if (mounted) {
        setState(() => _isUploading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal unggah foto: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  Future<void> _submitSave() async {
    final newName = _nameController.text.trim();
    final newPhone = _phoneController.text.trim();

    if (newName.isEmpty) return;

    setState(() => _isSaving = true);

    try {
      if (SupabaseService.isInitialized) {
        await SupabaseService.updateUserProfile(
          email: widget.initialEmail,
          newName: newName,
          newPhone: newPhone,
          newFotoUrl: _currentPhotoUrl,
        );
      }

      if (mounted) {
        widget.onSave(newName, newPhone, _currentPhotoUrl);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Profil berhasil diperbarui!'),
            backgroundColor: Color(0xFF19352B),
          ),
        );
      }
    } catch (e) {
      debugPrint('Gagal simpan profil: $e');
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan profil: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: 0.9,
      child: Container(
        color: const Color(0xFFF7F8F6),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(color: const Color(0xFFE0E0E0)),
                      ),
                      child: const Icon(
                        Icons.close,
                        color: Color(0xFF19352B),
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Edit Profil',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w500,
                      fontFamily: 'Times New Roman',
                      color: Color(0xFF19352B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),

              // Foto Profil & Tombol Ganti Foto
              Center(
                child: Column(
                  children: [
                    Stack(
                      children: [
                        Container(
                          width: 90,
                          height: 90,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFE7ECE8),
                            border: Border.all(
                                color: const Color(0xFF19352B), width: 2),
                            image: (_currentPhotoUrl != null &&
                                _currentPhotoUrl!.isNotEmpty)
                                ? DecorationImage(
                              image: NetworkImage(_currentPhotoUrl!),
                              fit: BoxFit.cover,
                            )
                                : null,
                          ),
                          child: (_currentPhotoUrl == null ||
                              _currentPhotoUrl!.isEmpty)
                              ? const Icon(Icons.person,
                              size: 48, color: Color(0xFF19352B))
                              : null,
                        ),
                        if (_isUploading)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withValues(alpha: 0.4),
                              ),
                              child: const Center(
                                child: CircularProgressIndicator(
                                    color: Colors.white),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: _isUploading ? null : _pickAndUploadPhoto,
                      icon: const Icon(Icons.camera_alt_outlined,
                          size: 18, color: Color(0xFF19352B)),
                      label: const Text(
                        'Ganti Foto Profil',
                        style: TextStyle(
                          color: Color(0xFF19352B),
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Field Nama Lengkap
              const Text(
                'Nama Lengkap',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF19352B),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF19352B),
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF19352B)),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Field Nomor Telepon
              const Text(
                'Nomor Telepon / HP',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF19352B),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF19352B),
                ),
                decoration: InputDecoration(
                  hintText: 'Contoh: 081234567890',
                  filled: true,
                  fillColor: Colors.white,
                  contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFF19352B)),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // Field Email
              const Text(
                'Email (Tidak dapat diubah)',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF19352B),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.initialEmail,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _submitSave,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF19352B),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2),
                  )
                      : const Text(
                    'Simpan Profil',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}