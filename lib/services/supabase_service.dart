import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/admin_pelanggan_page.dart';

class SupabaseService {
  // URL dan Publishable Key dari Supabase Dashboard
  static const String supabaseUrl = 'https://ccwebohsqgaumvlkeyfs.supabase.co';
  static const String supabaseAnonKey = 'sb_publishable_VMaU8jNrRuZzPI1B7cEUsw_1O6gOTpC';

  static bool _isInitialized = false;
  static bool get isInitialized => _isInitialized;

  /// Inisialisasi Supabase SDK
  static Future<void> init({String? url, String? anonKey}) async {
    final targetUrl = url ?? supabaseUrl;
    final targetKey = anonKey ?? supabaseAnonKey;

    if (targetUrl.contains('YOUR_SUPABASE') || targetKey.contains('YOUR_SUPABASE')) {
      debugPrint('[SupabaseService] URL/Key belum dikonfigurasi. Menggunakan data demo/mock.');
      _isInitialized = false;
      return;
    }

    try {
      await Supabase.initialize(
        url: targetUrl,
        // ignore: deprecated_member_use
        anonKey: targetKey,
      );
      _isInitialized = true;
      debugPrint('[SupabaseService] Supabase berhasil diinisialisasi.');
    } catch (e) {
      debugPrint('[SupabaseService] Gagal inisialisasi Supabase: $e');
      _isInitialized = false;
    }
  }

  static SupabaseClient get client => Supabase.instance.client;

  // ==========================================
  // MANAJEMEN PELANGGAN (ADMIN)
  // ==========================================

  /// Fetch seluruh data pelanggan dari tabel `users`, beserta riwayat `pickup` & `reservasi`
  static Future<List<AdminCustomer>> fetchAdminCustomers() async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi');
    }

    try {
      final response = await client
          .from('users')
          .select('''
            id_user,
            nama,
            email,
            no_telp,
            role,
            is_blocked,
            created_at,
            pickup (
              id_pickup,
              kode_pesanan,
              tanggal,
              total_harga,
              status,
              detail_pickup (
                jumlah,
                menu ( nama_menu )
              )
            ),
            reservasi (
              id_reservasi,
              kode_reservasi,
              tanggal_reservasi,
              waktu,
              jumlah_tamu,
              status_reservasi,
              cabang ( nama_cabang )
            )
          ''')
          .or('role.eq.Pelanggan,role.is.null')
          .order('id_user', ascending: false);

      final List<dynamic> data = response as List<dynamic>;

      return data.map((json) {
        final Map<String, dynamic> row = json as Map<String, dynamic>;

        // Parse list riwayat pesanan (pickup)
        final List<dynamic> pickupRaw = row['pickup'] as List<dynamic>? ?? [];
        final riwayatPesanan = pickupRaw.map((p) {
          final pMap = p as Map<String, dynamic>;
          final details = pMap['detail_pickup'] as List<dynamic>? ?? [];

          final items = details.map((d) {
            final dMap = d as Map<String, dynamic>;
            final menuObj = dMap['menu'] as Map<String, dynamic>?;
            final namaMenu = menuObj?['nama_menu'] ?? 'Menu';
            final qty = dMap['jumlah'] ?? 1;
            return '${qty}x $namaMenu';
          }).toList();

          final rawTanggal = pMap['tanggal']?.toString() ?? '';
          String tglFormatted = rawTanggal;
          if (rawTanggal.isNotEmpty) {
            final parsed = DateTime.tryParse(rawTanggal);
            if (parsed != null) {
              tglFormatted = '${parsed.day}/${parsed.month}/${parsed.year}';
            }
          }

          return CustomerOrderHistory(
            noPesanan: pMap['kode_pesanan']?.toString() ?? 'ORD-${pMap['id_pickup']}',
            tanggal: tglFormatted,
            total: (pMap['total_harga'] as num?)?.toInt() ?? 0,
            status: pMap['status']?.toString() ?? 'Selesai',
            items: items.isEmpty ? ['1x Pesanan'] : items,
          );
        }).toList();

        // Parse list riwayat reservasi
        final List<dynamic> rsvRaw = row['reservasi'] as List<dynamic>? ?? [];
        final riwayatReservasi = rsvRaw.map((r) {
          final rMap = r as Map<String, dynamic>;
          final cabangObj = rMap['cabang'] as Map<String, dynamic>?;
          final namaCabang = cabangObj?['nama_cabang'] ?? 'Cabang IBC';

          final rawTgl = rMap['tanggal_reservasi']?.toString() ?? '';

          return CustomerReservationHistory(
            noReservasi: rMap['kode_reservasi']?.toString() ?? 'RSV-${rMap['id_reservasi']}',
            tanggal: rawTgl,
            jam: rMap['waktu']?.toString() ?? '18:00',
            jumlahTamu: (rMap['jumlah_tamu'] as num?)?.toInt() ?? 1,
            status: rMap['status_reservasi']?.toString() ?? 'Selesai',
            cabang: namaCabang,
          );
        }).toList();

        // Parse tgl daftar user
        final rawCreatedAt = row['created_at']?.toString() ?? '';
        String tglDaftar = rawCreatedAt;
        if (rawCreatedAt.isNotEmpty) {
          final parsed = DateTime.tryParse(rawCreatedAt);
          if (parsed != null) {
            tglDaftar = '${parsed.day}/${parsed.month}/${parsed.year}';
          }
        }

        return AdminCustomer(
          id: 'CUST-${row['id_user']}',
          nama: row['nama']?.toString() ?? 'Tanpa Nama',
          email: row['email']?.toString() ?? '',
          noHp: row['no_telp']?.toString() ?? '-',
          tanggalDaftar: tglDaftar.isEmpty ? '-' : tglDaftar,
          riwayatPesanan: riwayatPesanan,
          riwayatReservasi: riwayatReservasi,
          isBlocked: row['is_blocked'] == true,
          rawIdUser: (row['id_user'] as num).toInt(),
        );
      }).toList();
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchAdminCustomers: $e');
      rethrow;
    }
  }

  /// Toggle status block user di database Supabase
  static Future<void> updateBlockStatus(int idUser, bool isBlocked) async {
    if (!isInitialized) return;
    await client
        .from('users')
        .update({'is_blocked': isBlocked})
        .eq('id_user', idUser);
  }

  /// Hapus user dari database Supabase
  static Future<void> deleteCustomerUser(int idUser) async {
    if (!isInitialized) return;
    await client
        .from('users')
        .delete()
        .eq('id_user', idUser);
  }
}
