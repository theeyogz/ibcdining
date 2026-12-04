import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import '../services/supabase_service.dart';

// ------------------------------------------------------------
// 1. MODEL DATA & STATUS ENUM
// ------------------------------------------------------------

enum _Status {
  sedangDibayar,
  pembayaranBerhasil,
  sedangDiproses,
  pesananSiap,
  diambil,
  dibatalkan,
}

const List<_Status> _alur = [
  _Status.sedangDibayar,
  _Status.sedangDiproses,
  _Status.pesananSiap,
  _Status.diambil,
];

extension _StatusX on _Status {
  String get label {
    switch (this) {
      case _Status.sedangDibayar:
        return 'Menunggu Pembayaran';
      case _Status.pembayaranBerhasil:
        return 'Pembayaran Berhasil';
      case _Status.sedangDiproses:
        return 'Pesanan Disiapkan';
      case _Status.pesananSiap:
        return 'Siap Diambil';
      case _Status.diambil:
        return 'Selesai / Diambil';
      case _Status.dibatalkan:
        return 'Dibatalkan';
    }
  }

  Color get color {
    switch (this) {
      case _Status.sedangDibayar:
        return Colors.orange;
      case _Status.pembayaranBerhasil:
        return Colors.teal;
      case _Status.sedangDiproses:
        return Colors.deepPurple;
      case _Status.pesananSiap:
        return Colors.blue;
      case _Status.diambil:
        return Colors.green;
      case _Status.dibatalkan:
        return Colors.red;
    }
  }

  IconData get icon {
    switch (this) {
      case _Status.sedangDibayar:
        return Icons.hourglass_top;
      case _Status.pembayaranBerhasil:
        return Icons.payments_outlined;
      case _Status.sedangDiproses:
        return Icons.soup_kitchen_outlined;
      case _Status.pesananSiap:
        return Icons.shopping_bag_outlined;
      case _Status.diambil:
        return Icons.check_circle_outline;
      case _Status.dibatalkan:
        return Icons.cancel_outlined;
    }
  }

  /// Status berikutnya yang boleh dipilih ADMIN.
  _Status? get next {
    switch (this) {
      case _Status.pembayaranBerhasil:
        return _Status.sedangDiproses;
      case _Status.sedangDiproses:
        return _Status.pesananSiap;
      case _Status.pesananSiap:
        return _Status.diambil;
      default:
        return null;
    }
  }

  String? get actionLabel {
    switch (this) {
      case _Status.pembayaranBerhasil:
        return 'Proses Pesanan';
      case _Status.sedangDiproses:
        return 'Tandai Siap Diambil';
      case _Status.pesananSiap:
        return 'Tandai Selesai / Diambil';
      default:
        return null;
    }
  }

  String toDbString() {
    switch (this) {
      case _Status.sedangDibayar:
        return 'Menunggu Pembayaran';
      case _Status.pembayaranBerhasil:
      case _Status.sedangDiproses:
        return 'Pesanan disiapkan';
      case _Status.pesananSiap:
        return 'Pesanan siap diambil';
      case _Status.diambil:
        return 'Selesai';
      case _Status.dibatalkan:
        return 'Dibatalkan';
    }
  }

  static _Status fromDbString(String? dbStatus) {
    if (dbStatus == null) return _Status.sedangDibayar;
    switch (dbStatus) {
      case 'Menunggu Pembayaran':
        return _Status.sedangDibayar;
      case 'Pesanan disiapkan':
        return _Status.sedangDiproses;
      case 'Pesanan siap diambil':
        return _Status.pesananSiap;
      case 'Pesanan diambil':
      case 'Selesai':
        return _Status.diambil;
      case 'Dibatalkan':
        return _Status.dibatalkan;
      default:
        return _Status.sedangDibayar;
    }
  }
}

class _Item {
  final String nama;
  final int qty;
  final int hargaSatuan;
  final String? catatan;

  const _Item({
    required this.nama,
    required this.qty,
    required this.hargaSatuan,
    this.catatan,
  });

  int get subtotal => qty * hargaSatuan;
}

class _Order {
  final int? rawIdPickup;
  final String noPesanan;
  final String namaPelanggan;
  final String jamAmbil;
  final String metodeBayar;
  final int total;
  final DateTime createdAt;
  final DateTime payDeadline;
  final List<_Item> items;
  _Status status;

  _Order({
    this.rawIdPickup,
    required this.noPesanan,
    required this.namaPelanggan,
    required this.jamAmbil,
    required this.metodeBayar,
    required this.total,
    required this.createdAt,
    required this.payDeadline,
    required this.items,
    required this.status,
  });
}

String _formatRupiah(int value) {
  final s = value.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write('.');
    buf.write(s[i]);
  }
  return 'Rp $buf';
}

// ------------------------------------------------------------
// 2. HALAMAN ADMIN - PESANAN (PICKUP INTEGRASI SUPABASE)
// ------------------------------------------------------------

class AdminPesananPage extends StatefulWidget {
  final String branch;
  const AdminPesananPage({super.key, required this.branch});

  @override
  State<AdminPesananPage> createState() => _AdminPesananPageState();
}

class _AdminPesananPageState extends State<AdminPesananPage> {
  List<_Order> _orders = [];
  bool _isLoading = false;
  String? _errorMessage;
  Timer? _refreshTimer;

  _Status? _statusFilter;
  String _query = '';
  int _page = 0;
  static const int _perPage = 5;

  @override
  void initState() {
    super.initState();
    _loadOrders();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted && !_isLoading) _loadOrders(isSilent: true);
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadOrders({bool isSilent = false}) async {
    if (!isSilent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    if (!SupabaseService.isInitialized) {
      if (mounted && !isSilent) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Database Supabase belum dikonfigurasi.';
          _orders = [];
        });
      }
      return;
    }

    try {
      final idCabang = await SupabaseService.resolveBranchId(widget.branch);
      if (idCabang == null) {
        if (mounted) {
          setState(() {
            _orders = [];
            _isLoading = false;
            _errorMessage = null;
          });
        }
        return;
      }
      final rows =
      await SupabaseService.fetchAdminPickupOrders(idCabang: idCabang);
      final List<_Order> loaded = [];

      for (final row in rows) {
        final idPickup = (row['id_pickup'] as num?)?.toInt();
        final kode = row['kode_pesanan']?.toString() ?? 'ORD-$idPickup';
        final pengambil = row['nama_pengambil']?.toString() ?? 'Pelanggan';
        final total = (row['total_harga'] as num?)?.toInt() ?? 0;
        final jamPickup = row['waktu_pickup']?.toString() ?? '12:00';
        final dbStatus = row['status']?.toString();

        final detailsRaw = row['detail_pickup'] as List<dynamic>? ?? [];
        final items = detailsRaw.map((d) {
          final dMap = d as Map<String, dynamic>;
          final menuObj = dMap['menu'] as Map<String, dynamic>?;
          final namaMenu = menuObj?['nama_menu'] ?? 'Menu';
          final qty = (dMap['jumlah'] as num?)?.toInt() ?? 1;
          final hargaSatuan = (dMap['harga_satuan'] as num?)?.toInt() ?? 0;
          final catatan = dMap['catatan']?.toString();
          return _Item(
            nama: namaMenu,
            qty: qty,
            hargaSatuan: hargaSatuan,
            catatan: catatan,
          );
        }).toList();

        final pmbRaw = row['pembayaran'] as List<dynamic>? ?? [];
        String metodeBayar = 'QRIS';
        DateTime? deadline;

        if (pmbRaw.isNotEmpty) {
          final pMap = pmbRaw.first as Map<String, dynamic>;
          metodeBayar = pMap['jenis_pembayaran']?.toString() ?? 'QRIS';
          final rawDeadline = pMap['batas_waktu_bayar']?.toString();
          if (rawDeadline != null) {
            deadline = DateTime.tryParse(rawDeadline);
          }
        }

        final rawTgl = row['tanggal']?.toString();
        final created = rawTgl != null ? (DateTime.tryParse(rawTgl) ?? DateTime.now()) : DateTime.now();
        deadline ??= created.add(const Duration(minutes: 15));

        var status = _StatusX.fromDbString(dbStatus);

        if (status == _Status.sedangDibayar && DateTime.now().isAfter(deadline)) {
          status = _Status.dibatalkan;
          if (idPickup != null) {
            SupabaseService.updatePickupOrderStatus(
              idPickup: idPickup,
              newStatus: 'Dibatalkan',
            );
          }
        }

        loaded.add(_Order(
          rawIdPickup: idPickup,
          noPesanan: kode,
          namaPelanggan: pengambil,
          jamAmbil: jamPickup,
          metodeBayar: metodeBayar,
          total: total,
          createdAt: created,
          payDeadline: deadline,
          items: items,
          status: status,
        ));
      }

      if (mounted) {
        setState(() {
          _orders = loaded;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      debugPrint('[AdminPesananPage] Error: $e');
      if (mounted && !isSilent) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Gagal memuat pesanan dari Supabase: $e';
        });
      }
    }
  }

  List<_Order> get _filtered {
    final q = _query.toLowerCase();
    return _orders.where((o) {
      final cocokStatus = _statusFilter == null || o.status == _statusFilter;
      final cocokCari = q.isEmpty ||
          o.namaPelanggan.toLowerCase().contains(q) ||
          o.noPesanan.toLowerCase().contains(q);
      return cocokStatus && cocokCari;
    }).toList();
  }

  int get _pageCount {
    final n = (_filtered.length / _perPage).ceil();
    return n == 0 ? 1 : n;
  }

  List<_Order> get _pageItems {
    final list = _filtered;
    final start = _page * _perPage;
    if (start >= list.length) return [];
    final end = min(start + _perPage, list.length);
    return list.sublist(start, end);
  }

  int _hitung(_Status? status) {
    if (status == null) return _orders.length;
    int n = 0;
    for (final o in _orders) {
      if (o.status == status) n++;
    }
    return n;
  }

  Future<void> _ubahStatus(_Order order) async {
    final next = order.status.next;
    if (next == null) return;

    final oldStatus = order.status;
    setState(() {
      order.status = next;
    });

    if (order.rawIdPickup != null && SupabaseService.isInitialized) {
      try {
        await SupabaseService.updatePickupOrderStatus(
          idPickup: order.rawIdPickup!,
          newStatus: next.toDbString(),
        );
      } catch (e) {
        debugPrint('Gagal update status di Supabase: $e');
        setState(() {
          order.status = oldStatus;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Gagal memperbarui status: $e')),
          );
        }
        return;
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${order.noPesanan} → ${next.label}')),
      );
    }
  }

  Future<void> _batalkanPesanan(_Order order) async {
    setState(() {
      order.status = _Status.dibatalkan;
    });

    if (order.rawIdPickup != null && SupabaseService.isInitialized) {
      try {
        await SupabaseService.updatePickupOrderStatus(
          idPickup: order.rawIdPickup!,
          newStatus: 'Dibatalkan',
        );
      } catch (e) {
        debugPrint('Gagal batalkan pesanan di Supabase: $e');
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pesanan ${order.noPesanan} dibatalkan')),
      );
    }
  }

  void _lihatDetail(_Order order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DetailSheet(
        order: order,
        onUbahStatus: () => _ubahStatus(order),
        onBatalkan: () => _batalkanPesanan(order),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _pageItems;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pesanan Pickup'),
        actions: [
          IconButton(
            tooltip: 'Refresh Pesanan',
            icon: const Icon(Icons.refresh),
            onPressed: () => _loadOrders(),
          ),
        ],
      ),
      body: Column(
        children: [
          // ---------- Pencarian ----------
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Cari nama pelanggan / no. pesanan',
                prefixIcon: const Icon(Icons.search),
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

          // ---------- Filter status ----------
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                _filterChip('Semua', null),
                for (final s in _Status.values) _filterChip(s.label, s),
              ],
            ),
          ),

          // ---------- Tabel Pesanan ----------
          Expanded(
            child: _isLoading
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CircularProgressIndicator(color: Colors.deepPurple),
                        SizedBox(height: 12),
                        Text('Memuat pesanan dari Supabase...',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  )
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.error_outline,
                                  size: 48, color: Colors.red),
                              const SizedBox(height: 12),
                              Text(_errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.red)),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: () => _loadOrders(),
                                icon: const Icon(Icons.refresh),
                                label: const Text('Coba Lagi'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : items.isEmpty
                        ? const Center(
                            child: Text('Tidak ada pesanan ditemukan'))
                        : SingleChildScrollView(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                columns: const [
                                  DataColumn(label: Text('No. Pesanan')),
                                  DataColumn(label: Text('Pelanggan')),
                                  DataColumn(label: Text('Jam Ambil')),
                                  DataColumn(label: Text('Total')),
                                  DataColumn(label: Text('Metode Bayar')),
                                  DataColumn(label: Text('Status')),
                                  DataColumn(label: Text('Hitung Mundur')),
                                  DataColumn(label: Text('Aksi')),
                                ],
                                rows: items.map(_buildRow).toList(),
                              ),
                            ),
                          ),
          ),

          // ---------- Pagination ----------
          SafeArea(top: false, child: _buildPagination()),
        ],
      ),
    );
  }

  Widget _filterChip(String label, _Status? status) {
    final selected = _statusFilter == status;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        label: Text('$label (${_hitung(status)})'),
        selected: selected,
        onSelected: (_) => setState(() {
          _statusFilter = status;
          _page = 0;
        }),
      ),
    );
  }

  DataRow _buildRow(_Order o) {
    return DataRow(cells: [
      DataCell(Text(o.noPesanan)),
      DataCell(Text(o.namaPelanggan)),
      DataCell(Text(o.jamAmbil)),
      DataCell(Text(_formatRupiah(o.total))),
      DataCell(Text(o.metodeBayar)),
      DataCell(_StatusBadge(status: o.status)),
      DataCell(
        o.status == _Status.sedangDibayar
            ? _AdminCountdown(deadline: o.payDeadline)
            : const Text('-', style: TextStyle(color: Colors.grey)),
      ),
      DataCell(Row(
        children: [
          TextButton(
            onPressed: () => _lihatDetail(o),
            child: const Text('Lihat'),
          ),
          const SizedBox(width: 4),
          _AksiStatus(order: o, onUbah: () => _ubahStatus(o)),
        ],
      )),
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

// ------------------------------------------------------------
// 3. WIDGET PENDUKUNG & TIMER
// ------------------------------------------------------------

class _AdminCountdown extends StatefulWidget {
  final DateTime deadline;

  const _AdminCountdown({required this.deadline});

  @override
  State<_AdminCountdown> createState() => _AdminCountdownState();
}

class _AdminCountdownState extends State<_AdminCountdown> {
  Timer? _timer;
  late Duration _left;

  void _tick() {
    _left = widget.deadline.difference(DateTime.now());
    if (_left.isNegative) _left = Duration.zero;
  }

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(_tick);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = _left.inMinutes.toString().padLeft(2, '0');
    final s = (_left.inSeconds % 60).toString().padLeft(2, '0');
    final isDanger = _left.inMinutes < 3;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDanger
            ? Colors.red.withValues(alpha: 0.15)
            : Colors.amber.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.timer_outlined,
            size: 14,
            color: isDanger ? Colors.red : Colors.orange[800],
          ),
          const SizedBox(width: 4),
          Text(
            '$m:$s',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: isDanger ? Colors.red : Colors.orange[800],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final _Status status;
  const _StatusBadge({required this.status});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: status.color),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              color: status.color,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _AksiStatus extends StatelessWidget {
  final _Order order;
  final VoidCallback onUbah;
  const _AksiStatus({required this.order, required this.onUbah});

  @override
  Widget build(BuildContext context) {
    if (order.status == _Status.sedangDibayar) {
      return const SizedBox.shrink();
    }
    final label = order.status.actionLabel;
    if (label != null) {
      return ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF19352B),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        onPressed: onUbah,
        child: Text(label, style: const TextStyle(fontSize: 12)),
      );
    }
    if (order.status == _Status.diambil) {
      return const Icon(Icons.check_circle, color: Colors.green);
    }
    return const Text(
      'Batal otomatis',
      style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
    );
  }
}

class _Timeline extends StatelessWidget {
  final _Status status;
  const _Timeline({required this.status});

  @override
  Widget build(BuildContext context) {
    if (status == _Status.dibatalkan) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.red.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Text(
          'Pesanan dibatalkan otomatis karena batas waktu pembayaran (15 menit) habis.',
          style: TextStyle(color: Colors.red, fontWeight: FontWeight.w500),
        ),
      );
    }

    final current = _alur.indexOf(status);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int i = 0; i < _alur.length; i++)
          Expanded(
            child: Column(
              children: [
                Icon(
                  i < current
                      ? Icons.check_circle
                      : (i == current
                          ? Icons.radio_button_checked
                          : Icons.circle_outlined),
                  color: i < current
                      ? Colors.green
                      : (i == current ? _alur[i].color : Colors.grey),
                ),
                const SizedBox(height: 4),
                Text(
                  _alur[i].label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight:
                        i == current ? FontWeight.bold : FontWeight.normal,
                    color: i > current ? Colors.grey : null,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DetailSheet extends StatelessWidget {
  final _Order order;
  final VoidCallback onUbahStatus;
  final VoidCallback onBatalkan;

  const _DetailSheet({
    required this.order,
    required this.onUbahStatus,
    required this.onBatalkan,
  });

  @override
  Widget build(BuildContext context) {
    final actionLabel = order.status.actionLabel;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    order.noPesanan,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  _StatusBadge(status: order.status),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${order.namaPelanggan} • Ambil ${order.jamAmbil} • ${order.metodeBayar}',
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              _Timeline(status: order.status),
              const Divider(height: 24),

              Expanded(
                child: ListView.separated(
                  controller: scrollController,
                  itemCount: order.items.length,
                  separatorBuilder: (context, index) => const Divider(),
                  itemBuilder: (context, i) {
                    final item = order.items[i];
                    final catatan = item.catatan;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.nama,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${item.qty} × ${_formatRupiah(item.hargaSatuan)}',
                              ),
                              if (catatan != null && catatan.isNotEmpty)
                                Text(
                                  'Catatan: $catatan',
                                  style: const TextStyle(
                                    fontStyle: FontStyle.italic,
                                    color: Colors.grey,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Text(_formatRupiah(item.subtotal)),
                      ],
                    );
                  },
                ),
              ),

              const Divider(),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total Pembayaran',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  Text(
                    _formatRupiah(order.total),
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF19352B)),
                  ),
                ],
              ),

              if (actionLabel != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (order.status == _Status.sedangDibayar) ...[
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          onBatalkan();
                        },
                        child: const Text('Batalkan'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF19352B),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          Navigator.pop(context);
                          onUbahStatus();
                        },
                        child: Text(actionLabel),
                      ),
                    ),
                  ],
                ),
              ],
              const SafeArea(top: false, child: SizedBox(height: 4)),
            ],
          ),
        );
      },
    );
  }
}
