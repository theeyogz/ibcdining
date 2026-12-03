import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'supabase_service.dart';

class UserReservationHistoryItem {
  final int? dbId;
  final String code;
  final String jenisReservasi; // 'Regular' atau 'Event'
  final String cabang;
  final String tanggal;
  final String waktu;
  final String detailSingkat;
  final int jumlahOrangOrPorsi;
  final int totalEstimasi;
  final String statusLabel;
  final bool isCancelled;
  final DateTime sortDate;

  const UserReservationHistoryItem({
    required this.dbId,
    required this.code,
    required this.jenisReservasi,
    required this.cabang,
    required this.tanggal,
    required this.waktu,
    required this.detailSingkat,
    required this.jumlahOrangOrPorsi,
    required this.totalEstimasi,
    required this.statusLabel,
    required this.isCancelled,
    required this.sortDate,
  });
}

class ReservationHistoryService {
  static SupabaseClient get _client => SupabaseService.client;

  static Future<int?> _resolveTargetUserId({
    int? idUser,
    String? email,
  }) async {
    if (idUser != null) return idUser;
    if (SupabaseService.activeUserId != null) {
      return SupabaseService.activeUserId;
    }

    final cleanEmail = (email ?? _client.auth.currentUser?.email ?? '')
        .trim()
        .toLowerCase();
    if (cleanEmail.isEmpty) return null;

    try {
      final row = await _client
          .from('users')
          .select('id_user')
          .eq('email', cleanEmail)
          .maybeSingle();
      final val = row?['id_user'];
      if (val is num) {
        final resolved = val.toInt();
        SupabaseService.activeUserId = resolved;
        return resolved;
      }
    } catch (e) {
      debugPrint('[ReservationHistoryService] Error resolveUserId: $e');
    }
    return null;
  }

  static bool _isPastRegularConfirmationDeadline(
      String tanggalStr,
      String jamStr,
      ) {
    if (tanggalStr.isEmpty || jamStr.isEmpty) return false;
    final parsedDate = DateTime.tryParse(tanggalStr);
    if (parsedDate == null) return false;

    final cleanJam = jamStr.replaceAll('WIB', '').trim();
    final parts = cleanJam.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '');
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    if (hour == null) return false;

    final reservationTime = DateTime(
      parsedDate.year,
      parsedDate.month,
      parsedDate.day,
      hour,
      minute,
    );
    final deadline = reservationTime.subtract(const Duration(minutes: 15));
    return DateTime.now().isAfter(deadline);
  }

  static bool _isDpPaymentExpired(List<dynamic> payList) {
    for (final item in payList) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final kategori = (map['kategori_tagihan'] ?? '').toString().toUpperCase();
      final statusPay =
      (map['status_pembayaran'] ?? '').toString().toLowerCase();

      if (kategori == 'DP_50' || payList.length == 1) {
        if (statusPay == 'berhasil') return false;
        if (statusPay == 'gagal' ||
            statusPay == 'expired' ||
            statusPay == 'batal') {
          return true;
        }
        final rawDeadline = map['batas_waktu_bayar']?.toString();
        if (rawDeadline != null && rawDeadline.isNotEmpty) {
          final parsed = DateTime.tryParse(rawDeadline);
          if (parsed != null && DateTime.now().isAfter(parsed.toLocal())) {
            return true;
          }
        }
      }
    }
    return false;
  }

  static bool _hasDpPaid(List<dynamic> payList, String statusLower) {
    if (statusLower.contains('lunas') ||
        statusLower.contains('100%') ||
        statusLower.contains('dp 50') ||
        statusLower.contains('dp50') ||
        statusLower.contains('aktif') ||
        statusLower.contains('selesai')) {
      return true;
    }

    for (final item in payList) {
      if (item is! Map) continue;
      final map = Map<String, dynamic>.from(item);
      final kategori = (map['kategori_tagihan'] ?? '').toString().toUpperCase();
      final statusPay =
      (map['status_pembayaran'] ?? '').toString().toLowerCase();
      if ((kategori == 'DP_50' || kategori == 'LUNAS_100') &&
          statusPay == 'berhasil') {
        return true;
      }
    }
    return false;
  }

  static Future<List<UserReservationHistoryItem>> fetchHistory({
    int? idUser,
    String? email,
  }) async {
    if (!SupabaseService.isInitialized) {
      return <UserReservationHistoryItem>[];
    }

    try {
      final targetUserId = await _resolveTargetUserId(
        idUser: idUser,
        email: email,
      );

      var query = _client.from('reservasi').select('''
        id_reservasi,
        kode_reservasi,
        id_user,
        jenis_reservasi,
        jenis_acara,
        area_pilihan,
        tanggal_reservasi,
        waktu,
        jumlah_tamu,
        jumlah_porsi,
        total_estimasi,
        status_reservasi,
        catatan_khusus,
        cabang ( nama_cabang ),
        ruangan ( nama_ruangan ),
        paket_reservasi ( nama_paket ),
        pembayaran (
          id_pembayaran,
          kategori_tagihan,
          jumlah_pembayaran,
          batas_waktu_bayar,
          status_pembayaran
        )
      ''');

      if (targetUserId != null) {
        query = query.eq('id_user', targetUserId);
      }

      final response = await query.order('id_reservasi', ascending: false);
      final List<dynamic> rows = response as List<dynamic>;
      final List<UserReservationHistoryItem> result = [];

      for (final raw in rows) {
        if (raw is! Map) continue;
        final r = Map<String, dynamic>.from(raw);

        final int? dbId = (r['id_reservasi'] as num?)?.toInt();
        final code = r['kode_reservasi']?.toString() ?? 'RSV-$dbId';
        final jenisRaw = (r['jenis_reservasi'] ?? 'Regular').toString();
        final isRegular = jenisRaw.toLowerCase() == 'regular';

        final cabangMap = r['cabang'] is Map
            ? Map<String, dynamic>.from(r['cabang'] as Map)
            : null;
        final cabangName =
            cabangMap?['nama_cabang']?.toString() ?? 'Cabang IBC';

        final tanggal = r['tanggal_reservasi']?.toString() ?? '-';
        final waktu = r['waktu']?.toString() ?? '-';
        final statusRaw = (r['status_reservasi'] ?? '').toString();
        final statusLower = statusRaw.toLowerCase();
        final List<dynamic> payList =
        r['pembayaran'] is List ? r['pembayaran'] as List<dynamic> : const [];

        String statusLabel = 'Berhasil';
        bool isCancelled = false;

        if (isRegular) {
          final isDitempati =
              statusLower.contains('ditempati') || statusLower.contains('selesai');
          final isBatalDb =
              statusLower.contains('batal') || statusLower.contains('cancel');

          if (isBatalDb) {
            isCancelled = true;
            statusLabel = 'Dibatalkan (H-15 Menit)';
          } else if (!isDitempati &&
              _isPastRegularConfirmationDeadline(tanggal, waktu)) {
            isCancelled = true;
            statusLabel = 'Dibatalkan (H-15 Menit)';
            if (dbId != null) {
              SupabaseService.updateAdminReservationStatus(dbId, 'Dibatalkan');
            }
          } else if (isDitempati) {
            statusLabel = 'Berhasil · Ditempati';
          } else {
            statusLabel = 'Berhasil · Menunggu Kedatangan';
          }
        } else {
          final dibatalkanAdmin =
              statusLower.contains('batal') || statusLower.contains('cancel');
          final dpSudahMasuk = _hasDpPaid(payList, statusLower);
          final dpExpired = !dpSudahMasuk && _isDpPaymentExpired(payList);

          if (dibatalkanAdmin) {
            isCancelled = true;
            statusLabel = dpSudahMasuk
                ? 'Dibatalkan (Setelah DP)'
                : 'Dibatalkan Admin';
          } else if (dpExpired) {
            isCancelled = true;
            statusLabel = 'Dibatalkan (DP > 15 Menit)';
            if (dbId != null) {
              SupabaseService.updateAdminReservationStatus(dbId, 'Dibatalkan');
            }
          } else if (statusLower.contains('lunas') ||
              statusLower.contains('100%')) {
            statusLabel = 'Berhasil · Lunas 100%';
          } else if (dpSudahMasuk) {
            statusLabel = 'Berhasil · DP 50% Terbayar';
          } else {
            statusLabel = 'Menunggu DP (Batas 15 Menit)';
          }
        }

        final jumlahOrg = ((r['jumlah_porsi'] as num?) ??
            (r['jumlah_tamu'] as num?) ??
            0)
            .toInt();
        final totalEst = ((r['total_estimasi'] as num?) ?? 0).toInt();

        final ruanganMap = r['ruangan'] is Map
            ? Map<String, dynamic>.from(r['ruangan'] as Map)
            : null;
        final namaRuangan =
            ruanganMap?['nama_ruangan']?.toString() ?? 'Ruangan';

        final detailSingkat = isRegular
            ? 'Meja Regular · ${r['area_pilihan'] ?? 'Area Meja'} · $jumlahOrg Tamu'
            : '${r['jenis_acara'] ?? 'Event'} · $namaRuangan · $jumlahOrg Porsi';

        final parsedDate = DateTime.tryParse(tanggal) ?? DateTime.now();

        result.add(
          UserReservationHistoryItem(
            dbId: dbId,
            code: code,
            jenisReservasi: isRegular ? 'Regular' : 'Event',
            cabang: cabangName,
            tanggal: tanggal,
            waktu: waktu,
            detailSingkat: detailSingkat,
            jumlahOrangOrPorsi: jumlahOrg,
            totalEstimasi: totalEst,
            statusLabel: statusLabel,
            isCancelled: isCancelled,
            sortDate: parsedDate,
          ),
        );
      }

      return result;
    } catch (e) {
      debugPrint('[ReservationHistoryService] Error fetchHistory: $e');
      return <UserReservationHistoryItem>[];
    }
  }
}