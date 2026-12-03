import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';
import 'supabase_service.dart';

// ==========================================
// PICKUP SERVICE: keranjang, checkout, pembayaran, dan riwayat pesanan
// tersambung ke Supabase (tabel keranjang, pickup, detail_pickup, pembayaran).
//
// Seluruh nama tabel, nama kolom, dan nilai status ada di class PickupDb di
// bawah ini. Kalau muncul error "column ... does not exist" atau
// "violates check constraint", cukup sesuaikan nilainya di sana.
// ==========================================

class PickupDb {
  PickupDb._();

  // ---------- tabel ----------
  static const String tPickup = 'pickup';
  static const String tDetail = 'detail_pickup';
  static const String tBayar = 'pembayaran';
  static const String tKeranjang = 'keranjang';
  static const String tCabang = 'cabang';

  // ---------- kolom pickup ----------
  static const String pId = 'id_pickup';
  static const String pKode = 'kode_pesanan';
  static const String pUser = 'id_user';
  static const String pCabang = 'id_cabang';
  static const String pNama = 'nama_pengambil';
  static const String pTanggal = 'tanggal';
  static const String pWaktu = 'waktu_pickup';
  static const String pTotal = 'total_harga';
  static const String pStatus = 'status';

  // ---------- kolom detail_pickup ----------
  // Kolom yang bernilai null tidak akan dikirim saat menyimpan.
  static const String dPickup = 'id_pickup';
  static const String dMenu = 'id_menu';
  static const String dJumlah = 'jumlah';
  static const String? dHarga = 'harga_satuan';
  static const String? dSubtotal = 'subtotal';
  static const String? dCatatan = 'catatan';

  // ---------- kolom pembayaran ----------
  static const String bId = 'id_pembayaran';
  static const String bPickup = 'id_pickup';
  static const String bKode = 'kode_pembayaran';
  static const String bJenis = 'jenis_pembayaran';
  static const String bKategori = 'kategori_tagihan';
  static const String bJumlah = 'jumlah_pembayaran';
  static const String bBatas = 'batas_waktu_bayar';
  static const String bStatus = 'status_pembayaran';
  static const String bCreated = 'created_at';
  static const String kategoriPickup = 'Pickup_Full';

  // ---------- kolom keranjang ----------
  static const String kUser = 'id_user';
  static const String kMenu = 'id_menu';
  static const String kJumlah = 'jumlah';
  static const String? kCatatan = 'catatan';

  // ---------- nilai status pesanan (kolom pickup.status) ----------
  static const String sMenunggu = 'Menunggu Pembayaran';
  static const String sDiproses = 'Pesanan disiapkan';
  static const String sSiap = 'Pesanan siap diambil';
  static const String sDiambil = 'Pesanan diambil';
  static const String sSelesai = 'Selesai';
  static const String sBatal = 'Dibatalkan';

  // ---------- nilai status pembayaran (kolom pembayaran.status_pembayaran) ----------
  static const String bsMenunggu = 'Pending';
  static const String bsLunas = 'Berhasil';
  static const String bsBatal = 'Gagal';
}

/// Error dengan pesan yang aman ditampilkan langsung ke pengguna.
class PickupException implements Exception {
  final String message;

  PickupException(this.message);

  @override
  String toString() => message;
}

// ---------- fungsi bantu ----------

/// Membaca teks status dari database dengan toleran terhadap variasi penulisan
/// (misalnya "Siap Diambil", "siap_diambil", "Selesai").
OrderStatus statusFromDb(String? raw) {
  final s = (raw ?? '').toLowerCase();
  if (s.contains('batal') || s.contains('kedaluwarsa')) {
    return OrderStatus.dibatalkan;
  }
  if (s.contains('menunggu')) return OrderStatus.menungguPembayaran;
  if (s.contains('selesai') || s.contains('pesanan diambil') || s == 'diambil' || s == 'selesai') {
    return OrderStatus.diambil;
  }
  if (s.contains('siap diambil') || s == 'pesanan siap diambil') {
    return OrderStatus.siapDiambil;
  }
  if (s.contains('disiapkan') || s.contains('diproses')) {
    return OrderStatus.diproses;
  }
  return OrderStatus.diproses;
}

DateTime? _parseTs(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  if (s.isEmpty) return null;
  final hasZone =
      s.endsWith('Z') || RegExp(r'[+-]\d{2}(:?\d{2})?$').hasMatch(s);
  final d = DateTime.tryParse(hasZone ? s : '${s}Z');
  return d?.toLocal();
}

TimeOfDay _parseTime(dynamic v) {
  var s = v?.toString() ?? '';
  if (s.contains('T')) s = s.split('T').last;
  final p = s.split(':');
  if (p.length >= 2) {
    final h = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    if (h != null && m != null) return TimeOfDay(hour: h, minute: m);
  }
  return const TimeOfDay(hour: 0, minute: 0);
}

String _two(int n) => n.toString().padLeft(2, '0');

String _timeToDb(TimeOfDay t) => '${_two(t.hour)}:${_two(t.minute)}:00';

String _dateToDb(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

int? _intOf(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse(v.toString());
}

dynamic _col(Map<String, dynamic> m, String? key) => key == null ? null : m[key];

String _dbError(Object e) {
  if (e is PostgrestException) return e.message;
  return e.toString();
}

// ---------- daftar cabang (nama <-> id) dari tabel cabang ----------

class _BranchDirectory {
  final Map<String, int> _idByKey = {};
  final Map<int, String> _nameById = {};

  bool get loaded => _idByKey.isNotEmpty;

  // Dibandingkan tanpa spasi/tanda baca supaya perbedaan kecil penulisan
  // (misalnya "Indah- Bekasi" dan "Indah-Bekasi") tidak jadi masalah.
  static String _key(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  Future<void> load() async {
    final rows = await SupabaseService.client
        .from(PickupDb.tCabang)
        .select('id_cabang, nama_cabang');
    _idByKey.clear();
    _nameById.clear();
    for (final r in rows) {
      final id = _intOf(r['id_cabang']);
      final name = r['nama_cabang']?.toString();
      if (id == null || name == null) continue;
      _idByKey[_key(name)] = id;
      _nameById[id] = name;
    }
  }

  int? idOf(String? name) => name == null ? null : _idByKey[_key(name)];

  String? nameOf(int? id) => id == null ? null : _nameById[id];
}

// ==========================================
// SERVICE
// ==========================================

class PickupService {
  int? _idUser;
  final _BranchDirectory _branches = _BranchDirectory();

  Timer? _poll;
  Timer? _cartDebounce;
  final Map<int, Timer> _expiry = {};
  String _lastCartSig = '';
  bool _polling = false;

  SupabaseClient get _db => SupabaseService.client;

  // ---------- sesi ----------

  /// Dipanggil setelah pelanggan berhasil login.
  Future<void> startSession({
    required int? idUser,
    required String name,
  }) async {
    _stop();
    if (!SupabaseService.isInitialized || idUser == null) return;

    _idUser = idUser;
    cartController.customerName = name;
    cartController.onOrderCancelled = _persistCancel;

    try {
      await _branches.load();
    } catch (e) {
      debugPrint('[PickupService] Gagal memuat cabang: ${_dbError(e)}');
    }

    await loadOrders();
    await _restoreCart();

    cartController.addListener(_onCartChanged);
    // Polling pemeriksaan status terbaru dari admin (tiap 5 detik)
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _pollStatuses());
  }

  /// Dipanggil saat logout: berhenti sinkron dan bersihkan data akun lama.
  void endSession() {
    _stop();
    cartController.clearSession();
  }

  void _stop() {
    _poll?.cancel();
    _poll = null;
    _cartDebounce?.cancel();
    _cartDebounce = null;
    for (final t in _expiry.values) {
      t.cancel();
    }
    _expiry.clear();
    cartController.removeListener(_onCartChanged);
    cartController.onOrderCancelled = null;
    _idUser = null;
    _lastCartSig = '';
  }

  // ---------- riwayat pesanan ----------

  Future<void> loadOrders() async {
    final id = _idUser;
    if (id == null) return;

    try {
      final rows = await _db
          .from(PickupDb.tPickup)
          .select('*, ${PickupDb.tDetail}(*, menu(*)), ${PickupDb.tBayar}(*)')
          .eq(PickupDb.pUser, id)
          .order(PickupDb.pId, ascending: false);

      final orders = [for (final r in rows) _orderFromRow(r)];
      cartController.syncOrders(orders);

      for (final o in cartController.orders) {
        _watchExpiry(o);
      }
    } catch (e) {
      debugPrint('[PickupService] Gagal memuat riwayat pesanan: ${_dbError(e)}');
    }
  }

  PickupOrder _orderFromRow(Map<String, dynamic> r) {
    final idPickup = _intOf(r[PickupDb.pId]) ?? 0;

    // Ambil data pembayaran terbaru (bisa berupa list atau satu objek).
    Map<String, dynamic>? pay;
    final rawPay = r[PickupDb.tBayar];
    if (rawPay is List && rawPay.isNotEmpty) {
      var bestId = -1;
      for (final p in rawPay) {
        final m = Map<String, dynamic>.from(p as Map);
        final pid = _intOf(m[PickupDb.bId]) ?? 0;
        if (pid >= bestId) {
          bestId = pid;
          pay = m;
        }
      }
    } else if (rawPay is Map) {
      pay = Map<String, dynamic>.from(rawPay);
    }

    final createdAt = _parseTs(pay?[PickupDb.bCreated]) ??
        _parseTs(r[PickupDb.pTanggal]) ??
        DateTime.now();
    final deadline = _parseTs(pay?[PickupDb.bBatas]) ??
        createdAt.add(CartController.paymentTimeout);

    final items = <CartItem>[];
    final details = (r[PickupDb.tDetail] as List?) ?? const [];
    for (final d in details) {
      final dm = Map<String, dynamic>.from(d as Map);
      final menu = dm['menu'] is Map
          ? Map<String, dynamic>.from(dm['menu'] as Map)
          : <String, dynamic>{};
      final harga =
          _intOf(_col(dm, PickupDb.dHarga)) ?? _intOf(menu['harga']) ?? 0;

      items.add(
        CartItem(
          menu: MenuItemModel(
            idMenu: _intOf(dm[PickupDb.dMenu]),
            name: menu['nama_menu']?.toString() ?? 'Menu',
            price: rupiah(harga),
            rawPrice: harga,
            category: menu['kategori_menu']?.toString() ?? '',
            description: menu['deskripsi']?.toString() ?? '',
            photoUrl: menu['foto']?.toString(),
          ),
          quantity: _intOf(dm[PickupDb.dJumlah]) ?? 1,
          note: _col(dm, PickupDb.dCatatan)?.toString() ?? '',
        ),
      );
    }

    final total = _intOf(r[PickupDb.pTotal]) ??
        items.fold<int>(0, (s, i) => s + i.subtotal);

    return PickupOrder(
      reference: r[PickupDb.pKode]?.toString() ?? 'PU-$idPickup',
      customerName: r[PickupDb.pNama]?.toString() ?? cartController.customerName,
      branch: _branches.nameOf(_intOf(r[PickupDb.pCabang])) ?? '-',
      pickupTime: _parseTime(r[PickupDb.pWaktu]),
      paymentMethod: pay?[PickupDb.bJenis]?.toString() ?? 'QRIS',
      items: items,
      total: total,
      createdAt: createdAt,
      payDeadline: deadline,
      status: statusFromDb(r[PickupDb.pStatus]?.toString()),
      idPickup: idPickup,
      idPembayaran: _intOf(pay?[PickupDb.bId]),
    );
  }

  // Memasang timer auto-batal untuk pesanan yang masih menunggu pembayaran.
  void _watchExpiry(PickupOrder o) {
    if (o.status != OrderStatus.menungguPembayaran) return;

    final left = o.payDeadline.difference(DateTime.now());
    if (left <= Duration.zero) {
      cartController.cancelIfUnpaid(o);
      return;
    }

    final key = o.idPickup ?? o.hashCode;
    _expiry[key]?.cancel();
    _expiry[key] = Timer(left, () => cartController.cancelIfUnpaid(o));
  }

  // ---------- checkout ----------

  /// Menyimpan pesanan ke database (pickup, detail_pickup, pembayaran), lalu
  /// membuat pesanan lokal berstatus "menunggu pembayaran".
  Future<PickupOrder> checkout({
    required String customerName,
    required TimeOfDay pickupTime,
    required String paymentMethod,
  }) async {
    final idUser = _idUser;
    if (!SupabaseService.isInitialized || idUser == null) {
      throw PickupException(
        'Akun ini belum tersambung ke database. Silakan keluar lalu masuk '
            'kembali dengan akun yang sudah terdaftar.',
      );
    }

    final branch = cartController.branch;
    if (branch == null) {
      throw PickupException('Cabang belum dipilih.');
    }

    if (!_branches.loaded) {
      try {
        await _branches.load();
      } catch (e) {
        throw PickupException('Gagal memuat daftar cabang: ${_dbError(e)}');
      }
    }
    final idCabang = _branches.idOf(branch);
    if (idCabang == null) {
      throw PickupException(
        'Cabang "$branch" tidak ditemukan di tabel cabang database.',
      );
    }

    final items = cartController.items;
    if (items.isEmpty) {
      throw PickupException('Keranjang masih kosong.');
    }
    for (final i in items) {
      if (i.menu.idMenu == null) {
        throw PickupException(
          'Menu "${i.menu.name}" belum tersinkron dengan database. '
              'Kosongkan keranjang, muat ulang halaman menu, lalu tambahkan lagi.',
        );
      }
    }

    final now = DateTime.now();
    final deadline = now.add(CartController.paymentTimeout);
    final kode = 'PU-${now.millisecondsSinceEpoch.toString().substring(7)}';
    final total = cartController.totalPrice;

    int? idPickup;
    int? idBayar;
    try {
      // 1) pickup
      final pickupRow = await _db
          .from(PickupDb.tPickup)
          .insert({
        PickupDb.pKode: kode,
        PickupDb.pUser: idUser,
        PickupDb.pCabang: idCabang,
        PickupDb.pNama: customerName,
        PickupDb.pTanggal: _dateToDb(now),
        PickupDb.pWaktu: _timeToDb(pickupTime),
        PickupDb.pTotal: total,
        PickupDb.pStatus: PickupDb.sMenunggu,
      })
          .select()
          .single();
      idPickup = _intOf(pickupRow[PickupDb.pId]);
      if (idPickup == null) {
        throw PickupException('Database tidak mengembalikan id pesanan.');
      }

      // 2) detail_pickup
      final detailRows = <Map<String, dynamic>>[
        for (final i in items)
          {
            PickupDb.dPickup: idPickup,
            PickupDb.dMenu: i.menu.idMenu,
            PickupDb.dJumlah: i.quantity,
            if (PickupDb.dHarga != null) PickupDb.dHarga!: i.menu.rawPrice,
            if (PickupDb.dSubtotal != null) PickupDb.dSubtotal!: i.subtotal,
            if (PickupDb.dCatatan != null) PickupDb.dCatatan!: i.note,
          },
      ];
      await _db.from(PickupDb.tDetail).insert(detailRows);

      // 3) pembayaran
      final bayarRow = await _db
          .from(PickupDb.tBayar)
          .insert({
        PickupDb.bPickup: idPickup,
        PickupDb.bKode: 'PAY-${kode.substring(3)}',
        PickupDb.bJenis: paymentMethod,
        PickupDb.bKategori: PickupDb.kategoriPickup,
        PickupDb.bJumlah: total,
        PickupDb.bBatas: deadline.toUtc().toIso8601String(),
        PickupDb.bStatus: PickupDb.bsMenunggu,
      })
          .select()
          .single();
      idBayar = _intOf(bayarRow[PickupDb.bId]);
    } catch (e) {
      if (idPickup != null) await _rollback(idPickup);
      if (e is PickupException) rethrow;
      throw PickupException('Gagal menyimpan pesanan ke database: ${_dbError(e)}');
    }

    final order = cartController.placeOrder(
      customerName: customerName,
      pickupTime: pickupTime,
      paymentMethod: paymentMethod,
      reference: kode,
      createdAt: now,
      payDeadline: deadline,
    );
    order.idPickup = idPickup;
    order.idPembayaran = idBayar;
    return order;
  }

  // Membersihkan data setengah jadi kalau penyimpanan gagal di tengah jalan.
  Future<void> _rollback(int idPickup) async {
    try {
      await _db.from(PickupDb.tBayar).delete().eq(PickupDb.bPickup, idPickup);
      await _db.from(PickupDb.tDetail).delete().eq(PickupDb.dPickup, idPickup);
      await _db.from(PickupDb.tPickup).delete().eq(PickupDb.pId, idPickup);
    } catch (e) {
      debugPrint('[PickupService] Rollback gagal: ${_dbError(e)}');
    }
  }

  // ---------- pembayaran ----------

  /// Menandai pesanan sudah dibayar di database lalu di aplikasi.
  /// DEMO: dipanggil saat QR diketuk. Pada sistem asli, dari payment gateway.
  /// Mengembalikan pesan error, atau null kalau berhasil.
  Future<String?> pay(PickupOrder order) async {
    if (order.status != OrderStatus.menungguPembayaran) return null;

    if (DateTime.now().isAfter(order.payDeadline)) {
      cartController.cancelIfUnpaid(order);
      return 'Waktu pembayaran sudah habis. Pesanan dibatalkan.';
    }

    final idPickup = order.idPickup;
    if (idPickup == null) {
      return 'Pesanan ini belum tersimpan di database.';
    }

    try {
      // Hanya berhasil kalau status di database masih "menunggu pembayaran".
      final updated = await _db
          .from(PickupDb.tPickup)
          .update({PickupDb.pStatus: PickupDb.sDiproses})
          .eq(PickupDb.pId, idPickup)
          .eq(PickupDb.pStatus, PickupDb.sMenunggu)
          .select();

      if (updated.isEmpty) {
        await _pollStatuses();
        return 'Pesanan sudah tidak bisa dibayar (sudah dibatalkan atau diproses).';
      }

      await _db
          .from(PickupDb.tBayar)
          .update({PickupDb.bStatus: PickupDb.bsLunas})
          .eq(PickupDb.bPickup, idPickup);

      cartController.confirmPayment(order);
      return null;
    } catch (e) {
      debugPrint('[PickupService] Gagal membayar: ${_dbError(e)}');
      return 'Gagal memproses pembayaran: ${_dbError(e)}';
    }
  }

  // Dipanggil CartController saat pesanan batal otomatis (lewat batas waktu).
  Future<void> _persistCancel(PickupOrder order) async {
    final idPickup = order.idPickup;
    if (idPickup == null || _idUser == null) return;

    try {
      await _db
          .from(PickupDb.tPickup)
          .update({PickupDb.pStatus: PickupDb.sBatal})
          .eq(PickupDb.pId, idPickup)
          .eq(PickupDb.pStatus, PickupDb.sMenunggu);

      await _db
          .from(PickupDb.tBayar)
          .update({PickupDb.bStatus: PickupDb.bsBatal})
          .eq(PickupDb.bPickup, idPickup)
          .eq(PickupDb.bStatus, PickupDb.bsMenunggu);
    } catch (e) {
      debugPrint('[PickupService] Gagal menyimpan pembatalan: ${_dbError(e)}');
    }
  }

  // ---------- status dari admin ----------

  // Mengambil status terbaru dari database tiap beberapa detik, supaya
  // perubahan status oleh admin langsung terlihat di aplikasi pelanggan.
  Future<void> _pollStatuses() async {
    if (_polling || _idUser == null) return;

    final active = cartController.orders
        .where((o) =>
    o.idPickup != null &&
        (o.status == OrderStatus.menungguPembayaran ||
            o.status == OrderStatus.diproses ||
            o.status == OrderStatus.siapDiambil))
        .toList();
    if (active.isEmpty) return;

    _polling = true;
    try {
      final rows = await _db
          .from(PickupDb.tPickup)
          .select('${PickupDb.pId}, ${PickupDb.pStatus}')
          .inFilter(PickupDb.pId, active.map((o) => o.idPickup!).toList());

      var changed = false;
      for (final r in rows) {
        final id = _intOf(r[PickupDb.pId]);
        final st = statusFromDb(r[PickupDb.pStatus]?.toString());
        for (final o in active) {
          if (o.idPickup == id && o.status != st) {
            o.status = st;
            changed = true;
          }
        }
      }
      if (changed) cartController.refresh();
    } catch (e) {
      debugPrint('[PickupService] Gagal memeriksa status: ${_dbError(e)}');
    } finally {
      _polling = false;
    }
  }

  // ---------- keranjang (tabel keranjang) ----------

  String _cartSignature() => cartController.items
      .map((i) => '${i.menu.idMenu}|${i.quantity}|${i.note}')
      .join(';');

  void _onCartChanged() {
    final sig = _cartSignature();
    if (sig == _lastCartSig) return;
    _lastCartSig = sig;

    _cartDebounce?.cancel();
    _cartDebounce = Timer(const Duration(milliseconds: 700), _syncCart);
  }

  // Menyimpan isi keranjang saat ini (hapus lalu tulis ulang). Kalau gagal,
  // keranjang tetap jalan di aplikasi, hanya tidak tersimpan di database.
  Future<void> _syncCart() async {
    final id = _idUser;
    if (id == null) return;

    try {
      await _db.from(PickupDb.tKeranjang).delete().eq(PickupDb.kUser, id);

      final rows = <Map<String, dynamic>>[
        for (final i in cartController.items)
          if (i.menu.idMenu != null)
            {
              PickupDb.kUser: id,
              PickupDb.kMenu: i.menu.idMenu,
              PickupDb.kJumlah: i.quantity,
              if (PickupDb.kCatatan != null) PickupDb.kCatatan!: i.note,
            },
      ];
      if (rows.isNotEmpty) {
        await _db.from(PickupDb.tKeranjang).insert(rows);
      }
    } catch (e) {
      debugPrint('[PickupService] Keranjang tidak tersimpan: ${_dbError(e)}');
    }
  }

  // Memulihkan keranjang yang tersimpan saat login (hanya jika keranjang kosong).
  Future<void> _restoreCart() async {
    final id = _idUser;
    if (id == null || cartController.items.isNotEmpty) {
      _lastCartSig = _cartSignature();
      return;
    }

    try {
      final rows = await _db
          .from(PickupDb.tKeranjang)
          .select('*, menu(*)')
          .eq(PickupDb.kUser, id);

      final items = <CartItem>[];
      String? branch;

      for (final r in rows) {
        final m = r['menu'];
        if (m is! Map) continue;
        final menu = Map<String, dynamic>.from(m);
        if ((menu['status'] ?? 'Tersedia').toString() != 'Tersedia') continue;

        final harga = _intOf(menu['harga']) ?? 0;
        items.add(
          CartItem(
            menu: MenuItemModel(
              idMenu: _intOf(menu['id_menu']),
              name: menu['nama_menu']?.toString() ?? 'Menu',
              price: rupiah(harga),
              rawPrice: harga,
              category: menu['kategori_menu']?.toString() ?? '',
              description: menu['deskripsi']?.toString() ?? '',
              photoUrl: menu['foto']?.toString(),
            ),
            quantity: _intOf(r[PickupDb.kJumlah]) ?? 1,
            note: _col(r, PickupDb.kCatatan)?.toString() ?? '',
          ),
        );
        branch ??= _branches.nameOf(_intOf(menu['id_cabang']));
      }

      if (items.isNotEmpty) {
        cartController.replaceCart(items, branch: branch);
      }
    } catch (e) {
      debugPrint('[PickupService] Gagal memulihkan keranjang: ${_dbError(e)}');
    }

    _lastCartSig = _cartSignature();
  }
}

final PickupService pickupService = PickupService();