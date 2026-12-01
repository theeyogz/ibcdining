import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../screens/admin_pelanggan_page.dart';

class SupabaseService {
  // URL dan Publishable Key dari Supabase Dashboard
  static const String supabaseUrl = 'https://ccwebohsqgaumvlkeyfs.supabase.co';
  static const String supabaseAnonKey = 'sb_publishable_VMaU8jNrRuZzPI1B7cEUsw_1O6gOTpC';

  static bool _isInitialized = false;
  static bool get isInitialized => _isInitialized;

  /// Helper untuk merubah password plain text menjadi Hash SHA-256
  static String hashPassword(String password) {
    final bytes = utf8.encode(password);
    return sha256.convert(bytes).toString();
  }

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

  // AUTENTIKASI (LOGIN & REGISTER)

  /// Registrasi pengguna baru ke Supabase tabel `users`
  static Future<void> registerUser({
    required String nama,
    required String email,
    required String password,
    String? noTelp,
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    final cleanEmail = email.trim().toLowerCase();
    final hashedPassword = hashPassword(password);

    final existing = await client
        .from('users')
        .select('id_user')
        .eq('email', cleanEmail)
        .maybeSingle();

    if (existing != null) {
      throw Exception('Email $cleanEmail sudah terdaftar. Silakan gunakan email lain atau masuk.');
    }

    await client.from('users').insert({
      'nama': nama.trim(),
      'email': cleanEmail,
      'password': hashedPassword,
      'no_telp': noTelp ?? '-',
      'role': 'Pelanggan',
      'is_blocked': false,
    });
  }

  /// Login pengguna dengan mengecek email & password di Supabase tabel `users`
  static Future<Map<String, dynamic>?> loginUser({
    required String email,
    required String password,
  }) async {
    if (!isInitialized) return null;

    final cleanEmail = email.trim().toLowerCase();
    final hashedPassword = hashPassword(password);

    var response = await client
        .from('users')
        .select()
        .eq('email', cleanEmail)
        .eq('password', hashedPassword)
        .maybeSingle();

    response ??= await client
        .from('users')
        .select()
        .eq('email', cleanEmail)
        .eq('password', password)
        .maybeSingle();

    if (response == null) return null;

    if (response['is_blocked'] == true) {
      throw Exception('AKUN_DIBLOKIR');
    }

    return response;
  }

  // MANAJEMEN PROFIL & UPLOAD FOTO USER

  /// Fetch profil user berdasarkan email
  static Future<Map<String, dynamic>?> fetchUserProfile(String email) async {
    if (!isInitialized) return null;
    final cleanEmail = email.trim().toLowerCase();
    try {
      final res = await client
          .from('users')
          .select('id_user, nama, email, no_telp, foto')
          .eq('email', cleanEmail)
          .maybeSingle();
      return res;
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchUserProfile: $e');
      return null;
    }
  }

  /// Upload foto profil ke Supabase Storage (Bucket 'avatars') & Update URL ke DB
  static Future<String?> uploadProfilePicture({
    required String email,
    required XFile imageFile,
  }) async {
    if (!isInitialized) return null;

    try {
      final cleanEmail = email.trim().toLowerCase();
      final bytes = await imageFile.readAsBytes();
      final ext = imageFile.name.split('.').last;
      final fileName = 'profile_${cleanEmail.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.$ext';

      await client.storage.from('avatars').uploadBinary(
        fileName,
        bytes,
        fileOptions: const FileOptions(
          upsert: true,
          contentType: 'image/jpeg',
        ),
      );

      final String publicUrl = client.storage.from('avatars').getPublicUrl(fileName);

      await client
          .from('users')
          .update({'foto': publicUrl})
          .eq('email', cleanEmail);

      return publicUrl;
    } catch (e) {
      debugPrint('[SupabaseService] Error uploadProfilePicture: $e');
      rethrow;
    }
  }

  /// Update data profil user (Nama, No HP, & Foto) di database
  static Future<void> updateUserProfile({
    required String email,
    required String newName,
    String? newPhone,
    String? newFotoUrl,
  }) async {
    if (!isInitialized) return;

    final cleanEmail = email.trim().toLowerCase();
    final updateData = <String, dynamic>{
      'nama': newName.trim(),
    };
    if (newPhone != null) {
      updateData['no_telp'] = newPhone.trim();
    }
    if (newFotoUrl != null) {
      updateData['foto'] = newFotoUrl;
    }

    await client
        .from('users')
        .update(updateData)
        .eq('email', cleanEmail);
  }

  // MANAJEMEN PELANGGAN (ADMIN)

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
            foto,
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

  // ARTIKEL & PROMO

  /// Ambil data artikel/promo dari tabel `artikel_promo`.
  /// - [publishedOnly] = true  -> khusus pelanggan (hanya status 'Published')
  /// - [publishedOnly] = false -> khusus admin (semua, termasuk Draft)
  static Future<List<Map<String, dynamic>>> fetchArtikelPromo({
    bool publishedOnly = false,
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      var query = client.from('artikel_promo').select();
      if (publishedOnly) {
        query = query.eq('status', 'Published');
      }

      final response = await query.order('created_at', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchArtikelPromo: $e');
      rethrow;
    }
  }

  /// Tambah artikel/promo baru. Mengembalikan row yang baru dibuat (lengkap dengan id_artikel).
  static Future<Map<String, dynamic>> insertArtikelPromo({
    required String judul,
    required String deskripsi,
    required String gambarUrl,
    required String kategori, // 'Artikel' | 'Promo'
    required String status, // 'Draft' | 'Published'
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      final row = await client
          .from('artikel_promo')
          .insert({
        'judul': judul,
        'deskripsi': deskripsi,
        'gambar_url': gambarUrl,
        'kategori': kategori,
        'status': status,
      })
          .select()
          .single();
      return Map<String, dynamic>.from(row);
    } catch (e) {
      debugPrint('[SupabaseService] Error insertArtikelPromo: $e');
      rethrow;
    }
  }

  /// Update artikel/promo. Mengembalikan row terbaru.
  static Future<Map<String, dynamic>> updateArtikelPromo({
    required int idArtikel,
    required String judul,
    required String deskripsi,
    required String gambarUrl,
    required String kategori,
    required String status,
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      final row = await client
          .from('artikel_promo')
          .update({
        'judul': judul,
        'deskripsi': deskripsi,
        'gambar_url': gambarUrl,
        'kategori': kategori,
        'status': status,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      })
          .eq('id_artikel', idArtikel)
          .select()
          .single();
      return Map<String, dynamic>.from(row);
    } catch (e) {
      debugPrint('[SupabaseService] Error updateArtikelPromo: $e');
      rethrow;
    }
  }

  /// Hapus artikel/promo.
  static Future<void> deleteArtikelPromo(int idArtikel) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      await client.from('artikel_promo').delete().eq('id_artikel', idArtikel);
    } catch (e) {
      debugPrint('[SupabaseService] Error deleteArtikelPromo: $e');
      rethrow;
    }
  }
}
