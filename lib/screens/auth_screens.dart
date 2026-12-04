import 'package:flutter/material.dart';

import '../common.dart';
import '../services/pickup_service.dart';
import '../services/supabase_service.dart';
import 'admin_screens.dart';
import 'main_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  DemoUser? _registeredUser;
  DemoUser? _currentUser;
  bool _isLoggedIn = false;
  AdminAccount? _currentAdmin;
  bool _showRegister = false;

  Future<void> _register(DemoUser user) async {
    // 1. Coba daftarkan ke database Supabase
    if (SupabaseService.isInitialized) {
      try {
        await SupabaseService.registerUser(
          nama: user.name,
          email: user.email,
          password: user.password,
        );
      } catch (e) {
        debugPrint('[AuthGate] Gagal register ke Supabase: $e');
        rethrow;
      }
    }

    // 2. Simpan di memori lokal sebagai registrasi sukses
    setState(() {
      _registeredUser = user;
      _showRegister = false;
    });
  }

  Future<String?> _login(String email, String password) async {
    final cleanEmail = email.trim().toLowerCase();

    // 1. Cek Akun Admin Hardcoded (Demo Offline)
    final adminDemo = findAdminAccount(cleanEmail, password);
    if (adminDemo != null) {
      setState(() => _currentAdmin = adminDemo);
      return null; // sukses
    }

    // 2. Cek Akun via Supabase Database (Jika Terhubung)
    if (SupabaseService.isInitialized) {
      try {
        final userData = await SupabaseService.loginUser(
          email: cleanEmail,
          password: password,
        );

        if (userData != null) {
          final String role = (userData['role'] ?? 'Pelanggan').toString();
          final String nama = userData['nama']?.toString() ?? 'Pengguna';

          // Routing Berdasarkan Role (Pelanggan, Admin, Resepsionis)
          if (role == 'Admin') {
            // Role Admin Pusat
            setState(() {
              _currentAdmin = AdminAccount(
                email: cleanEmail,
                password: password,
                role: AdminRole.pusat,
              );
            });
            return null; // sukses
          } else if (role == 'Resepsionis' || role == 'Staff') {
            // Role Admin Cabang / Resepsionis
            String branchName = 'IBC Jemursari-Surabaya';
            if (cleanEmail.contains('cipete')) {
              branchName = 'IBC Cipete-Jakarta';
            } else if (cleanEmail.contains('indragiri')) {
              branchName = 'IBC Indragiri-Surabaya';
            } else if (cleanEmail.contains('manyar')) {
              branchName = 'IBC Manyar Kartoarjo-Surabaya';
            } else {
              for (final b in ibcBranches) {
                final token = b.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
                final emailToken = cleanEmail.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
                if (emailToken.contains(token) || token.contains(emailToken.replaceAll('admin', ''))) {
                  branchName = b;
                  break;
                }
              }
            }

            setState(() {
              _currentAdmin = AdminAccount(
                email: cleanEmail,
                password: password,
                role: AdminRole.cabang,
                branch: branchName,
              );
            });
            return null; // sukses
          } else {
            // Role Pelanggan
            final loggedInUser = DemoUser(
              name: nama,
              email: cleanEmail,
              password: password,
            );
            setState(() {
              _currentUser = loggedInUser;
              _isLoggedIn = true;
              cartController.customerName = nama;
              SupabaseService.activeUserId = (userData['id_user'] as num?)?.toInt();
            });
            // Sambungkan keranjang, checkout, dan riwayat pesanan ke database.
            pickupService.startSession(
              idUser: SupabaseService.activeUserId,
              name: nama,
            );
            return null; // sukses
          }
        }
      } catch (e) {
        final errStr = e.toString();
        if (errStr.contains('AKUN_DIBLOKIR')) {
          return 'Akun Anda telah diblokir oleh Admin. Silakan hubungi customer service.';
        } else {
          debugPrint('Error Supabase Login: $e');
        }
      }
    }

    // 3. Fallback Cek Akun Demo Lokal
    final user = _registeredUser;
    if (user != null &&
        user.email.toLowerCase() == cleanEmail &&
        user.password == password) {
      setState(() {
        _currentUser = user;
        _isLoggedIn = true;
        cartController.customerName = user.name;
      });
      return null; // sukses
    }

    return 'Email atau kata sandi belum sesuai. Periksa kembali akun Anda.';
  }

  void _logout() {
    pickupService.endSession(); // bersihkan keranjang & riwayat akun ini
    SupabaseService.activeUserId = null;
    setState(() {
      _isLoggedIn = false;
      _currentAdmin = null;
      _currentUser = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final admin = _currentAdmin;
    if (admin != null) {
      return AdminShell(account: admin, onLogout: _logout);
    }

    if (_isLoggedIn && _currentUser != null) {
      return MainScreen(
        user: _currentUser!,
        onLogout: _logout,
      );
    }

    if (_showRegister) {
      return RegisterView(
        onRegister: _register,
        onBackToLogin: () {
          setState(() => _showRegister = false);
        },
      );
    }

    return LoginView(
      registeredUser: _registeredUser,
      onLogin: _login,
      onGoToRegister: () {
        setState(() => _showRegister = true);
      },
    );
  }
}

class LoginView extends StatefulWidget {
  final DemoUser? registeredUser;
  final Future<String?> Function(String email, String password) onLogin;
  final VoidCallback onGoToRegister;

  const LoginView({
    super.key,
    required this.registeredUser,
    required this.onLogin,
    required this.onGoToRegister,
  });

  @override
  State<LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<LoginView> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(
      text: widget.registeredUser?.email ?? '',
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    FocusScope.of(context).unfocus();

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);

    final errorMsg = await widget.onLogin(
      _emailController.text.trim(),
      _passwordController.text,
    );

    if (mounted) {
      setState(() => _isLoading = false);
      if (errorMsg != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMsg),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF2E3A34);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.restaurant, size: 65, color: primaryColor),
                  const SizedBox(height: 20),
                  const Text(
                    'IBC Dining',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Times New Roman',
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Silakan masuk untuk melanjutkan',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                  const SizedBox(height: 35),
                  const Text('Email',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      hintText: 'Masukkan email',
                      prefixIcon: const Icon(Icons.email_outlined),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isEmpty) return 'Email wajib diisi';
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                          .hasMatch(email)) {
                        return 'Format email tidak valid';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  const Text('Kata Sandi',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submitLogin(),
                    decoration: InputDecoration(
                      hintText: 'Masukkan kata sandi',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Tampilkan kata sandi'
                            : 'Sembunyikan kata sandi',
                        icon: Icon(_obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: Colors.grey.shade300),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Kata sandi wajib diisi';
                      }
                      if (value.length < 6) {
                        return 'Kata sandi minimal 6 karakter';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _submitLogin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('Masuk',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('Belum memiliki akun?',
                          style: TextStyle(color: Colors.black54)),
                      TextButton(
                        onPressed: widget.onGoToRegister,
                        child: const Text('Daftar',
                            style: TextStyle(
                                color: primaryColor,
                                fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class RegisterView extends StatefulWidget {
  final Future<void> Function(DemoUser) onRegister;
  final VoidCallback onBackToLogin;

  const RegisterView({
    super.key,
    required this.onRegister,
    required this.onBackToLogin,
  });

  @override
  State<RegisterView> createState() => _RegisterViewState();
}

class _RegisterViewState extends State<RegisterView> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitRegister() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);

    try {
      await widget.onRegister(
        DemoUser(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
        ),
      );

      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Pendaftaran berhasil. Silakan masuk menggunakan akun Anda.'),
            backgroundColor: Color(0xFF19352B),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        final msg = e.toString().replaceAll('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    }
  }

  InputDecoration _decoration(String hint, IconData icon, {Widget? suffix}) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: Colors.grey.shade300),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF2E3A34);

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.restaurant, size: 58, color: green),
                  const SizedBox(height: 16),
                  const Text(
                    'Buat Akun',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Times New Roman',
                      color: green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Daftarkan diri untuk menikmati layanan IBC Dining',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: Colors.grey),
                  ),
                  const SizedBox(height: 28),
                  const Text('Nama Lengkap',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: _decoration(
                        'Masukkan nama lengkap', Icons.person_outline),
                    validator: (value) => (value == null ||
                            value.trim().isEmpty)
                        ? 'Nama wajib diisi'
                        : null,
                  ),
                  const SizedBox(height: 16),
                  const Text('Email',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        _decoration('Masukkan email', Icons.email_outlined),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (email.isEmpty) return 'Email wajib diisi';
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                          .hasMatch(email)) {
                        return 'Format email tidak valid';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Kata Sandi',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: _decoration(
                      'Minimal 6 karakter',
                      Icons.lock_outline,
                      suffix: IconButton(
                        onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword),
                        icon: Icon(_obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Kata sandi wajib diisi';
                      }
                      if (value.length < 6) {
                        return 'Kata sandi minimal 6 karakter';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Konfirmasi Kata Sandi',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _confirmPasswordController,
                    obscureText: _obscureConfirmPassword,
                    decoration: _decoration(
                      'Ulangi kata sandi',
                      Icons.lock_outline,
                      suffix: IconButton(
                        onPressed: () => setState(() =>
                            _obscureConfirmPassword =
                                !_obscureConfirmPassword),
                        icon: Icon(_obscureConfirmPassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Konfirmasi kata sandi wajib diisi';
                      }
                      if (value != _passwordController.text) {
                        return 'Kata sandi tidak sama';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 26),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _submitRegister,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: green,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('Daftar',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: widget.onBackToLogin,
                    child: const Text('Sudah memiliki akun? Masuk',
                        style: TextStyle(color: green)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
