import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../common.dart';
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
          if (profile['nama'] != null && profile['nama'].toString().isNotEmpty) {
            _userName = profile['nama'].toString();
            widget.user.name = _userName;
          }
          if (profile['no_telp'] != null && profile['no_telp'].toString().isNotEmpty) {
            _userPhone = profile['no_telp'].toString();
          }
          if (profile['foto'] != null && profile['foto'].toString().isNotEmpty) {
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
      MaterialPageRoute(builder: (_) => const OrderHistoryView()),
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
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade600),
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
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w500)),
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

// HALAMAN RIWAYAT PESANAN

class OrderHistoryView extends StatelessWidget {
  const OrderHistoryView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, color: kGreen),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Riwayat Pesanan',
                    style: TextStyle(
                      fontSize: 25,
                      fontFamily: 'Times New Roman',
                      color: kGreen,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListenableBuilder(
                listenable: cartController,
                builder: (context, _) {
                  final orders = cartController.orders;
                  if (orders.isEmpty) {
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
                              'Belum Ada Pesanan',
                              style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: kGreen),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Pesanan yang berhasil dibuat melalui checkout akan muncul di halaman ini.',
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
                    itemCount: orders.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final order = orders[index];
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) =>
                                      OrderStatusView(order: order)),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.receipt_long_outlined,
                                        color: kGreen, size: 19),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        order.reference,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: kGreen),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE8EEE9),
                                        borderRadius:
                                            BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        order.status.label,
                                        style: const TextStyle(
                                            fontSize: 10,
                                            color: kGreen,
                                            fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Text(fmtDateTime(order.createdAt),
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey.shade600)),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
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
                            border: Border.all(color: const Color(0xFF19352B), width: 2),
                            image: (_currentPhotoUrl != null && _currentPhotoUrl!.isNotEmpty)
                                ? DecorationImage(
                                    image: NetworkImage(_currentPhotoUrl!),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: (_currentPhotoUrl == null || _currentPhotoUrl!.isEmpty)
                              ? const Icon(Icons.person, size: 48, color: Color(0xFF19352B))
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
                                child: CircularProgressIndicator(color: Colors.white),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextButton.icon(
                      onPressed: _isUploading ? null : _pickAndUploadPhoto,
                      icon: const Icon(Icons.camera_alt_outlined, size: 18, color: Color(0xFF19352B)),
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
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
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
