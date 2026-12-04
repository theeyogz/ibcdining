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

  /// ID user yang sedang aktif login di sesi aplikasi saat ini
  static int? activeUserId;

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

  // MANAJEMEN ARTIKEL DAN PROMO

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

  static Future<Map<String, dynamic>> insertArtikelPromo({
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

  static Future<void> deleteArtikelPromo(int idArtikel) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      await client
          .from('artikel_promo')
          .delete()
          .eq('id_artikel', idArtikel);
    } catch (e) {
      debugPrint('[SupabaseService] Error deleteArtikelPromo: $e');
      rethrow;
    }
  }

  // UPLOAD FOTO MENU KE STORAGE

  static Future<String> uploadMenuPicture({
    required XFile imageFile,
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      final bytes = await imageFile.readAsBytes();
      final ext = imageFile.name.split('.').last.toLowerCase();

      final contentType = switch (ext) {
        'jpg' || 'jpeg' => 'image/jpeg',
        'png' => 'image/png',
        'webp' => 'image/webp',
        _ => throw Exception('Format foto tidak didukung. Gunakan JPG, PNG, atau WEBP.'),
      };

      final fileName = 'menu_${DateTime.now().millisecondsSinceEpoch}.$ext';

      await client.storage.from('menu-images').uploadBinary(
        fileName,
        bytes,
        fileOptions: FileOptions(
          upsert: true,
          contentType: contentType,
        ),
      );

      return client.storage.from('menu-images').getPublicUrl(fileName);
    } catch (e) {
      debugPrint('[SupabaseService] Error uploadMenuPicture: $e');
      rethrow;
    }
  }

  // MANAJEMEN MENU

  /// Mengambil menu umum dan menu khusus cabang.
  static Future<List<Map<String, dynamic>>> fetchMenus({
    int? idCabang,
    bool tersediaOnly = false,
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      var query = client.from('menu').select();

      // Jika cabang dipilih, ambil menu umum + menu cabang tersebut.
      if (idCabang != null) {
        query = query.or(
          'id_cabang.eq.$idCabang,tipe_menu.eq.umum',
        );
      }

      if (tersediaOnly) {
        query = query.eq('status', 'Tersedia');
      }

      final response = await query.order('nama_menu');

      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchMenus: $e');
      rethrow;
    }
  }

  /// Menambahkan menu umum atau menu khusus cabang.
  static Future<Map<String, dynamic>> insertMenu({
    required int? idCabang,
    required String namaMenu,
    required String kategori,
    required int harga,
    String? deskripsi,
    String? photo,
    int stok = 0,
    String status = 'Tersedia',
    String tipeMenu = 'cabang',
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      if (tipeMenu != 'umum' && tipeMenu != 'cabang') {
        throw Exception('Jenis menu tidak valid.');
      }

      if (tipeMenu == 'cabang' && idCabang == null) {
        throw Exception('ID cabang wajib diisi untuk menu cabang.');
      }

      if (tipeMenu == 'umum' && idCabang != null) {
        throw Exception('Menu umum tidak boleh memiliki ID cabang.');
      }

      final row = await client
          .from('menu')
          .insert({
        'id_cabang': idCabang,
        'tipe_menu': tipeMenu,
        'nama_menu': namaMenu,
        'kategori_menu': kategori,
        'deskripsi': deskripsi,
        'harga': harga,
        'foto': photo,
        'stok': stok,
        'status': status,
      })
          .select()
          .single();

      return Map<String, dynamic>.from(row);
    } catch (e) {
      debugPrint('[SupabaseService] Error insertMenu: $e');
      rethrow;
    }
  }

  /// Mengubah data menu.
  static Future<Map<String, dynamic>> updateMenu({
    required int idMenu,
    String? namaMenu,
    String? kategori,
    String? deskripsi,
    int? harga,
    String? photo,
    int? stok,
    String? status,
  }) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      final data = <String, dynamic>{};

      if (namaMenu != null) data['nama_menu'] = namaMenu;
      if (kategori != null) data['kategori_menu'] = kategori;
      if (deskripsi != null) data['deskripsi'] = deskripsi;
      if (harga != null) data['harga'] = harga;
      if (photo != null) data['foto'] = photo;
      if (stok != null) data['stok'] = stok;
      if (status != null) data['status'] = status;

      final row = await client
          .from('menu')
          .update(data)
          .eq('id_menu', idMenu)
          .select()
          .single();

      return Map<String, dynamic>.from(row);
    } catch (e) {
      debugPrint('[SupabaseService] Error updateMenu: $e');
      rethrow;
    }
  }

  /// Menghapus menu.
  static Future<void> deleteMenu(int idMenu) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      await client
          .from('menu')
          .delete()
          .eq('id_menu', idMenu);
    } catch (e) {
      debugPrint('[SupabaseService] Error deleteMenu: $e');
      rethrow;
    }
  }

  // MANAJEMEN PESANAN (ADMIN PICKUP ORDERS)

  /// Fetch seluruh pesanan pickup untuk Admin dari database Supabase
  static Future<List<Map<String, dynamic>>> fetchAdminPickupOrders({int? idCabang}) async {
    if (!isInitialized) {
      throw Exception('Supabase belum dikonfigurasi.');
    }

    try {
      var query = client.from('pickup').select('''
        id_pickup,
        kode_pesanan,
        nama_pengambil,
        tanggal,
        waktu_pickup,
        total_harga,
        status,
        id_cabang,
        users ( nama, email, no_telp ),
        cabang ( nama_cabang ),
        detail_pickup (
          id_detail_pickup,
          jumlah,
          harga_satuan,
          subtotal,
          catatan,
          menu ( nama_menu )
        ),
        pembayaran (
          kode_pembayaran,
          jenis_pembayaran,
          kategori_tagihan,
          jumlah_pembayaran,
          batas_waktu_bayar,
          status_pembayaran
        )
      ''');

      if (idCabang != null) {
        query = query.eq('id_cabang', idCabang);
      }

      final response = await query.order('id_pickup', ascending: false);
      return List<Map<String, dynamic>>.from(response as List);
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchAdminPickupOrders: $e');
      rethrow;
    }
  }

  /// Update status pesanan pickup di database Supabase
  static Future<void> updatePickupOrderStatus({
    required int idPickup,
    required String newStatus,
  }) async {
    if (!isInitialized) return;

    try {
      await client
          .from('pickup')
          .update({'status': newStatus})
          .eq('id_pickup', idPickup);
    } catch (e) {
      debugPrint('[SupabaseService] Error updatePickupOrderStatus: $e');
      rethrow;
    }
  }

  // MANAJEMEN RESERVASI & DASHBOARD STATS ADMIN

  static Future<List<Map<String, dynamic>>> fetchAdminReservations({
    int? idCabang,
    String? namaCabang,
  }) async {
    if (!isInitialized) return [];

    try {
      var query = client.from('reservasi').select('''
        *,
        users ( nama, email, no_telp ),
        cabang ( id_cabang, nama_cabang ),
        ruangan ( id_ruangan, nama_ruangan ),
        paket_reservasi ( id_paket, nama_paket, harga_per_pax ),
        pembayaran ( id_pembayaran, kode_pembayaran, jenis_pembayaran, kategori_tagihan, jumlah_pembayaran, status_pembayaran )
      ''');

      if (idCabang != null) {
        query = query.eq('id_cabang', idCabang);
      }

      final response = await query.order('id_reservasi', ascending: false);
      final List<dynamic> rows = response as List<dynamic>;

      return rows
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((r) {
        final st = (r['status_reservasi'] ?? '').toString().toLowerCase();
        if (st.contains('selesai')) return false;

        if (namaCabang != null && namaCabang.isNotEmpty) {
          final cMap = r['cabang'] as Map<String, dynamic>?;
          final cName = cMap?['nama_cabang']?.toString() ?? '';
          if (cName.isNotEmpty && cName.toLowerCase() != namaCabang.toLowerCase()) {
            return false;
          }
        }
        return true;
      }).toList();
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchAdminReservations: $e');
      return [];
    }
  }

  static Future<void> updateAdminReservationStatus(
      int idReservasi,
      String status,
      ) async {
    if (!isInitialized) return;

    try {
      await client
          .from('reservasi')
          .update({'status_reservasi': status})
          .eq('id_reservasi', idReservasi);
    } catch (e) {
      debugPrint('[SupabaseService] Error updateAdminReservationStatus: $e');
      rethrow;
    }
  }

  static Future<void> updateAdminEventPaymentStatus(
      int idReservasi,
      String statusBayar,
      ) async {
    if (!isInitialized) return;

    try {
      await client
          .from('reservasi')
          .update({'status_reservasi': statusBayar})
          .eq('id_reservasi', idReservasi);

      final existingPay = await client
          .from('pembayaran')
          .select('id_pembayaran')
          .eq('id_reservasi', idReservasi)
          .maybeSingle();

      if (existingPay != null) {
        await client
            .from('pembayaran')
            .update({
          'status_pembayaran': statusBayar.contains('Lunas') ? 'Berhasil' : 'Pending',
          'kategori_tagihan': statusBayar.contains('Lunas') ? 'Lunas_100' : 'DP_50',
        })
            .eq('id_reservasi', idReservasi);
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error updateAdminEventPaymentStatus: $e');
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> fetchAdminDashboardStats({
    String? branch,
    int? idCabang,
  }) async {
    if (!isInitialized) {
      return {
        'omsetHariIni': 0,
        'pesananPickupCount': 0,
        'reservasiRegularCount': 0,
        'reservasiEventCount': 0,
        'recentOrders': <Map<String, dynamic>>[],
        'recentReservations': <Map<String, dynamic>>[],
      };
    }

    try {
      final now = DateTime.now();
      final todayStr =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      // 1. Pickup Hari Ini
      var pickupQuery = client
          .from('pickup')
          .select('id_pickup, kode_pesanan, nama_pengambil, total_harga, status, tanggal, waktu_pickup, cabang(nama_cabang)')
          .eq('tanggal', todayStr)
          .neq('status', 'Dibatalkan');

      if (idCabang != null) {
        pickupQuery = pickupQuery.eq('id_cabang', idCabang);
      }

      final pickupRows = await pickupQuery.order('id_pickup', ascending: false);
      final List<dynamic> pList = pickupRows as List<dynamic>;

      int totalPickupOmset = 0;
      for (final p in pList) {
        totalPickupOmset += ((p['total_harga'] as num?) ?? 0).toInt();
      }

      // 2. Reservasi Hari Ini
      var rsvQuery = client
          .from('reservasi')
          .select('*, users(nama, no_telp), cabang(nama_cabang), ruangan(nama_ruangan)')
          .eq('tanggal_reservasi', todayStr)
          .neq('status_reservasi', 'Dibatalkan');

      if (idCabang != null) {
        rsvQuery = rsvQuery.eq('id_cabang', idCabang);
      }

      final rsvRows = await rsvQuery.order('id_reservasi', ascending: false);
      final List<dynamic> rList = rsvRows as List<dynamic>;

      int regCount = 0;
      int evtCount = 0;
      int totalEventOmset = 0;

      for (final r in rList) {
        final jenis = (r['jenis_reservasi'] ?? 'Regular').toString();
        if (jenis.toLowerCase() == 'regular') {
          regCount++;
        } else {
          evtCount++;
          totalEventOmset += ((r['total_estimasi'] as num?) ?? 0).toInt();
        }
      }

      return {
        'omsetHariIni': totalPickupOmset + totalEventOmset,
        'pesananPickupCount': pList.length,
        'reservasiRegularCount': regCount,
        'reservasiEventCount': evtCount,
        'recentOrders': pList.take(5).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        'recentReservations': rList.take(5).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
      };
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchAdminDashboardStats: $e');
      return {
        'omsetHariIni': 0,
        'pesananPickupCount': 0,
        'reservasiRegularCount': 0,
        'reservasiEventCount': 0,
        'recentOrders': <Map<String, dynamic>>[],
        'recentReservations': <Map<String, dynamic>>[],
      };
    }
  }

  /// Laporan cashflow per cabang per hari.
  static Future<Map<String, Map<String, int>>> fetchCashflowReport({
    int rangeDays = 7,
  }) async {
    final result = <String, Map<String, int>>{};
    if (!isInitialized) return result;

    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startStr = fmt(today.subtract(Duration(days: rangeDays - 1)));
    final todayStr = fmt(today);

    try {
      final rows = await client
          .from('pembayaran')
          .select('''
            jumlah_pembayaran,
            status_pembayaran,
            pickup ( tanggal, cabang ( nama_cabang ) ),
            reservasi ( tanggal_reservasi, cabang ( nama_cabang ) )
          ''')
          .eq('status_pembayaran', 'Berhasil')
          .order('id_pembayaran', ascending: false)
          .limit(1000);

      for (final row in rows) {
        final amount = ((row['jumlah_pembayaran'] as num?) ?? 0).toInt();

        final pickup = row['pickup'] as Map<String, dynamic>?;
        final rsv = row['reservasi'] as Map<String, dynamic>?;

        String rawTgl = '';
        Map<String, dynamic>? cabangObj;

        if (pickup != null) {
          rawTgl = pickup['tanggal']?.toString() ?? '';
          cabangObj = pickup['cabang'] as Map<String, dynamic>?;
        } else if (rsv != null) {
          rawTgl = rsv['tanggal_reservasi']?.toString() ?? '';
          cabangObj = rsv['cabang'] as Map<String, dynamic>?;
        } else {
          continue;
        }

        if (rawTgl.length < 10) continue;
        final tgl = rawTgl.substring(0, 10);
        if (tgl.compareTo(startStr) < 0 || tgl.compareTo(todayStr) > 0) continue;

        final branchName = cabangObj?['nama_cabang']?.toString() ?? 'Lainnya';
        result.putIfAbsent(branchName, () => {});
        result[branchName]![tgl] = (result[branchName]![tgl] ?? 0) + amount;
      }
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchCashflowReport: $e');
      rethrow;
    }

    return result;
  }

  static String _normalizeAreaKey(String? raw) {
    final s = (raw ?? '').toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (s.contains('outdoor')) return 'Outdoor';
    if (s.contains('smoking') && !s.contains('non')) return 'Indoor (Smoking)';
    return 'Indoor (Non-Smoking)';
  }

  static Future<Map<String, dynamic>> fetchAreaAndRoomCapacityStatus(int idCabang) async {
    if (!isInitialized) return {};

    try {
      final mejaRows = await client
          .from('meja')
          .select('id_meja, area_meja, kapasitas, status_meja')
          .eq('id_cabang', idCabang);

      final Map<String, int> totalCapacityByArea = {
        'Indoor (Non-Smoking)': 0,
        'Indoor (Smoking)': 0,
        'Outdoor': 0,
      };

      for (final m in mejaRows) {
        final rawArea = m['area_meja']?.toString();
        final normKey = _normalizeAreaKey(rawArea);
        final cap = ((m['kapasitas'] as num?) ?? 4).toInt();
        totalCapacityByArea[normKey] = (totalCapacityByArea[normKey] ?? 0) + cap;
      }

      final ruanganRows = await client
          .from('ruangan')
          .select('id_ruangan, nama_ruangan')
          .eq('id_cabang', idCabang);

      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      final rsvRows = await client
          .from('reservasi')
          .select('area_pilihan, jumlah_tamu, jenis_reservasi, status_reservasi, id_ruangan, ruangan(id_ruangan, nama_ruangan), waktu')
          .eq('id_cabang', idCabang)
          .eq('tanggal_reservasi', todayStr)
          .neq('status_reservasi', 'Dibatalkan')
          .not('status_reservasi', 'ilike', '%selesai%');

      final Map<String, int> usedGuestsByArea = {
        'Indoor (Non-Smoking)': 0,
        'Indoor (Smoking)': 0,
        'Outdoor': 0,
      };

      final Map<int, String> bookedRoomsToday = {};
      final List<Map<String, dynamic>> unmappedActiveEvents = [];

      for (final r in rsvRows) {
        final jenis = (r['jenis_reservasi'] ?? 'Regular').toString();
        if (jenis.toLowerCase() == 'regular') {
          final rawArea = r['area_pilihan']?.toString();
          final normKey = _normalizeAreaKey(rawArea);
          final tamu = ((r['jumlah_tamu'] as num?) ?? 0).toInt();
          usedGuestsByArea[normKey] = (usedGuestsByArea[normKey] ?? 0) + tamu;
        } else {
          final roomId = (r['id_ruangan'] as num?)?.toInt();
          final waktu = r['waktu']?.toString() ?? '18:00';
          final formattedWaktu = waktu.length >= 5 ? waktu.substring(0, 5) : waktu;
          if (roomId != null) {
            bookedRoomsToday[roomId] = formattedWaktu;
          } else {
            final roomObj = r['ruangan'] as Map<String, dynamic>?;
            final roomName = roomObj?['nama_ruangan']?.toString() ?? 'Ruangan VIP';
            unmappedActiveEvents.add({
              'roomName': roomName,
              'status': 'Dipesan (Event)',
              'info': formattedWaktu,
            });
          }
        }
      }

      final List<Map<String, dynamic>> roomStatuses = [];
      for (final rm in ruanganRows) {
        final roomId = (rm['id_ruangan'] as num?)?.toInt();
        final roomName = rm['nama_ruangan']?.toString() ?? 'Ruangan VIP';
        if (roomName.toLowerCase().contains('ballroom')) continue;

        if (roomId != null && bookedRoomsToday.containsKey(roomId)) {
          roomStatuses.add({
            'roomName': roomName,
            'status': 'Dipesan (Event)',
            'info': bookedRoomsToday[roomId]!,
          });
        } else {
          roomStatuses.add({
            'roomName': roomName,
            'status': 'Bebas / Tersedia',
            'info': '-',
          });
        }
      }

      for (final un in unmappedActiveEvents) {
        if (!un['roomName'].toString().toLowerCase().contains('ballroom') &&
            !roomStatuses.any((rs) => rs['roomName'] == un['roomName'])) {
          roomStatuses.add(un);
        }
      }

      if (roomStatuses.isEmpty) {
        roomStatuses.add({
          'roomName': 'VIP Hall Room A',
          'status': 'Bebas / Tersedia',
          'info': '-',
        });
      }

      final int totalIndoorNon = totalCapacityByArea['Indoor (Non-Smoking)']!;
      final int totalIndoorSmk = totalCapacityByArea['Indoor (Smoking)']!;
      final int totalOutdoor = totalCapacityByArea['Outdoor']!;

      return {
        'areas': {
          'Indoor Non-Smoking': {
            'total': totalIndoorNon,
            'terisi': usedGuestsByArea['Indoor (Non-Smoking)']!,
          },
          'Indoor Smoking': {
            'total': totalIndoorSmk,
            'terisi': usedGuestsByArea['Indoor (Smoking)']!,
          },
          'Outdoor Garden': {
            'total': totalOutdoor,
            'terisi': usedGuestsByArea['Outdoor']!,
          },
        },
        'rooms': roomStatuses,
      };
    } catch (e) {
      debugPrint('[SupabaseService] Error fetchAreaAndRoomCapacityStatus: $e');
      return {};
    }
  }

  /// Mencari id cabang berdasarkan nama. Kalau belum ada, dibuat otomatis.
  /// Mengembalikan null kalau gagal (TIDAK lagi fallback ke cabang 1).
  static const int _cipeteBranchId = 2;

  static Future<int?> resolveBranchId(String branchName) async {
    if (!isInitialized) return null;

    try {
      final cleanName = branchName.trim();

      // Cabang IBC Cipete-Jakarta dipetakan langsung ke id_cabang = 2
      // (tempat baris meja AREA-IN / AREA-OD / AREA-SM berada di Supabase).
      final isCipete = cleanName.toLowerCase().contains('cipete');

      final existing = isCipete
          ? {'id_cabang': _cipeteBranchId}
          : await client
          .from('cabang')
          .select('id_cabang')
          .ilike('nama_cabang', cleanName)
          .maybeSingle();

      int branchId;
      if (existing != null) {
        branchId = (existing['id_cabang'] as num).toInt();
      } else {
        final inserted = await client
            .from('cabang')
            .insert({
          'nama_cabang': cleanName,
          'alamat_cabang': 'Alamat $cleanName',
          'no_telp_cabang': '08123456789',
        })
            .select('id_cabang')
            .single();

        branchId = (inserted['id_cabang'] as num).toInt();
      }

      // Auto-seed default rooms (ruangan) and menu if not present for this branch
      try {
        final ruanganCheck = await client
            .from('ruangan')
            .select('id_ruangan')
            .eq('id_cabang', branchId)
            .limit(1)
            .maybeSingle();

        if (ruanganCheck == null) {
          await client.from('ruangan').insert([
            {'id_cabang': branchId, 'nama_ruangan': 'VIP Hall Room A', 'jenis_ruangan': 'VIP', 'kapasitas_min': 30, 'kapasitas_max': 50, 'deskripsi': 'Ruangan VIP AC eksklusif'},
          ]);
        }

        final menuCheck = await client
            .from('menu')
            .select('id_menu')
            .eq('id_cabang', branchId)
            .limit(1)
            .maybeSingle();

        if (menuCheck == null) {
          await client.from('menu').insert([
            {
              'id_cabang': branchId,
              'nama_menu': 'Gurame bakar',
              'kategori_menu': 'Makanan',
              'deskripsi': 'Ikan gurame segar dibakar dengan bumbu kecap rempah khas Nusantara.',
              'harga': 145000,
              'stok': 100,
              'status': 'Tersedia',
            },
            {
              'id_cabang': branchId,
              'nama_menu': 'Gurame asam manis',
              'kategori_menu': 'Makanan',
              'deskripsi': 'Ikan gurame krispi disiram saus asam manis spesial.',
              'harga': 145000,
              'stok': 100,
              'status': 'Tersedia',
            },
            {
              'id_cabang': branchId,
              'nama_menu': 'Udang goreng tepung',
              'kategori_menu': 'Camilan',
              'deskripsi': 'Udang pilihan digoreng balut tepung krispi dan gurih.',
              'harga': 120000,
              'stok': 100,
              'status': 'Tersedia',
            },
            {
              'id_cabang': branchId,
              'nama_menu': 'Nasi Liwet',
              'kategori_menu': 'Makanan',
              'deskripsi': 'Nasi gurih dimasak dengan santan, rempah, dan teri Medan.',
              'harga': 55000,
              'stok': 100,
              'status': 'Tersedia',
            },
            {
              'id_cabang': branchId,
              'nama_menu': 'Es Teh Manis',
              'kategori_menu': 'Minuman',
              'deskripsi': 'Teh melati seduh dingin dengan gula asli.',
              'harga': 15000,
              'stok': 100,
              'status': 'Tersedia',
            },
            {
              'id_cabang': branchId,
              'nama_menu': 'Kopi Susu',
              'kategori_menu': 'Minuman',
              'deskripsi': 'Kopi susu gula aren spesial.',
              'harga': 18000,
              'stok': 100,
              'status': 'Tersedia',
            },
          ]);
        }
      } catch (seedErr) {
        debugPrint('[SupabaseService] Auto-seed error for branch $branchId: $seedErr');
      }

      return branchId;
    } catch (e) {
      debugPrint('[SupabaseService] Error resolveBranchId: $e');
      return null;
    }
  }
}