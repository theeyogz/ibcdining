import 'package:flutter/material.dart';
import '../common.dart';
import '../services/supabase_service.dart';

/// 1. MODEL DATA PELANGGAN

class CustomerOrderHistory {
  final String noPesanan;
  final String tanggal;
  final int total;
  final String status;
  final List<String> items;

  const CustomerOrderHistory({
    required this.noPesanan,
    required this.tanggal,
    required this.total,
    required this.status,
    required this.items,
  });
}

class CustomerReservationHistory {
  final String noReservasi;
  final String tanggal;
  final String jam;
  final int jumlahTamu;
  final String status;
  final String cabang;

  const CustomerReservationHistory({
    required this.noReservasi,
    required this.tanggal,
    required this.jam,
    required this.jumlahTamu,
    required this.status,
    required this.cabang,
  });
}

class AdminCustomer {
  final String id;
  final int? rawIdUser;
  final String nama;
  final String email;
  final String noHp;
  final String tanggalDaftar;
  final List<CustomerOrderHistory> riwayatPesanan;
  final List<CustomerReservationHistory> riwayatReservasi;
  bool isBlocked;

  AdminCustomer({
    required this.id,
    this.rawIdUser,
    required this.nama,
    required this.email,
    required this.noHp,
    required this.tanggalDaftar,
    required this.riwayatPesanan,
    required this.riwayatReservasi,
    this.isBlocked = false,
  });

  int get jumlahPesanan => riwayatPesanan.length;
  int get totalBelanja => riwayatPesanan.fold(0, (sum, item) => sum + item.total);
  int get jumlahReservasi => riwayatReservasi.length;
}

/// 2. HALAMAN UTAMA PELANGGAN (ADMIN) INTEGRASI SUPABASE

class AdminPelangganPage extends StatefulWidget {
  const AdminPelangganPage({super.key});

  @override
  State<AdminPelangganPage> createState() => _AdminPelangganPageState();
}

class _AdminPelangganPageState extends State<AdminPelangganPage> {
  List<AdminCustomer> _customers = [];
  bool _isLoading = false;
  String? _errorMessage;
  bool _isUsingSupabase = false;

  String _query = '';
  String _filterStatus = 'Semua'; // Semua, Aktif, Diblokir
  int _page = 0;
  static const int _perPage = 5;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  /// Memuat data pelanggan langsung dari database Supabase
  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    if (SupabaseService.isInitialized) {
      try {
        final fetched = await SupabaseService.fetchAdminCustomers();
        if (mounted) {
          setState(() {
            _customers = fetched;
            _isUsingSupabase = true;
            _isLoading = false;
            _errorMessage = null;
          });
        }
        return;
      } catch (e) {
        debugPrint('[AdminPelangganPage] Gagal memuat Supabase: $e');
        if (mounted) {
          setState(() {
            _customers = [];
            _isUsingSupabase = false;
            _isLoading = false;
            _errorMessage = 'Gagal menyambung ke database. Silakan periksa koneksi atau hak akses Supabase.';
          });
        }
        return;
      }
    }

    if (mounted) {
      setState(() {
        _customers = [];
        _isUsingSupabase = false;
        _isLoading = false;
        _errorMessage = 'Gagal menyambung ke database. Supabase belum dikonfigurasi.';
      });
    }
  }

  List<AdminCustomer> get _filtered {
    return _customers.where((c) {
      final q = _query.toLowerCase();
      final cocokCari = q.isEmpty ||
          c.nama.toLowerCase().contains(q) ||
          c.email.toLowerCase().contains(q) ||
          c.noHp.contains(q) ||
          c.id.toLowerCase().contains(q);

      final cocokStatus = _filterStatus == 'Semua' ||
          (_filterStatus == 'Aktif' && !c.isBlocked) ||
          (_filterStatus == 'Diblokir' && c.isBlocked);

      return cocokCari && cocokStatus;
    }).toList();
  }

  int get _pageCount {
    final n = (_filtered.length / _perPage).ceil();
    return n == 0 ? 1 : n;
  }

  List<AdminCustomer> get _pageItems {
    final list = _filtered;
    final start = _page * _perPage;
    if (start >= list.length) return [];
    final end = (start + _perPage).clamp(0, list.length);
    return list.sublist(start, end);
  }

  void _lihatDetail(AdminCustomer customer) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DetailPelangganSheet(
        customer: customer,
        onToggleBlock: () {
          Navigator.pop(context);
          _toggleBlock(customer);
        },
        onDelete: () {
          Navigator.pop(context);
          _konfirmasiHapus(customer);
        },
      ),
    );
  }

  Future<void> _toggleBlock(AdminCustomer customer) async {
    final newStatus = !customer.isBlocked;
    setState(() {
      customer.isBlocked = newStatus;
    });

    if (customer.rawIdUser != null && SupabaseService.isInitialized) {
      try {
        await SupabaseService.updateBlockStatus(customer.rawIdUser!, newStatus);
      } catch (e) {
        debugPrint('Gagal update status blokir di Supabase: $e');
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            customer.isBlocked
                ? 'Akun ${customer.nama} berhasil diblokir'
                : 'Blokir akun ${customer.nama} telah dibuka',
          ),
        ),
      );
    }
  }

  void _konfirmasiHapus(AdminCustomer customer) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Akun Pelanggan'),
        content: Text('Apakah Anda yakin ingin menghapus akun ${customer.nama}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() {
                _customers.removeWhere((c) => c.id == customer.id);
              });

              if (customer.rawIdUser != null && SupabaseService.isInitialized) {
                try {
                  await SupabaseService.deleteCustomerUser(customer.rawIdUser!);
                } catch (e) {
                  debugPrint('Gagal hapus pelanggan di Supabase: $e');
                }
              }

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Akun ${customer.nama} telah dihapus')),
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _showSupabaseConfigDialog() {
    final urlController = TextEditingController(
      text: SupabaseService.supabaseUrl.contains('YOUR_SUPABASE')
          ? ''
          : SupabaseService.supabaseUrl,
    );
    final keyController = TextEditingController(
      text: SupabaseService.supabaseAnonKey.contains('YOUR_SUPABASE')
          ? ''
          : SupabaseService.supabaseAnonKey,
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.storage, color: kGreen),
            SizedBox(width: 8),
            Text('Konfigurasi Supabase'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan Supabase Project URL dan Anon Key untuk menghubungkan database live:',
              style: TextStyle(fontSize: 13, color: kMuted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlController,
              decoration: const InputDecoration(
                labelText: 'Supabase URL',
                hintText: 'https://xxx.supabase.co',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keyController,
              decoration: const InputDecoration(
                labelText: 'Supabase Anon Key',
                hintText: 'eyJhbGciOi...',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: kGreen,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              final url = urlController.text.trim();
              final key = keyController.text.trim();
              Navigator.pop(ctx);

              if (url.isEmpty || key.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('URL dan Key tidak boleh kosong')),
                );
                return;
              }

              await SupabaseService.init(url: url, anonKey: key);
              _loadData();
            },
            child: const Text('Simpan & Hubungkan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _pageItems;

    return Column(
      children: [
        // ---------- Judul & Status Database ----------
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Manajemen Pelanggan',
                style: TextStyle(
                  fontSize: 28,
                  fontFamily: 'Times New Roman',
                  color: kGreen,
                ),
              ),
              Row(
                children: [
                  // Badge Status Database
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: _isUsingSupabase
                          ? Colors.green.withValues(alpha: 0.15)
                          : Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _isUsingSupabase ? Colors.green : Colors.red,
                        width: 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: _isUsingSupabase ? Colors.green : Colors.red,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _isUsingSupabase ? 'Terhubung DB' : 'Gagal Menyambung DB',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: _isUsingSupabase ? Colors.green[800] : Colors.red[800],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Tombol Refresh Data Supabase
                  IconButton(
                    tooltip: 'Refresh Data Supabase',
                    icon: const Icon(Icons.refresh, color: kGreen),
                    onPressed: _loadData,
                  ),
                  // Tombol Setting Supabase URL & Key
                  IconButton(
                    tooltip: 'Konfigurasi Supabase',
                    icon: const Icon(Icons.settings, color: kGreen),
                    onPressed: _showSupabaseConfigDialog,
                  ),
                ],
              ),
            ],
          ),
        ),

        // ---------- Pencarian ----------
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Cari nama, email, no. HP, atau ID pelanggan',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              isDense: true,
            ),
            onChanged: (v) => setState(() {
              _query = v;
              _page = 0;
            }),
          ),
        ),

        // ---------- Filter Status ----------
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          child: Row(
            children: ['Semua', 'Aktif', 'Diblokir'].map((status) {
              final selected = _filterStatus == status;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(status),
                  selected: selected,
                  onSelected: (_) => setState(() {
                    _filterStatus = status;
                    _page = 0;
                  }),
                ),
              );
            }).toList(),
          ),
        ),

        // ---------- Content / Tabel Pelanggan ----------
        Expanded(
          child: _isLoading
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: kGreen),
                      SizedBox(height: 12),
                      Text('Memuat data pelanggan dari Supabase...',
                          style: TextStyle(color: kMuted)),
                    ],
                  ),
                )
              : !_isUsingSupabase
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.cloud_off, size: 64, color: Colors.red),
                            const SizedBox(height: 16),
                            const Text(
                              'Gagal Menyambung ke Database',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _errorMessage ?? 'Tidak dapat terhubung dengan server Supabase.',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: kMuted),
                            ),
                            const SizedBox(height: 20),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: kGreen,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Coba Lagi'),
                              onPressed: _loadData,
                            ),
                          ],
                        ),
                      ),
                    )
                  : items.isEmpty
                      ? const Center(child: Text('Tidak ada pelanggan ditemukan'))
                      : SingleChildScrollView(
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: DataTable(
                              dataRowMinHeight: 52,
                              dataRowMaxHeight: 68,
                              columns: const [
                                DataColumn(label: Text('ID')),
                                DataColumn(label: Text('Nama Pelanggan')),
                                DataColumn(label: Text('Email')),
                                DataColumn(label: Text('Tanggal Daftar')),
                                DataColumn(label: Text('Pesanan')),
                                DataColumn(label: Text('Total Belanja')),
                                DataColumn(label: Text('Status')),
                                DataColumn(label: Text('Aksi')),
                              ],
                              rows: items.map(_buildRow).toList(),
                            ),
                          ),
                        ),
        ),

        // ---------- Pagination ----------
        if (_isUsingSupabase) _buildPagination(),
      ],
    );
  }

  DataRow _buildRow(AdminCustomer c) {
    return DataRow(cells: [
      DataCell(Text(c.id)),
      DataCell(Text(c.nama, style: const TextStyle(fontWeight: FontWeight.w600))),
      DataCell(Text(c.email)),
      DataCell(Text(c.tanggalDaftar)),
      DataCell(Text('${c.jumlahPesanan} pesanan')),
      DataCell(Text(rupiah(c.totalBelanja))),
      DataCell(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: c.isBlocked
                ? Colors.red.withValues(alpha: 0.15)
                : Colors.green.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            c.isBlocked ? 'Diblokir' : 'Aktif',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: c.isBlocked ? Colors.red : Colors.green,
            ),
          ),
        ),
      ),
      DataCell(
        Row(
          children: [
            TextButton(
              onPressed: () => _lihatDetail(c),
              child: const Text('Detail'),
            ),
            IconButton(
              tooltip: c.isBlocked ? 'Buka Blokir' : 'Blokir Akun',
              icon: Icon(
                c.isBlocked ? Icons.lock_open : Icons.block,
                color: c.isBlocked ? Colors.green : Colors.orange,
                size: 20,
              ),
              onPressed: () => _toggleBlock(c),
            ),
            IconButton(
              tooltip: 'Hapus Akun',
              icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
              onPressed: () => _konfirmasiHapus(c),
            ),
          ],
        ),
      ),
    ]);
  }

  Widget _buildPagination() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            onPressed: _page > 0 ? () => setState(() => _page--) : null,
            icon: const Icon(Icons.chevron_left),
          ),
          Text('Halaman ${_page + 1} dari ${_pageCount == 0 ? 1 : _pageCount}'),
          IconButton(
            onPressed:
                _page < _pageCount - 1 ? () => setState(() => _page++) : null,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

/// Modal Detail Pelanggan (Read-only)
class _DetailPelangganSheet extends StatelessWidget {
  final AdminCustomer customer;
  final VoidCallback onToggleBlock;
  final VoidCallback onDelete;

  const _DetailPelangganSheet({
    required this.customer,
    required this.onToggleBlock,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (context, scrollController) {
          return Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Profil
                Row(
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: kGreen,
                      child: Text(
                        customer.nama.isNotEmpty
                            ? customer.nama[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            customer.nama,
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: kGreen,
                                ),
                          ),
                          Text('${customer.email} • ${customer.noHp}',
                              style: const TextStyle(color: kMuted, fontSize: 13)),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: customer.isBlocked
                            ? Colors.red.withValues(alpha: 0.15)
                            : Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        customer.isBlocked ? 'Diblokir' : 'Aktif',
                        style: TextStyle(
                          color: customer.isBlocked ? Colors.red : Colors.green,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Summary Stats
                Row(
                  children: [
                    _statCard('Total Belanja', rupiah(customer.totalBelanja)),
                    const SizedBox(width: 8),
                    _statCard('Pesanan', '${customer.jumlahPesanan}x'),
                    const SizedBox(width: 8),
                    _statCard('Reservasi', '${customer.jumlahReservasi}x'),
                  ],
                ),
                const SizedBox(height: 16),

                // Tab Header
                const TabBar(
                  labelColor: kGreen,
                  indicatorColor: kGreen,
                  tabs: [
                    Tab(text: 'Riwayat Pesanan'),
                    Tab(text: 'Riwayat Reservasi'),
                  ],
                ),
                const SizedBox(height: 8),

                // Tab Content (Read-Only)
                Expanded(
                  child: TabBarView(
                    children: [
                      // List Pesanan
                      customer.riwayatPesanan.isEmpty
                          ? const Center(
                              child: Text('Belum ada riwayat pesanan'))
                          : ListView.separated(
                              controller: scrollController,
                              itemCount: customer.riwayatPesanan.length,
                              separatorBuilder: (_, _) => const Divider(),
                              itemBuilder: (_, i) {
                                final order = customer.riwayatPesanan[i];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(order.noPesanan,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      Text(rupiah(order.total),
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: kGreen)),
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          'Tanggal: ${order.tanggal} • Status: ${order.status}'),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Item: ${order.items.join(', ')}',
                                        style: const TextStyle(
                                            fontStyle: FontStyle.italic),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),

                      // List Reservasi
                      customer.riwayatReservasi.isEmpty
                          ? const Center(
                              child: Text('Belum ada riwayat reservasi'))
                          : ListView.separated(
                              controller: scrollController,
                              itemCount: customer.riwayatReservasi.length,
                              separatorBuilder: (_, _) => const Divider(),
                              itemBuilder: (_, i) {
                                final rsv = customer.riwayatReservasi[i];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(rsv.noReservasi,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.bold)),
                                      Text('${rsv.jumlahTamu} Tamu',
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: kGreen)),
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                          '${rsv.cabang}\n${rsv.tanggal} • Jam ${rsv.jam} • Status: ${rsv.status}'),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ],
                  ),
                ),

                const Divider(),
                // Tombol Aksi Opsional (Blokir / Hapus)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            customer.isBlocked ? Colors.green : Colors.orange,
                        side: BorderSide(
                          color:
                              customer.isBlocked ? Colors.green : Colors.orange,
                        ),
                      ),
                      icon: Icon(
                        customer.isBlocked ? Icons.lock_open : Icons.block,
                        size: 18,
                      ),
                      label: Text(
                        customer.isBlocked ? 'Buka Blokir' : 'Blokir Akun',
                      ),
                      onPressed: onToggleBlock,
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: const Text('Hapus Akun'),
                      onPressed: onDelete,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statCard(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F7F5),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kBorder),
        ),
        child: Column(
          children: [
            Text(label,
                style: const TextStyle(fontSize: 11, color: kMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: kGreen,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
