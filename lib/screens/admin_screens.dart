import 'dart:typed_data';
import 'admin_pesanan_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'admin_artikel_screen.dart';
import 'admin_pelanggan_page.dart';
import 'admin_reservasi_page.dart';

import '../common.dart';
import '../services/supabase_service.dart';

// ==========================================
// AKUN ADMIN
// ==========================================

enum AdminRole { pusat, cabang }

class AdminAccount {
  final String email;
  final String password;
  final AdminRole role;
  final String? branch;

  const AdminAccount({
    required this.email,
    required this.password,
    required this.role,
    this.branch,
  });

  bool get isPusat => role == AdminRole.pusat;
}

const List<AdminAccount> adminAccounts = [
  AdminAccount(
    email: 'adminibcdining@gmail.com',
    password: 'admin123',
    role: AdminRole.pusat,
  ),
  AdminAccount(
    email: 'admin.jemursari@gmail.com',
    password: 'cabang123',
    role: AdminRole.cabang,
    branch: 'IBC Jemursari-Surabaya',
  ),
  AdminAccount(
    email: 'admin.cipete@gmail.com',
    password: 'cabang123',
    role: AdminRole.cabang,
    branch: 'IBC Cipete-Jakarta',
  ),
];

AdminAccount? findAdminAccount(String email, String password) {
  final e = email.trim().toLowerCase();

  for (final a in adminAccounts) {
    if (a.email == e && a.password == password) return a;
  }

  return null;
}

// ==========================================
// DATA MENU ADMIN (SUPABASE)
// ==========================================

class AdminMenuItem {
  final int id;
  final String branch;
  final int? idCabang;
  final String tipeMenu;

  String name;
  String category;
  int price;
  String description;
  bool available;
  String? photoUrl;

  AdminMenuItem({
    required this.id,
    required this.branch,
    required this.idCabang,
    required this.tipeMenu,
    required this.name,
    required this.category,
    required this.price,
    required this.description,
    required this.available,
    this.photoUrl,
  });

  bool get isMenuUmum => tipeMenu == 'umum';
}

class AdminMenuStore extends ChangeNotifier {
  final List<AdminMenuItem> _items = [];
  final Set<String> _loadedBranches = {};
  final Set<String> _loadingBranches = {};
  final Map<String, String> _errors = {};

  Future<int?> branchIdOf(String branch) {
    return SupabaseService.resolveBranchId(branch);
  }

  bool isLoading(String branch) => _loadingBranches.contains(branch);

  String? errorOf(String branch) => _errors[branch];

  bool isLoaded(String branch) => _loadedBranches.contains(branch);

  List<AdminMenuItem> itemsOf(String branch) {
    return _items.where((e) => e.branch == branch).toList();
  }

  // ==========================================
  // MEMUAT MENU UMUM + MENU CABANG
  // ==========================================

  Future<void> loadBranch(
      String branch, {
        bool forceRefresh = false,
      }) async {
    if (_loadingBranches.contains(branch)) return;

    if (_loadedBranches.contains(branch) && !forceRefresh) return;

    _loadingBranches.add(branch);
    _errors.remove(branch);
    notifyListeners();

    try {
      final idCabang = await SupabaseService.resolveBranchId(branch);

      if (idCabang == null) {
        throw Exception('Cabang belum terdaftar di database.');
      }

      final rows = await SupabaseService.fetchMenus(
        idCabang: idCabang,
      );

      _items.removeWhere((e) => e.branch == branch);

      for (final row in rows) {
        _items.add(
          AdminMenuItem(
            id: (row['id_menu'] as num).toInt(),
            branch: branch,
            idCabang: (row['id_cabang'] as num?)?.toInt(),
            tipeMenu: row['tipe_menu']?.toString() ?? 'cabang',
            name: row['nama_menu']?.toString() ?? '',
            category: row['kategori_menu']?.toString() ?? 'Makanan',
            price: (row['harga'] as num?)?.toInt() ?? 0,
            description: row['deskripsi']?.toString() ?? '',
            available: row['status']?.toString() == 'Tersedia',
            photoUrl: row['foto']?.toString(),
          ),
        );
      }

      _loadedBranches.add(branch);
    } catch (e) {
      _errors[branch] = 'Gagal memuat menu: $e';
    } finally {
      _loadingBranches.remove(branch);
      notifyListeners();
    }
  }

  // ==========================================
  // TAMBAH MENU
  // ==========================================

  Future<void> add({
    required String branch,
    required bool isPusat,
    required String name,
    required String category,
    required int price,
    required String description,
    required bool available,
    String? photoUrl,
  }) async {
    final idCabang = isPusat
        ? null
        : await SupabaseService.resolveBranchId(branch);

    if (!isPusat && idCabang == null) {
      throw Exception('Cabang ini belum terdaftar di database.');
    }

    final tipeMenu = isPusat ? 'umum' : 'cabang';

    final row = await SupabaseService.insertMenu(
      idCabang: idCabang,
      tipeMenu: tipeMenu,
      namaMenu: name,
      kategori: category,
      harga: price,
      deskripsi: description,
      photo: photoUrl,
      status: available ? 'Tersedia' : 'Disembunyikan',
    );

    final idMenu = (row['id_menu'] as num).toInt();
    final savedPhoto = row['foto']?.toString() ?? photoUrl;

    if (isPusat) {
      // Menu umum langsung dimasukkan ke seluruh cabang
      // yang sudah pernah dimuat.
      final branches = <String>{..._loadedBranches, branch};

      for (final branchName in branches) {
        _items.removeWhere(
              (e) => e.id == idMenu && e.branch == branchName,
        );

        _items.add(
          AdminMenuItem(
            id: idMenu,
            branch: branchName,
            idCabang: null,
            tipeMenu: 'umum',
            name: name,
            category: category,
            price: price,
            description: description,
            available: available,
            photoUrl: savedPhoto,
          ),
        );
      }
    } else {
      _items.add(
        AdminMenuItem(
          id: idMenu,
          branch: branch,
          idCabang: idCabang,
          tipeMenu: 'cabang',
          name: name,
          category: category,
          price: price,
          description: description,
          available: available,
          photoUrl: savedPhoto,
        ),
      );
    }

    notifyListeners();
  }

  // ==========================================
  // EDIT MENU
  // ==========================================

  Future<void> update(
      AdminMenuItem item, {
        required String branch,
        required bool isPusat,
        required String name,
        required String category,
        required int price,
        required String description,
        required bool available,
        String? photoUrl,
      }) async {
    if (isPusat && item.tipeMenu != 'umum') {
      throw Exception('Admin Pusat hanya dapat mengubah Menu Umum.');
    }

    if (!isPusat) {
      final idCabang = await SupabaseService.resolveBranchId(branch);

      if (item.tipeMenu != 'cabang' || item.idCabang != idCabang) {
        throw Exception('Anda tidak memiliki akses mengubah menu ini.');
      }
    }

    final row = await SupabaseService.updateMenu(
      idMenu: item.id,
      namaMenu: name,
      kategori: category,
      harga: price,
      deskripsi: description,
      photo: photoUrl,
      status: available ? 'Tersedia' : 'Disembunyikan',
    );

    // Jika menu umum, perbarui semua salinannya di daftar cabang.
    for (final menu in _items.where((e) => e.id == item.id)) {
      menu.name = name;
      menu.category = category;
      menu.price = price;
      menu.description = description;
      menu.available = available;
      menu.photoUrl = row['foto']?.toString() ?? menu.photoUrl;
    }

    notifyListeners();
  }

  // ==========================================
  // HAPUS MENU
  // ==========================================

  Future<void> remove(
      AdminMenuItem item, {
        required String branch,
        required bool isPusat,
      }) async {
    if (isPusat && item.tipeMenu != 'umum') {
      throw Exception('Admin Pusat hanya dapat menghapus Menu Umum.');
    }

    if (!isPusat) {
      final idCabang = await SupabaseService.resolveBranchId(branch);

      if (item.tipeMenu != 'cabang' || item.idCabang != idCabang) {
        throw Exception('Anda tidak memiliki akses menghapus menu ini.');
      }
    }

    await SupabaseService.deleteMenu(item.id);

    // Hapus semua salinan menu dengan ID yang sama.
    _items.removeWhere((e) => e.id == item.id);

    notifyListeners();
  }
}

final AdminMenuStore adminMenuStore = AdminMenuStore();

// ==========================================
// KERANGKA ADMIN: SIDEBAR + HEADER
// ==========================================

class AdminShell extends StatefulWidget {
  final AdminAccount account;
  final VoidCallback onLogout;

  const AdminShell({
    super.key,
    required this.account,
    required this.onLogout,
  });

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  List<(String, IconData)> get _menus => [
    ('Dashboard', Icons.dashboard_outlined),
    ('Menu', Icons.restaurant_menu),
    ('Pesanan', Icons.receipt_long_outlined),
    ('Reservasi', Icons.event_note_outlined),
    ('Artikel & Promo', Icons.campaign_outlined),
    ('Pelanggan', Icons.people_outline),
    if (widget.account.isPusat)
      ('Cashflow', Icons.payments_outlined),
  ];

  int _index = 0;
  late String _branch;

  @override
  void initState() {
    super.initState();
    _branch = widget.account.branch ?? ibcBranches.first;
  }

  void _select(int i, bool wide) {
    setState(() => _index = i);
    if (!wide) Navigator.of(context).pop();
  }

  void _confirmLogout() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari akun admin?'),
        content: const Text('Anda akan kembali ke halaman login.'),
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
      ),
    );
  }

  Widget _sidebar(bool wide) {
    return Container(
      color: Colors.white,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Text(
                widget.account.isPusat ? 'Admin Pusat' : 'Admin Cabang',
                style: const TextStyle(
                  fontSize: 20,
                  fontFamily: 'Times New Roman',
                  color: kGreen,
                ),
              ),
            ),
            const Divider(height: 1, color: kBorder),
            const SizedBox(height: 12),
            for (int i = 0; i < _menus.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 3,
                ),
                child: Material(
                  color: _index == i ? kGreen : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => _select(i, wide),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _menus[i].$2,
                            size: 18,
                            color: _index == i ? Colors.white : kMuted,
                          ),
                          const SizedBox(width: 10),
                          Text(
                            _menus[i].$1,
                            style: TextStyle(
                              fontSize: 13,
                              color: _index == i ? Colors.white : kGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            const Spacer(),
            const Divider(height: 1, color: kBorder),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Akses Administrator',
                    style: TextStyle(fontSize: 11, color: kMuted),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _confirmLogout,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: kGreen,
                        side: const BorderSide(color: kBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: const Text('Keluar'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(bool wide) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: kBorder)),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            if (!wide)
              Builder(
                builder: (ctx) => IconButton(
                  icon: const Icon(Icons.menu, color: kGreen),
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFE7ECE8),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: kBorder),
              ),
              child: const Icon(
                Icons.person_outline,
                color: kGreen,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.account.isPusat
                        ? 'Administrator Pusat'
                        : 'Administrator Cabang',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kGreen,
                    ),
                  ),
                  Text(
                    widget.account.isPusat
                        ? 'Memantau semua cabang'
                        : _branch,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: kMuted),
                  ),
                ],
              ),
            ),
            if (widget.account.isPusat &&
                _menus[_index].$1 != 'Cashflow')
              SizedBox(
                width: wide ? 300 : 170,
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: kBorder),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: _branch,
                      style: const TextStyle(
                        fontSize: 12,
                        color: kGreen,
                      ),
                      items: ibcBranches
                          .map(
                            (b) => DropdownMenuItem(
                          value: b,
                          child: Text(
                            b,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _branch = v);
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _page() {
    switch (_index) {
      case 0:
        return AdminDashboardPage(
          key: ValueKey('dash-$_branch'),
          branch: _branch,
        );
      case 1:
        return AdminMenuPage(
          key: ValueKey('menu-$_branch'),
          branch: _branch,
          isPusat: widget.account.isPusat,
        );
      case 2:
        return AdminPesananPage(
          key: ValueKey('psn-$_branch'),
          branch: _branch,
        );
      case 3:
        return AdminReservasiPage(
          key: ValueKey('rsv-$_branch'),
          branch: _branch,
        );
      case 4:
        return const AdminArtikelPage();
      case 5:
        return const AdminPelangganPage();
      case 6:
        return const AdminCashflowPage();
      default:
        return _AdminPlaceholder(title: _menus[_index].$1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F7F5),
      drawer: wide ? null : Drawer(child: _sidebar(false)),
      body: Row(
        children: [
          if (wide)
            SizedBox(
              width: 240,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  border: Border(right: BorderSide(color: kBorder)),
                ),
                child: _sidebar(true),
              ),
            ),
          Expanded(
            child: Column(
              children: [
                _header(wide),
                Expanded(child: _page()),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// DASHBOARD & PLACEHOLDER
// ==========================================

class AdminDashboardPage extends StatefulWidget {
  final String branch;

  const AdminDashboardPage({
    super.key,
    required this.branch,
  });

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  int _omsetHariIni = 0;
  int _pesananPickupCount = 0;
  int _reservasiRegularCount = 0;
  int _reservasiEventCount = 0;
  List<Map<String, dynamic>> _recentOrders = [];
  List<Map<String, dynamic>> _recentReservations = [];
  Map<String, dynamic> _areaCapacityData = {};
  List<dynamic> _activeEvents = [];
  List<dynamic> _roomStatuses = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  @override
  void didUpdateWidget(AdminDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branch != widget.branch) {
      _loadStats();
    }
  }

  Future<void> _loadStats() async {
    if (!SupabaseService.isInitialized) return;

    setState(() => _isLoading = true);

    try {
      adminMenuStore.loadBranch(widget.branch);

      final branchId = await adminMenuStore.branchIdOf(widget.branch);

      if (branchId == null) {
        if (mounted) {
          setState(() {
            _omsetHariIni = 0;
            _pesananPickupCount = 0;
            _reservasiRegularCount = 0;
            _reservasiEventCount = 0;
            _recentOrders = [];
            _recentReservations = [];
            _areaCapacityData = {};
            _activeEvents = [];
            _roomStatuses = [];
          });
        }
        return;
      }

      final stats = await SupabaseService.fetchAdminDashboardStats(
        branch: widget.branch,
        idCabang: branchId,
      );

      final capData =
      await SupabaseService.fetchAreaAndRoomCapacityStatus(branchId);

      if (mounted) {
        setState(() {
          _omsetHariIni = stats['omsetHariIni'] as int? ?? 0;
          _pesananPickupCount =
              stats['pesananPickupCount'] as int? ?? 0;
          _reservasiRegularCount =
              stats['reservasiRegularCount'] as int? ?? 0;
          _reservasiEventCount =
              stats['reservasiEventCount'] as int? ?? 0;

          _recentOrders = (stats['recentOrders'] as List?)
              ?.cast<Map<String, dynamic>>() ??
              [];

          _recentReservations = (stats['recentReservations'] as List?)
              ?.cast<Map<String, dynamic>>() ??
              [];

          _areaCapacityData =
              capData['areas'] as Map<String, dynamic>? ?? {};

          _activeEvents = capData['events'] as List<dynamic>? ?? [];
          _roomStatuses = capData['rooms'] as List<dynamic>? ?? [];
        });
      }
    } catch (e) {
      debugPrint('[AdminDashboardPage] Error loading stats: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _stat(
      String label,
      String value,
      IconData icon, {
        Color? iconColor,
      }) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (iconColor ?? kGreen).withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              icon,
              color: iconColor ?? kGreen,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: kGreen,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: kMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([adminMenuStore, cartController]),
      builder: (context, _) {
        final items = adminMenuStore.itemsOf(widget.branch);
        final available = items.where((e) => e.available).length;
        final isWide = MediaQuery.of(context).size.width >= 900;

        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dashboard Cabang',
                      style: TextStyle(
                        fontSize: 28,
                        fontFamily: 'Times New Roman',
                        color: kGreen,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ringkasan data real-time untuk ${widget.branch}',
                      style: const TextStyle(
                        fontSize: 13,
                        color: kMuted,
                      ),
                    ),
                  ],
                ),
                Chip(
                  avatar: const Icon(
                    Icons.storefront,
                    size: 16,
                    color: kGreen,
                  ),
                  label: Text(
                    widget.branch,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kGreen,
                    ),
                  ),
                  backgroundColor: Colors.white,
                  side: const BorderSide(color: kBorder),
                ),
              ],
            ),
            const SizedBox(height: 20),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(color: kGreen),
              ),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                _stat(
                  'Omset Hari Ini',
                  rupiah(_omsetHariIni),
                  Icons.payments_outlined,
                  iconColor: Colors.green,
                ),
                _stat(
                  'Pesanan Pickup',
                  '$_pesananPickupCount Pesanan',
                  Icons.receipt_long_outlined,
                  iconColor: Colors.orange,
                ),
                _stat(
                  'Reservasi Regular',
                  '$_reservasiRegularCount Reservasi',
                  Icons.event_seat_outlined,
                  iconColor: Colors.blue,
                ),
                _stat(
                  'Reservasi Event',
                  '$_reservasiEventCount Event',
                  Icons.celebration,
                  iconColor: Colors.purple,
                ),
                _stat(
                  'Reservasi Berlangsung',
                  '${_reservasiRegularCount + _reservasiEventCount} Aktif',
                  Icons.event_available,
                  iconColor: Colors.indigo,
                ),
                _stat(
                  'Total Menu',
                  '${items.length} Menu',
                  Icons.restaurant_menu,
                ),
                _stat(
                  'Menu Tersedia',
                  '$available Menu',
                  Icons.check_circle_outline,
                  iconColor: Colors.teal,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: kBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.table_restaurant,
                        color: kGreen,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Status Kapasitas Area & Ruangan',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: kGreen,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: _buildAreaStatusTiles(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildRecentOrdersCard()),
                  const SizedBox(width: 16),
                  Expanded(child: _buildRecentReservationsCard()),
                ],
              )
            else ...[
              _buildRecentOrdersCard(),
              const SizedBox(height: 16),
              _buildRecentReservationsCard(),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _buildAreaStatusTiles() {
    final defaultAreas = {
      'Indoor Non-Smoking': {'total': 20, 'terisi': 0},
      'Indoor Smoking': {'total': 10, 'terisi': 0},
      'Outdoor Garden': {'total': 15, 'terisi': 0},
    };

    final areasToUse =
    _areaCapacityData.isNotEmpty ? _areaCapacityData : defaultAreas;

    final List<Widget> tiles = [];

    areasToUse.forEach((areaName, val) {
      final map = val as Map<String, dynamic>;
      final total = (map['total'] as num?)?.toInt() ?? 40;
      final terisi = (map['terisi'] as num?)?.toInt() ?? 0;
      final tersedia = (total - terisi).clamp(0, total);

      final icon = switch (areaName) {
        'Indoor Smoking' => Icons.smoking_rooms,
        'Outdoor Garden' => Icons.deck,
        _ => Icons.ac_unit,
      };

      tiles.add(
        _areaStatusTile(
          areaName,
          '$tersedia Tersedia',
          '$terisi Terisi',
          icon,
        ),
      );
    });

    if (_roomStatuses.isNotEmpty) {
      for (final rm in _roomStatuses) {
        final rmMap = rm as Map<String, dynamic>;
        tiles.add(
          _areaStatusTile(
            rmMap['roomName']?.toString() ?? 'Ruangan VIP',
            rmMap['status']?.toString() ?? 'Bebas / Tersedia',
            rmMap['info']?.toString() ?? '-',
            Icons.meeting_room,
          ),
        );
      }
    } else if (_activeEvents.isEmpty) {
      tiles.add(
        _areaStatusTile(
          'VIP Hall Room A',
          'Bebas / Tersedia',
          '-',
          Icons.meeting_room,
        ),
      );
    } else {
      for (final evt in _activeEvents) {
        final evMap = evt as Map<String, dynamic>;
        tiles.add(
          _areaStatusTile(
            evMap['roomName']?.toString() ?? 'Ruangan VIP',
            'Dipesan (Event)',
            evMap['waktu']?.toString() ?? '18:00',
            Icons.meeting_room,
          ),
        );
      }
    }

    return tiles;
  }

  Widget _areaStatusTile(
      String title,
      String status1,
      String status2,
      IconData icon,
      ) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7F5),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: kGreen),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: kGreen,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                status1,
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.green,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                status2,
                style: const TextStyle(fontSize: 11, color: kMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRecentOrdersCard() {
    if (_recentOrders.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Pesanan Pickup Terbaru',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: kGreen,
                  ),
                ),
                Icon(
                  Icons.shopping_bag_outlined,
                  color: kGreen,
                  size: 20,
                ),
              ],
            ),
            Divider(height: 20),
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Belum ada pesanan pickup untuk cabang ini hari ini.',
                style: TextStyle(
                  fontSize: 12,
                  color: kMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final displayOrders = _recentOrders.map((r) {
      return {
        'id': r['kode_pesanan']?.toString() ?? 'ORD-${r['id_pickup']}',
        'nama': r['nama_pengambil']?.toString() ?? 'Pelanggan',
        'jam': r['waktu_pickup']?.toString() ?? '10:00',
        'total': rupiah(((r['total_harga'] as num?) ?? 0).toInt()),
        'status': r['status']?.toString() ?? 'Diproses',
      };
    }).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Pesanan Pickup Terbaru',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: kGreen,
                ),
              ),
              Icon(
                Icons.shopping_bag_outlined,
                color: kGreen,
                size: 20,
              ),
            ],
          ),
          const Divider(height: 20),
          for (final o in displayOrders) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    o['nama']!,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    o['total']!,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: kGreen,
                    ),
                  ),
                ],
              ),
              subtitle: Text('${o['id']} • Ambil Jam ${o['jam']}'),
              trailing: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  o['status']!,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.orange,
                  ),
                ),
              ),
            ),
            if (o != displayOrders.last) const Divider(height: 8),
          ],
        ],
      ),
    );
  }

  Widget _buildRecentReservationsCard() {
    if (_recentReservations.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: kBorder),
        ),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Reservasi Hari Ini',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: kGreen,
                  ),
                ),
                Icon(
                  Icons.event_note_outlined,
                  color: kGreen,
                  size: 20,
                ),
              ],
            ),
            Divider(height: 20),
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Belum ada reservasi untuk cabang ini hari ini.',
                style: TextStyle(
                  fontSize: 12,
                  color: kMuted,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final displayReservations = _recentReservations.map((r) {
      final jenis = (r['jenis_reservasi'] ?? 'Regular').toString();
      final userObj = r['users'] as Map<String, dynamic>?;
      final nama = userObj?['nama']?.toString() ?? 'Pelanggan';
      final roomObj = r['ruangan'] as Map<String, dynamic>?;
      final roomName = roomObj?['nama_ruangan']?.toString() ?? 'VIP Room';
      final guests = (r['jumlah_tamu'] as num?)?.toInt() ?? 1;

      return {
        'id': r['kode_reservasi']?.toString() ?? 'RSV-${r['id_reservasi']}',
        'nama': nama,
        'detail': jenis.toLowerCase() == 'regular'
            ? 'Meja Regular ($guests Tamu)'
            : '$roomName ($guests Porsi)',
        'jam': r['waktu']?.toString() ?? '18:00',
        'type': jenis.toLowerCase() == 'regular' ? 'Regular' : 'Event',
      };
    }).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Reservasi Hari Ini',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: kGreen,
                ),
              ),
              Icon(
                Icons.event_note_outlined,
                color: kGreen,
                size: 20,
              ),
            ],
          ),
          const Divider(height: 20),
          for (final r in displayReservations) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    r['nama']!,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: r['type'] == 'Event'
                          ? Colors.purple.withValues(alpha: 0.15)
                          : Colors.blue.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      r['type']!,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: r['type'] == 'Event'
                            ? Colors.purple
                            : Colors.blue,
                      ),
                    ),
                  ),
                ],
              ),
              subtitle: Text('${r['id']} • ${r['detail']}'),
              trailing: Text(
                r['jam']!,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: kGreen,
                ),
              ),
            ),
            if (r != displayReservations.last) const Divider(height: 8),
          ],
        ],
      ),
    );
  }
}

class _AdminPlaceholder extends StatelessWidget {
  final String title;

  const _AdminPlaceholder({required this.title});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.construction_outlined,
              size: 56,
              color: Colors.grey.shade400,
            ),
            const SizedBox(height: 12),
            Text(
              'Halaman $title',
              style: const TextStyle(
                fontSize: 20,
                fontFamily: 'Times New Roman',
                color: kGreen,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Belum tersedia. Menunggu desain dan integrasi database.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: kMuted),
            ),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// CASHFLOW (KHUSUS ADMIN PUSAT)
// ==========================================

String _rp(int v) {
  final s = v.abs().toString();
  final buf = StringBuffer();

  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }

  return 'Rp ${v < 0 ? '-' : ''}$buf';
}

String _dateLabel(DateTime d) {
  const days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
  ];

  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
}

String _normBranch(String s) => s.trim().toLowerCase();

class AdminCashflowPage extends StatefulWidget {
  const AdminCashflowPage({super.key});

  @override
  State<AdminCashflowPage> createState() => _AdminCashflowPageState();
}

class _AdminCashflowPageState extends State<AdminCashflowPage> {
  int _range = 7;
  bool _isLoading = false;
  String? _error;

  Map<String, Map<String, int>> _reportData = {};
  List<String> _extraBranches = [];

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    if (!SupabaseService.isInitialized) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final data =
      await SupabaseService.fetchCashflowReport(rangeDays: _range);

      final normalized = <String, Map<String, int>>{};
      final knownNorm = ibcBranches.map(_normBranch).toSet();
      final extras = <String>[];

      data.forEach((name, perDay) {
        final key = _normBranch(name);
        final target = normalized.putIfAbsent(key, () => {});

        perDay.forEach((tgl, v) {
          target[tgl] = (target[tgl] ?? 0) + v;
        });

        if (!knownNorm.contains(key) && !extras.contains(name)) {
          extras.add(name);
        }
      });

      if (mounted) {
        setState(() {
          _reportData = normalized;
          _extraBranches = extras;
        });
      }
    } catch (e) {
      debugPrint('[AdminCashflowPage] Error: $e');

      if (mounted) {
        setState(() => _error = 'Gagal memuat cashflow: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<String> get _branches => [...ibcBranches, ..._extraBranches];

  int _getRevenue(String branch, DateTime day) {
    final tglKey =
        '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

    return _reportData[_normBranch(branch)]?[tglKey] ?? 0;
  }

  Widget _stat(String label, String value, IconData icon) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: kBorder),
      ),
      child: Row(
        children: [
          Icon(icon, color: kGreen, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: kGreen,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(fontSize: 12, color: kMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();

    final dates = [
      for (int i = 0; i < _range; i++)
        DateTime(today.year, today.month, today.day - i),
    ];

    final branches = _branches;

    final branchTotals = <String, int>{
      for (final b in branches)
        b: dates.fold<int>(0, (sum, d) => sum + _getRevenue(b, d)),
    };

    final grandTotal =
    branchTotals.values.fold<int>(0, (a, b) => a + b);

    final todayTotal = branches.fold<int>(
      0,
          (sum, b) => sum + _getRevenue(b, dates.first),
    );

    final topBranch = branchTotals.entries.isEmpty
        ? null
        : branchTotals.entries.reduce(
          (a, b) => a.value >= b.value ? a : b,
    );

    final maxBranch =
    topBranch == null || topBranch.value == 0 ? 1 : topBranch.value;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cashflow',
                    style: TextStyle(
                      fontSize: 28,
                      fontFamily: 'Times New Roman',
                      color: kGreen,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Pendapatan harian seluruh cabang (dari pembayaran pelanggan yang berhasil)',
                    style: TextStyle(fontSize: 13, color: kMuted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Muat ulang',
              onPressed: _isLoading ? null : _loadReport,
              icon: const Icon(Icons.refresh, color: kGreen),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(color: kGreen),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _error!,
              style: const TextStyle(color: Colors.red, fontSize: 12),
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            for (final r in const [7, 14, 30])
              ChoiceChip(
                label: Text('$r hari'),
                selected: _range == r,
                onSelected: (_) {
                  setState(() => _range = r);
                  _loadReport();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            _stat(
              'Pendapatan hari ini (semua cabang)',
              _rp(todayTotal),
              Icons.today_outlined,
            ),
            _stat(
              'Total $_range hari terakhir',
              _rp(grandTotal),
              Icons.account_balance_wallet_outlined,
            ),
            _stat(
              'Rata-rata per hari',
              _rp(grandTotal ~/ _range),
              Icons.trending_up,
            ),
            _stat(
              'Cabang tertinggi',
              grandTotal == 0 ? '-' : (topBranch?.key ?? '-'),
              Icons.emoji_events_outlined,
            ),
          ],
        ),
        const SizedBox(height: 24),
        const Text(
          'Total per cabang',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: kGreen,
          ),
        ),
        const SizedBox(height: 10),
        for (final e in branchTotals.entries)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.key,
                        style: const TextStyle(fontSize: 13, color: kGreen),
                      ),
                    ),
                    Text(
                      _rp(e.value),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: kGreen,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: e.value / maxBranch,
                    minHeight: 8,
                    backgroundColor: const Color(0xFFE7ECE8),
                    color: kGreen,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        const Text(
          'Pendapatan per hari',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: kGreen,
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBorder),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 56,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 44,
              columns: [
                const DataColumn(label: Text('Tanggal')),
                for (final b in branches)
                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 130,
                      child: Text(b, textAlign: TextAlign.right),
                    ),
                  ),
                const DataColumn(
                  numeric: true,
                  label: Text('Total'),
                ),
              ],
              rows: [
                for (final d in dates)
                  DataRow(
                    cells: [
                      DataCell(Text(_dateLabel(d))),
                      for (final b in branches)
                        DataCell(Text(_rp(_getRevenue(b, d)))),
                      DataCell(
                        Text(
                          _rp(
                            branches.fold<int>(
                              0,
                                  (s, b) => s + _getRevenue(b, d),
                            ),
                          ),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ==========================================
// KELOLA MENU
// ==========================================

class AdminMenuPage extends StatefulWidget {
  final String branch;
  final bool isPusat;

  const AdminMenuPage({
    super.key,
    required this.branch,
    required this.isPusat,
  });

  @override
  State<AdminMenuPage> createState() => _AdminMenuPageState();
}

class _AdminMenuPageState extends State<AdminMenuPage> {
  static const List<String> _categories = [
    'Makanan',
    'Minuman',
    'Camilan',
  ];

  static const int _perPage = 8;

  static const double _wNo = 56;
  static const double _wCat = 120;
  static const double _wPrice = 130;
  static const double _wStatus = 140;
  static const double _wAction = 300;

  final _search = TextEditingController();

  String _category = 'Semua';
  String _status = 'Semua';
  int _page = 0;

  @override
  void initState() {
    super.initState();
    adminMenuStore.loadBranch(widget.branch);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  // ==========================================
  // HAK AKSES MENU
  // ==========================================

  bool _canManage(AdminMenuItem item) {
    if (widget.isPusat) {
      return item.tipeMenu == 'umum';
    }

    return item.tipeMenu == 'cabang';
  }

  List<AdminMenuItem> _filtered() {
    final q = _search.text.trim().toLowerCase();

    return adminMenuStore.itemsOf(widget.branch).where((m) {
      if (q.isNotEmpty && !m.name.toLowerCase().contains(q)) {
        return false;
      }

      if (_category != 'Semua' && m.category != _category) {
        return false;
      }

      if (_status == 'Tersedia' && !m.available) {
        return false;
      }

      if (_status == 'Disembunyikan' && m.available) {
        return false;
      }

      return true;
    }).toList();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openForm({AdminMenuItem? item}) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _MenuFormDialog(
        item: item,
        branch: widget.branch,
        isPusat: widget.isPusat,
      ),
    );

    if (saved == true) {
      _toast(
        item == null
            ? 'Menu berhasil ditambahkan'
            : 'Menu berhasil diubah',
      );
    }
  }

  void _openDetail(AdminMenuItem item) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(item.name),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (item.photoUrl != null && item.photoUrl!.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    item.photoUrl!,
                    height: 150,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                    const SizedBox.shrink(),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              infoRow(
                'Jenis menu',
                item.tipeMenu == 'umum' ? 'Menu Umum' : 'Menu Cabang',
              ),
              infoRow('Kategori', item.category),
              infoRow('Harga satuan', rupiah(item.price)),
              infoRow(
                'Status',
                item.available ? 'Tersedia' : 'Disembunyikan',
              ),
              infoRow('Deskripsi', item.description),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(AdminMenuItem item) async {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus menu?'),
        content: Text('Menu "${item.name}" akan dihapus dari daftar.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogContext);

              try {
                await adminMenuStore.remove(
                  item,
                  branch: widget.branch,
                  isPusat: widget.isPusat,
                );

                if (mounted) _toast('Menu berhasil dihapus');
              } catch (e) {
                if (mounted) _toast('Gagal menghapus menu: $e');
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // KOMPONEN TABEL DAN FILTER
  // ==========================================

  Widget _filterBox({
    required String label,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: kMuted),
        ),
        const SizedBox(height: 4),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: kBorder),
          ),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ],
    );
  }

  Widget _dropdown({
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        isExpanded: true,
        value: value,
        style: const TextStyle(fontSize: 12, color: kGreen),
        items: items
            .map((e) => DropdownMenuItem(
          value: e,
          child: Text(e),
        ))
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  Widget _statusChip(bool available) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: available ? kGreen : Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: available ? kGreen : kMuted),
      ),
      child: Text(
        available ? 'Tersedia' : 'Disembunyikan',
        style: TextStyle(
          fontSize: 10,
          color: available ? Colors.white : kMuted,
        ),
      ),
    );
  }

  Widget _actionBtn(
      String label,
      VoidCallback onTap, {
        Color? color,
      }) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(56, 30),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        foregroundColor: color ?? kGreen,
        side: const BorderSide(color: kBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
        ),
        textStyle: const TextStyle(fontSize: 11),
      ),
      child: Text(label),
    );
  }

  Widget _headCell(String text, {double? width}) {
    final t = Text(
      text,
      style: const TextStyle(fontSize: 11, color: kMuted),
    );

    return width == null
        ? Expanded(child: t)
        : SizedBox(width: width, child: t);
  }

  Widget _tableHeader() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kBorder)),
      ),
      child: Row(
        children: [
          _headCell('No.', width: _wNo),
          _headCell('Nama menu'),
          _headCell('Kategori', width: _wCat),
          _headCell('Harga satuan', width: _wPrice),
          _headCell('Status', width: _wStatus),
          _headCell('Aksi', width: _wAction),
        ],
      ),
    );
  }

  Widget _tableRow(int number, AdminMenuItem m) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kBorder)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: _wNo,
            child: Text(
              number.toString().padLeft(2, '0'),
              style: const TextStyle(fontSize: 12, color: kGreen),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.name,
                  style: const TextStyle(fontSize: 12, color: kGreen),
                ),
                const SizedBox(height: 3),
                Text(
                  m.tipeMenu == 'umum' ? 'Menu Umum' : 'Menu Cabang',
                  style: TextStyle(
                    fontSize: 10,
                    color: m.tipeMenu == 'umum'
                        ? Colors.blue.shade700
                        : kMuted,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            width: _wCat,
            child: Text(
              m.category,
              style: const TextStyle(fontSize: 12, color: kGreen),
            ),
          ),
          SizedBox(
            width: _wPrice,
            child: Text(
              rupiah(m.price),
              style: const TextStyle(fontSize: 12, color: kGreen),
            ),
          ),
          SizedBox(
            width: _wStatus,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _statusChip(m.available),
            ),
          ),
          SizedBox(
            width: _wAction,
            child: Row(
              children: [
                _actionBtn('Lihat', () => _openDetail(m)),
                if (_canManage(m)) ...[
                  const SizedBox(width: 6),
                  _actionBtn('Edit', () => _openForm(item: m)),
                  const SizedBox(width: 6),
                  _actionBtn(
                    'Hapus',
                        () => _confirmDelete(m),
                    color: Colors.red.shade700,
                  ),
                ],
                if (!_canManage(m))
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Text(
                      'Hanya lihat',
                      style: TextStyle(fontSize: 10, color: kMuted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: adminMenuStore,
      builder: (context, _) {
        final all = _filtered();

        final pageCount =
        (all.length / _perPage).ceil().clamp(1, 9999);

        if (_page >= pageCount) {
          _page = pageCount - 1;
        }

        final start = _page * _perPage;
        final end = (start + _perPage).clamp(0, all.length);
        final rows = all.sublist(start, end);

        return LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 700;

            final searchField = _filterBox(
              label: 'Cari menu',
              child: TextField(
                controller: _search,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  hintText: 'cari',
                  border: InputBorder.none,
                  isDense: true,
                ),
                onChanged: (_) => setState(() => _page = 0),
              ),
            );

            final categoryField = _filterBox(
              label: 'Kategori',
              child: _dropdown(
                value: _category,
                items: ['Semua', ..._categories],
                onChanged: (v) => setState(() {
                  _category = v;
                  _page = 0;
                }),
              ),
            );

            final statusField = _filterBox(
              label: 'Status',
              child: _dropdown(
                value: _status,
                items: const [
                  'Semua',
                  'Tersedia',
                  'Disembunyikan',
                ],
                onChanged: (v) => setState(() {
                  _status = v;
                  _page = 0;
                }),
              ),
            );

            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kelola Menu',
                            style: TextStyle(
                              fontSize: 28,
                              fontFamily: 'Times New Roman',
                              color: kGreen,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tambah, lihat, ubah, dan hapus menu restoran.',
                            style: TextStyle(
                              fontSize: 12,
                              color: kMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Muat ulang menu',
                      onPressed: () => adminMenuStore.loadBranch(
                        widget.branch,
                        forceRefresh: true,
                      ),
                      icon: const Icon(Icons.refresh, color: kGreen),
                    ),
                    ElevatedButton(
                      onPressed: () => _openForm(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: kGreen,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      child: const Text('Tambah'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (adminMenuStore.isLoading(widget.branch))
                  const LinearProgressIndicator(color: kGreen),
                if (adminMenuStore.errorOf(widget.branch) != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      adminMenuStore.errorOf(widget.branch)!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                if (narrow) ...[
                  searchField,
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: categoryField),
                      const SizedBox(width: 10),
                      Expanded(child: statusField),
                    ],
                  ),
                ] else
                  Row(
                    children: [
                      Expanded(flex: 3, child: searchField),
                      const SizedBox(width: 12),
                      Expanded(child: categoryField),
                      const SizedBox(width: 12),
                      Expanded(child: statusField),
                    ],
                  ),
                const SizedBox(height: 20),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'Daftar menu ${widget.branch} (${adminMenuStore.itemsOf(widget.branch).length} total)',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: kGreen,
                          ),
                        ),
                      ),
                      const Divider(height: 1, color: kBorder),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: constraints.maxWidth - 50 < 880
                              ? 880
                              : constraints.maxWidth - 50,
                          child: Column(
                            children: [
                              _tableHeader(),
                              if (rows.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(32),
                                  child: Text(
                                    adminMenuStore.isLoading(widget.branch)
                                        ? 'Memuat data menu...'
                                        : 'Tidak ada menu yang cocok.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: kMuted,
                                    ),
                                  ),
                                )
                              else
                                for (int i = 0; i < rows.length; i++)
                                  _tableRow(start + i + 1, rows[i]),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          runSpacing: 10,
                          spacing: 16,
                          children: [
                            Text(
                              all.isEmpty
                                  ? 'Menampilkan 0 dari 0 menu'
                                  : 'Menampilkan ${start + 1}-$end dari ${all.length} menu',
                              style: const TextStyle(
                                fontSize: 11,
                                color: kMuted,
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  '$_perPage per halaman',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: kMuted,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                _actionBtn(
                                  'Sebelumnya',
                                  _page > 0
                                      ? () => setState(() => _page--)
                                      : () {},
                                  color: _page > 0 ? kGreen : kMuted,
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: kGreen,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${_page + 1}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _actionBtn(
                                  'Berikutnya',
                                  _page < pageCount - 1
                                      ? () => setState(() => _page++)
                                      : () {},
                                  color: _page < pageCount - 1
                                      ? kGreen
                                      : kMuted,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

// ==========================================
// FORM TAMBAH / EDIT MENU
// ==========================================

class _MenuFormDialog extends StatefulWidget {
  final AdminMenuItem? item;
  final String branch;
  final bool isPusat;

  const _MenuFormDialog({
    this.item,
    required this.branch,
    required this.isPusat,
  });

  @override
  State<_MenuFormDialog> createState() => _MenuFormDialogState();
}

class _MenuFormDialogState extends State<_MenuFormDialog> {
  static const List<String> _categories = [
    'Makanan',
    'Minuman',
    'Camilan',
  ];

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _desc;

  late String _category;
  late bool _available;

  final ImagePicker _imagePicker = ImagePicker();

  XFile? _selectedImage;
  Uint8List? _previewBytes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    final it = widget.item;

    _name = TextEditingController(text: it?.name ?? '');
    _price = TextEditingController(
      text: it == null ? '' : '${it.price}',
    );
    _desc = TextEditingController(text: it?.description ?? '');

    _category = it?.category ?? _categories.first;
    _available = it?.available ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1600,
      );

      if (image != null && mounted) {
        final bytes = await image.readAsBytes();

        if (!mounted) return;

        setState(() {
          _selectedImage = image;
          _previewBytes = bytes;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memilih foto: $e')),
        );
      }
    }
  }

  Future<void> _save() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() => _saving = true);

    try {
      final name = _name.text.trim();
      final price = int.parse(_price.text.trim());
      final desc = _desc.text.trim();

      String? photoUrl;

      if (_selectedImage != null) {
        photoUrl = await SupabaseService.uploadMenuPicture(
          imageFile: _selectedImage!,
        );
      }

      final it = widget.item;

      if (it == null) {
        await adminMenuStore.add(
          branch: widget.branch,
          isPusat: widget.isPusat,
          name: name,
          category: _category,
          price: price,
          description: desc,
          available: _available,
          photoUrl: photoUrl,
        );
      } else {
        await adminMenuStore.update(
          it,
          branch: widget.branch,
          isPusat: widget.isPusat,
          name: name,
          category: _category,
          price: price,
          description: desc,
          available: _available,
          photoUrl: photoUrl,
        );
      }

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan menu: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _dec(String label) {
    return InputDecoration(
      labelText: label,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final menuType = widget.isPusat ? 'Menu Umum' : 'Menu Cabang';

    return AlertDialog(
      title: Text(
        widget.item == null ? 'Tambah $menuType' : 'Edit Menu',
      ),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F4F2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    widget.item == null
                        ? widget.isPusat
                        ? 'Menu ini akan menjadi Menu Umum dan tersedia untuk seluruh cabang.'
                        : 'Menu ini hanya akan tersedia untuk ${widget.branch}.'
                        : 'Jenis menu: ${widget.item!.tipeMenu == 'umum' ? 'Menu Umum' : 'Menu Cabang'}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: kGreen,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _name,
                  decoration: _dec('Nama menu'),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Nama menu wajib diisi'
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _category,
                  decoration: _dec('Kategori'),
                  items: _categories
                      .map(
                        (e) => DropdownMenuItem(
                      value: e,
                      child: Text(e),
                    ),
                  )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() => _category = v);
                    }
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _price,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                  ],
                  decoration: _dec('Harga satuan (Rp)'),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());

                    if (n == null || n <= 0) {
                      return 'Harga harus lebih dari 0';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _desc,
                  maxLines: 3,
                  decoration: _dec('Deskripsi'),
                ),
                const SizedBox(height: 14),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Foto menu',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: kGreen,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_selectedImage != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _previewBytes ?? Uint8List(0),
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  )
                else if (widget.item?.photoUrl != null &&
                    widget.item!.photoUrl!.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      widget.item!.photoUrl!,
                      height: 150,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        height: 90,
                        alignment: Alignment.center,
                        color: const Color(0xFFF7F7F5),
                        child: const Text('Foto tidak dapat dimuat'),
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _pickImage,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(
                    _selectedImage == null
                        ? 'Pilih foto dari galeri'
                        : 'Ganti foto',
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Tersedia',
                    style: TextStyle(fontSize: 13),
                  ),
                  subtitle: const Text(
                    'Matikan untuk menyembunyikan menu',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: _available,
                  onChanged: (v) => setState(() => _available = v),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _saving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: kGreen,
            foregroundColor: Colors.white,
          ),
          child: _saving
              ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
              : const Text('Simpan'),
        ),
      ],
    );
  }
}