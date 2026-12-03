import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../common.dart';
import '../services/supabase_service.dart';

class BranchOption {
  final int id;
  final String name;

  const BranchOption({required this.id, required this.name});
}

class EventRoom {
  final int? id;
  final String name;
  final int minCap;
  final int maxCap;

  const EventRoom(this.name, this.minCap, this.maxCap, {this.id});

  String get label => '$name ($minCap-$maxCap org)';
}

class EventPackage {
  final int? id;
  final String name;
  final int pricePerPax;

  const EventPackage(this.name, this.pricePerPax, {this.id});

  String get label => '$name · ${rupiah(pricePerPax)}/pax';
}

class RegularSlotStore {
  static const Map<String, int> fallbackAreaCapacity = {
    'Indoor (Non-Smoking)': 20,
    'Outdoor': 15,
    'Indoor (Smoking)': 10,
  };

  final Map<String, int> _branchAreaCapacity = {};
  final Map<String, int> _branchAreaTableId = {};
  final Map<String, int> _booked = {};

  static const int closeHour = 22;
  static const int holdHours = 2;

  Iterable<String> _heldKeys(
      int branchId, DateTime date, TimeOfDay time, String area) sync* {
    for (int h = time.hour; h < time.hour + holdHours && h < closeHour; h++) {
      yield '$branchId|${date.year}-${date.month}-${date.day}|$h|$area';
    }
  }

  void setTableDataFromDb({
    required int branchId,
    required String area,
    required int totalCapacity,
    int? sampleTableId,
  }) {
    _branchAreaCapacity['$branchId|$area'] = totalCapacity;
    if (sampleTableId != null) {
      _branchAreaTableId['$branchId|$area'] = sampleTableId;
    }
  }

  int? tableIdFor(int branchId, String area) =>
      _branchAreaTableId['$branchId|$area'];

  int capacityOf(String area, {int? branchId}) {
    if (branchId != null) {
      final cap = _branchAreaCapacity['$branchId|$area'];
      if (cap != null) return cap;
    }
    return fallbackAreaCapacity[area] ?? 0;
  }

  int remaining(int branchId, DateTime date, TimeOfDay time, String area) {
    int busiest = 0;
    for (final k in _heldKeys(branchId, date, time, area)) {
      final used = _booked[k] ?? 0;
      if (used > busiest) busiest = used;
    }
    final left = capacityOf(area, branchId: branchId) - busiest;
    return left < 0 ? 0 : left;
  }

  void book(int branchId, DateTime date, TimeOfDay time, String area,
      int guests) {
    for (final k in _heldKeys(branchId, date, time, area)) {
      _booked[k] = (_booked[k] ?? 0) + guests;
    }
  }

  void resetBookings() {
    _booked.clear();
  }
}

final RegularSlotStore regularSlotStore = RegularSlotStore();

class _ReservationDataService {
  final SupabaseClient _db = Supabase.instance.client;

  static const List<BranchOption> fallbackBranches = [
    BranchOption(id: 1, name: 'IBC Jemursari-Surabaya'),
    BranchOption(id: 2, name: 'IBC Indragiri-Surabaya'),
    BranchOption(id: 3, name: 'IBC Manyar Kartoarjo-Surabaya'),
  ];

  static const List<EventRoom> fallbackRooms = [
    EventRoom('Ruang Meeting', 30, 40),
    EventRoom('Ruang VIP', 30, 50),
    EventRoom('Ruang Pendopo', 50, 100),
  ];

  static const List<EventPackage> fallbackPackages = [
    EventPackage('Paket Silver', 85000),
    EventPackage('Paket Gold', 110000),
    EventPackage('Paket Platinum', 150000),
  ];

  Future<List<BranchOption>> loadBranches() async {
    try {
      final rows = await _db
          .from('cabang')
          .select('id_cabang, nama_cabang')
          .order('id_cabang', ascending: true);

      if (rows.isNotEmpty) {
        return rows
            .map<BranchOption>(
              (r) => BranchOption(
            id: (r['id_cabang'] as num).toInt(),
            name: r['nama_cabang'] as String,
          ),
        )
            .toList();
      }
    } catch (_) {}

    if (ibcBranches.isNotEmpty) {
      return ibcBranches
          .asMap()
          .entries
          .map((e) => BranchOption(id: e.key + 1, name: e.value))
          .toList();
    }
    return fallbackBranches;
  }

  Future<void> syncRegularTablesAndSlots() async {
    try {
      final tableRows = await _db
          .from('meja')
          .select('id_meja, id_cabang, area_meja, kapasitas, status_meja')
          .order('id_meja', ascending: true);

      final Map<String, int> sumCap = {};
      final Map<String, int> firstTableId = {};

      for (final row in tableRows) {
        final branchId = (row['id_cabang'] as num?)?.toInt();
        final area = row['area_meja'] as String?;
        final cap = ((row['kapasitas'] as num?) ?? 0).toInt();
        final tableId = (row['id_meja'] as num?)?.toInt();
        final status = (row['status_meja'] as String?) ?? '';

        if (branchId == null || area == null || cap <= 0) continue;
        if (status.toLowerCase().contains('nonaktif') ||
            status.toLowerCase().contains('tidak')) {
          continue;
        }

        final key = '$branchId|$area';
        sumCap[key] = (sumCap[key] ?? 0) + cap;
        if (tableId != null && !firstTableId.containsKey(key)) {
          firstTableId[key] = tableId;
        }
      }

      sumCap.forEach((key, totalCap) {
        final parts = key.split('|');
        final bId = int.tryParse(parts[0]);
        final area = parts.sublist(1).join('|');
        if (bId != null) {
          regularSlotStore.setTableDataFromDb(
            branchId: bId,
            area: area,
            totalCapacity: totalCap,
            sampleTableId: firstTableId[key],
          );
        }
      });
    } catch (_) {}

    try {
      final rows = await _db
          .from('reservasi')
          .select(
          'id_cabang, area_pilihan, tanggal_reservasi, waktu, jumlah_tamu, status_reservasi')
          .eq('jenis_reservasi', 'Regular')
          .neq('status_reservasi', 'Dibatalkan');

      regularSlotStore.resetBookings();
      for (final r in rows) {
        final area = r['area_pilihan'] as String?;
        final branchId = (r['id_cabang'] as num?)?.toInt();
        final dateStr = r['tanggal_reservasi'] as String?;
        final timeStr = r['waktu'] as String?;
        final guests = ((r['jumlah_tamu'] as num?) ?? 0).toInt();

        if (area == null ||
            branchId == null ||
            dateStr == null ||
            timeStr == null ||
            guests <= 0) {
          continue;
        }

        final parsedDate = DateTime.tryParse(dateStr);
        final timeParts = timeStr.split(':');
        final hour = int.tryParse(timeParts.isNotEmpty ? timeParts[0] : '');
        final minute =
            int.tryParse(timeParts.length > 1 ? timeParts[1] : '0') ?? 0;

        if (parsedDate != null && hour != null) {
          regularSlotStore.book(
            branchId,
            parsedDate,
            TimeOfDay(hour: hour, minute: minute),
            area,
            guests,
          );
        }
      }
    } catch (_) {}
  }

  Future<List<EventRoom>> loadRooms(int branchId) async {
    try {
      final rows = await _db
          .from('ruangan')
          .select('id_ruangan, nama_ruangan, kapasitas_min, kapasitas_max')
          .eq('id_cabang', branchId)
          .order('id_ruangan', ascending: true);

      if (rows.isNotEmpty) {
        return rows
            .map<EventRoom>(
              (r) => EventRoom(
            r['nama_ruangan'] as String,
            ((r['kapasitas_min'] as num?) ?? 30).toInt(),
            ((r['kapasitas_max'] as num?) ?? 100).toInt(),
            id: (r['id_ruangan'] as num?)?.toInt(),
          ),
        )
            .toList();
      }
    } catch (_) {}
    return fallbackRooms;
  }

  Future<int?> _resolveRoomId(int branchId, EventRoom room) async {
    if (room.id != null) return room.id;
    try {
      final row = await _db
          .from('ruangan')
          .select('id_ruangan')
          .eq('id_cabang', branchId)
          .eq('nama_ruangan', room.name)
          .limit(1)
          .maybeSingle();
      final val = row?['id_ruangan'];
      if (val is num) return val.toInt();
    } catch (_) {}
    return null;
  }

  Future<List<EventPackage>> loadPackages(int branchId) async {
    try {
      final rows = await _db
          .from('paket_reservasi')
          .select('id_paket, nama_paket, harga_per_pax')
          .or('id_cabang.eq.$branchId,id_cabang.is.null');

      if (rows.isNotEmpty) {
        return rows
            .map<EventPackage>(
              (r) => EventPackage(
            r['nama_paket'] as String,
            ((r['harga_per_pax'] as num?) ?? 0).toInt(),
            id: (r['id_paket'] as num?)?.toInt(),
          ),
        )
            .toList();
      }
    } catch (_) {}
    return fallbackPackages;
  }

  Future<String> nextReservationCode({String prefix = 'RSV-'}) async {
    try {
      final lastRow = await _db
          .from('reservasi')
          .select('id_reservasi')
          .order('id_reservasi', ascending: false)
          .limit(1)
          .maybeSingle();

      final lastId = lastRow?['id_reservasi'];
      final nextNumber = (lastId is num ? lastId.toInt() : 0) + 1;
      return '$prefix${nextNumber.toString().padLeft(3, '0')}';
    } catch (_) {
      return '$prefix${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    }
  }

  Future<int> _resolveUserId() async {
    if (SupabaseService.activeUserId != null) {
      return SupabaseService.activeUserId!;
    }

    if (cartController.customerName.isNotEmpty) {
      try {
        final row = await _db
            .from('users')
            .select('id_user')
            .ilike('nama', cartController.customerName)
            .maybeSingle();
        final val = row?['id_user'];
        if (val is num) {
          SupabaseService.activeUserId = val.toInt();
          return val.toInt();
        }
      } catch (_) {}
    }

    try {
      final email = _db.auth.currentUser?.email;
      if (email != null && email.isNotEmpty) {
        final byEmail = await _db
            .from('users')
            .select('id_user')
            .eq('email', email)
            .maybeSingle();
        final val = byEmail?['id_user'];
        if (val is num) {
          SupabaseService.activeUserId = val.toInt();
          return val.toInt();
        }
      }
    } catch (_) {}

    try {
      final firstUser = await _db
          .from('users')
          .select('id_user')
          .order('id_user', ascending: true)
          .limit(1)
          .maybeSingle();
        final val = firstUser?['id_user'];
        if (val is num) return val.toInt();
    } catch (_) {}

    return 1;
  }

  String _formatIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  String _formatTimeDb(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')}:00';

  Future<int?> insertRegularReservation({
    required String code,
    required int branchId,
    required DateTime date,
    required TimeOfDay time,
    required int guests,
    required String area,
  }) async {
    try {
      final int userId = await _resolveUserId();
      final int? tableId = regularSlotStore.tableIdFor(branchId, area);
      final inserted = await _db
          .from('reservasi')
          .insert({
        'kode_reservasi': code,
        'id_user': userId,
        'id_cabang': branchId,
        'id_meja': tableId,
        'jenis_reservasi': 'Regular',
        'area_pilihan': area,
        'tanggal_reservasi': _formatIsoDate(date),
        'waktu': _formatTimeDb(time),
        'jumlah_tamu': guests,
        'total_estimasi': 0,
        'status_reservasi': 'Reservasi Aktif',
      })
          .select('id_reservasi')
          .maybeSingle();
      final idVal = inserted?['id_reservasi'];
      return idVal is num ? idVal.toInt() : null;
    } catch (_) {
      return null;
    }
  }

  Future<int?> insertEventReservation({
    required String code,
    required int branchId,
    required DateTime date,
    required TimeOfDay time,
    required String eventType,
    required EventRoom room,
    required EventPackage pkg,
    required int portions,
    required String notes,
    required int totalEstimate,
  }) async {
    try {
      final int userId = await _resolveUserId();
      final int? resolvedRoomId = await _resolveRoomId(branchId, room);
      final inserted = await _db
          .from('reservasi')
          .insert({
        'kode_reservasi': code,
        'id_user': userId,
        'id_cabang': branchId,
        'id_ruangan': resolvedRoomId,
        'id_paket': pkg.id,
        'jenis_reservasi': 'Private',
        'jenis_acara': eventType,
        'tanggal_reservasi': _formatIsoDate(date),
        'waktu': _formatTimeDb(time),
        'jumlah_tamu': portions,
        'jumlah_porsi': portions,
        'catatan_khusus': notes.isEmpty ? null : notes,
        'total_estimasi': totalEstimate,
        'status_reservasi': 'Menunggu DP',
      })
          .select('id_reservasi')
          .maybeSingle();
      final idVal = inserted?['id_reservasi'];
      return idVal is num ? idVal.toInt() : null;
    } catch (_) {
      return null;
    }
  }

  Future<int?> insertDpPayment({
    required int reservationId,
    required String paymentMethod,
    required int dpAmount,
    required DateTime deadline,
  }) async {
    try {
      final ts = DateTime.now().millisecondsSinceEpoch.toString();
      final payCode = 'PAY-${ts.substring(ts.length - 6)}';
      final inserted = await _db
          .from('pembayaran')
          .insert({
        'id_reservasi': reservationId,
        'kode_pembayaran': payCode,
        'jenis_pembayaran': paymentMethod,
        'kategori_tagihan': 'DP_50',
        'jumlah_pembayaran': dpAmount,
        'batas_waktu_bayar': deadline.toUtc().toIso8601String(),
        'status_pembayaran': 'Pending',
      })
          .select('id_pembayaran')
          .maybeSingle();
      final idVal = inserted?['id_pembayaran'];
      return idVal is num ? idVal.toInt() : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> cancelExpiredDpPayment({
    required int reservationId,
    int? paymentId,
  }) async {
    try {
      if (paymentId != null) {
        await _db
            .from('pembayaran')
            .update({'status_pembayaran': 'Gagal'})
            .eq('id_pembayaran', paymentId);
      } else {
        await _db
            .from('pembayaran')
            .update({'status_pembayaran': 'Gagal'})
            .eq('id_reservasi', reservationId)
            .eq('kategori_tagihan', 'DP_50');
      }

      await _db
          .from('reservasi')
          .update({'status_reservasi': 'Dibatalkan'})
          .eq('id_reservasi', reservationId);
    } catch (_) {}
  }

  Future<void> markDpPaid({
    required int reservationId,
    int? paymentId,
  }) async {
    try {
      if (paymentId != null) {
        await _db
            .from('pembayaran')
            .update({'status_pembayaran': 'Berhasil'})
            .eq('id_pembayaran', paymentId);
      } else {
        await _db
            .from('pembayaran')
            .update({'status_pembayaran': 'Berhasil'})
            .eq('id_reservasi', reservationId)
            .eq('kategori_tagihan', 'DP_50');
      }

      await _db
          .from('reservasi')
          .update({'status_reservasi': 'Reservasi Aktif'})
          .eq('id_reservasi', reservationId);
    } catch (_) {}
  }
}

class ReservasiView extends StatefulWidget {
  const ReservasiView({super.key});

  @override
  State<ReservasiView> createState() => _ReservasiViewState();
}

class _ReservasiViewState extends State<ReservasiView> {
  static const Color primaryColor = Color(0xFF19352B);
  static const Color textColor = Color(0xFF26352C);
  static const Color mutedColor = Color(0xFF78847B);
  static const Color borderColor = Color(0xFFD8E0DA);

  final _ReservationDataService _dbService = _ReservationDataService();

  bool isBookingEvent = false;

  static const int _minGuests = 2;
  static const int _maxGuests = 10;
  static const int _guestStep = 2; // jumlah tamu regular harus genap

  List<BranchOption> _branchOptions =
  List.of(_ReservationDataService.fallbackBranches);
  List<String> get _locations => _branchOptions.map((b) => b.name).toList();

  final List<String> _tableAreas = [
    'Indoor (Non-Smoking)',
    'Outdoor',
    'Indoor (Smoking)',
  ];

  String? _selectedLocation;
  DateTime? _selectedDate;
  TimeOfDay? _selectedTime;
  int _guestCount = _minGuests;
  String? _selectedArea;

  int _branchIdForName(String? name) {
    if (name == null) return _branchOptions.first.id;
    for (final b in _branchOptions) {
      if (b.name == name) return b.id;
    }
    return _branchOptions.first.id;
  }

  int? get _slotRemaining {
    final loc = _selectedLocation;
    final date = _selectedDate;
    final time = _selectedTime;
    final area = _selectedArea;
    if (loc == null || date == null || time == null || area == null) {
      return null;
    }
    return regularSlotStore.remaining(
      _branchIdForName(loc),
      date,
      time,
      area,
    );
  }

  int get _guestLimit {
    final left = _slotRemaining;
    if (left == null) return _maxGuests;
    final evenLeft = left - (left % _guestStep);
    return evenLeft < _maxGuests ? evenLeft : _maxGuests;
  }

  // ---------- Booking Event (Private) ----------
  static const int _eventMinGuests = 30;
  static const int _eventMaxGuests = 100;
  static const int _eventPortionStep = 5;
  static const int _eventMinLeadDays = 3;

  final List<String> _eventTypes = [
    'Ulang Tahun',
    'Sangjit',
    'Tea Pai',
    'Pertemuan / Meeting',
    'Lainnya',
  ];

  List<EventRoom> _eventRooms = List.of(_ReservationDataService.fallbackRooms);
  List<EventPackage> _eventPackages =
  List.of(_ReservationDataService.fallbackPackages);

  String? _eventLocation;
  DateTime? _eventDate;
  TimeOfDay? _eventTime;
  String? _eventType;
  EventRoom? _eventRoom;
  EventPackage? _eventPackage;
  int _eventPortions = _eventMinGuests;
  String _selectedEventPaymentMethod = 'QRIS';
  final TextEditingController _eventNoteController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadInitialMasterData();
  }

  @override
  void dispose() {
    _eventNoteController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialMasterData() async {
    final branches = await _dbService.loadBranches();
    await _dbService.syncRegularTablesAndSlots();
    if (!mounted) return;
    setState(() {
      _branchOptions = branches;
    });
    final defaultBranchId = branches.first.id;
    await _refreshEventMasterForBranch(defaultBranchId);
  }

  Future<void> _refreshEventMasterForBranch(int branchId) async {
    final rooms = await _dbService.loadRooms(branchId);
    final packages = await _dbService.loadPackages(branchId);
    if (!mounted) return;
    setState(() {
      _eventRooms = rooms;
      _eventPackages = packages;
      if (_eventRoom != null &&
          !rooms.any((r) => r.name == _eventRoom!.name)) {
        _eventRoom = null;
      }
      if (_eventPackage != null &&
          !packages.any((p) => p.name == _eventPackage!.name)) {
        _eventPackage = null;
      }
    });
  }

  int get _eventPortionMin => _eventRoom?.minCap ?? _eventMinGuests;
  int get _eventPortionMax => _eventRoom?.maxCap ?? _eventMaxGuests;
  bool get _eventPortionActive => _eventRoom != null && _eventPackage != null;
  int get _eventTotal => (_eventPackage?.pricePerPax ?? 0) * _eventPortions;
  int get _eventDp => _eventTotal ~/ 2;

  void _selectEventRoom(EventRoom room) {
    setState(() {
      _eventRoom = room;
      if (_eventPortions < room.minCap) _eventPortions = room.minCap;
      if (_eventPortions > room.maxCap) _eventPortions = room.maxCap;
    });
  }

  void _changeEventPortions(int delta) {
    setState(() {
      var next = _eventPortions + delta;
      if (next < _eventPortionMin) next = _eventPortionMin;
      if (next > _eventPortionMax) next = _eventPortionMax;
      _eventPortions = next;
    });
  }

  Future<void> _pickEventDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: _eventMinLeadDays));
    final current = _eventDate;
    final picked = await showDatePicker(
      context: context,
      initialDate:
      (current != null && !current.isBefore(first)) ? current : first,
      firstDate: first,
      lastDate: first.add(const Duration(days: 180)),
    );
    if (picked != null) {
      setState(() => _eventDate = picked);
    }
  }

  Future<void> _pickEventTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _eventTime ?? const TimeOfDay(hour: 12, minute: 0),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;

    final minutes = picked.hour * 60 + picked.minute;
    if (minutes < (9 * 60) || minutes > (22 * 60)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
                'Restoran beroperasional pukul 09.00 - 22.00 WIB. Silakan pilih waktu di dalam jam operasional.'),
          ),
        );
      return;
    }
    setState(() => _eventTime = picked);
  }

  void _resetEventForm() {
    setState(() {
      _eventLocation = null;
      _eventDate = null;
      _eventTime = null;
      _eventType = null;
      _eventRoom = null;
      _eventPackage = null;
      _eventPortions = _eventMinGuests;
      _selectedEventPaymentMethod = 'QRIS';
      _eventNoteController.clear();
    });
  }

  Future<void> _confirmEvent() async {
    FocusScope.of(context).unfocus();

    final missing = <String>[];
    if (_eventLocation == null) missing.add('lokasi');
    if (_eventDate == null) missing.add('tanggal');
    if (_eventTime == null) missing.add('waktu');
    if (_eventType == null) missing.add('jenis acara');
    if (_eventRoom == null) missing.add('ruangan');
    if (_eventPackage == null) missing.add('paket makanan');

    if (missing.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Lengkapi dulu: ${missing.join(', ')}')),
        );
      return;
    }

    final code = await _dbService.nextReservationCode(prefix: 'RSV-');
    if (!mounted) return;

    final note = _eventNoteController.text.trim();
    final totalEstimate = _eventTotal;
    final dpAmount = _eventDp;
    final location = _eventLocation!;
    final branchId = _branchIdForName(location);
    final rawDate = _eventDate!;
    final rawTime = _eventTime!;
    final dateText = _formatDate(rawDate);
    final timeText = _formatTime(rawTime);
    final eventType = _eventType!;
    final roomObj = _eventRoom!;
    final roomName = roomObj.name;
    final packageObj = _eventPackage!;
    final packageName = packageObj.name;
    final portions = _eventPortions;
    final paymentMethod = _selectedEventPaymentMethod;

    final reservationId = await _dbService.insertEventReservation(
      code: code,
      branchId: branchId,
      date: rawDate,
      time: rawTime,
      eventType: eventType,
      room: roomObj,
      pkg: packageObj,
      portions: portions,
      notes: note,
      totalEstimate: totalEstimate,
    );

    final payDeadline = DateTime.now().add(const Duration(minutes: 15));

    int? paymentId;
    if (reservationId != null) {
      paymentId = await _dbService.insertDpPayment(
        reservationId: reservationId,
        paymentMethod: paymentMethod,
        dpAmount: dpAmount,
        deadline: payDeadline,
      );
    }

    if (!mounted) return;

    bool isDpPaid = false;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final statusText =
            isDpPaid ? 'DP Terbayar' : 'Menunggu pembayaran';

            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Icon(
                      isDpPaid
                          ? Icons.check_circle_rounded
                          : Icons.hourglass_top_rounded,
                      size: 44,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Center(
                    child: Text(
                      'Detail Reservasi Event',
                      style: TextStyle(
                        fontFamily: 'Times New Roman',
                        fontSize: 22,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      'Kode: $code',
                      style: const TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7ECE8),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        statusText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: primaryColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Divider(color: borderColor),
                  _ticketRow('Status', statusText),
                  _ticketRow('Metode pembayaran', paymentMethod),
                  _ticketRow('Lokasi', location),
                  _ticketRow('Tanggal', dateText),
                  _ticketRow('Waktu', timeText),
                  _ticketRow('Jenis acara', eventType),
                  _ticketRow('Ruangan', roomName),
                  _ticketRow('Paket', packageName),
                  _ticketRow('Jumlah porsi', '$portions porsi'),
                  if (note.isNotEmpty) _ticketRow('Catatan', note),
                  const Divider(color: borderColor),
                  _ticketRow('Total estimasi', rupiah(totalEstimate)),
                  _ticketRow('DP 50%', rupiah(dpAmount)),
                  if (isDpPaid) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE7ECE8),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Payment pelunasan dilakukan maksimal H-1 acara.',
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.45,
                          color: textColor,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      onPressed: () async {
                        if (!isDpPaid) {
                          final paid = await Navigator.push<bool>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => _EventDpPaymentPage(
                                code: code,
                                paymentMethod: paymentMethod,
                                location: location,
                                eventType: eventType,
                                roomName: roomName,
                                packageName: packageName,
                                portions: portions,
                                totalEstimate: totalEstimate,
                                dpAmount: dpAmount,
                                reservationId: reservationId,
                                paymentId: paymentId,
                                payDeadline: payDeadline,
                              ),
                            ),
                          );
                          if (paid == true) {
                            if (reservationId != null) {
                              await _dbService.markDpPaid(
                                reservationId: reservationId,
                                paymentId: paymentId,
                              );
                            }
                            setSheetState(() => isDpPaid = true);
                          }
                        } else {
                          Navigator.pop(sheetContext);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: Text(isDpPaid ? 'Selesai' : 'Bayar DP'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).then((_) {
      if (mounted) _resetEventForm();
    });
  }

  String _formatDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
          '${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')} WIB';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime ?? const TimeOfDay(hour: 12, minute: 0),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;

    final minutes = picked.hour * 60 + picked.minute;
    if (minutes < (9 * 60) || minutes > (22 * 60)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
                'Restoran beroperasional pukul 09.00 - 22.00 WIB. Silakan pilih waktu di dalam jam operasional.'),
          ),
        );
      return;
    }
    setState(() => _selectedTime = picked);
  }

  Future<void> _confirmRegular() async {
    final missing = <String>[];
    if (_selectedLocation == null) missing.add('lokasi');
    if (_selectedDate == null) missing.add('tanggal');
    if (_selectedTime == null) missing.add('waktu');
    if (_selectedArea == null) missing.add('area meja');

    if (missing.isNotEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Lengkapi dulu: ${missing.join(', ')}')),
        );
      return;
    }

    final loc = _selectedLocation!;
    final branchId = _branchIdForName(loc);
    final date = _selectedDate!;
    final time = _selectedTime!;
    final area = _selectedArea!;
    final guests = _guestCount;

    final left = _slotRemaining ?? 0;
    if (guests > left) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(left == 0
                ? 'Slot ini sudah penuh. Pilih jam, tanggal, atau area lain.'
                : 'Sisa kapasitas slot ini hanya $left orang.'),
          ),
        );
      return;
    }

    regularSlotStore.book(branchId, date, time, area, guests);
    setState(() {});

    final code = await _dbService.nextReservationCode(prefix: 'RSV-');
    if (!mounted) return;

    await _dbService.insertRegularReservation(
      code: code,
      branchId: branchId,
      date: date,
      time: time,
      guests: guests,
      area: area,
    );

    if (!mounted) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(
                child: Icon(Icons.check_circle, size: 48, color: primaryColor),
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'Tiket Reservasi',
                  style: TextStyle(
                    fontFamily: 'Times New Roman',
                    fontSize: 22,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Text(
                  'Kode: $code',
                  style: const TextStyle(fontSize: 12, color: mutedColor),
                ),
              ),
              const SizedBox(height: 18),
              const Divider(color: borderColor),
              _ticketRow('Lokasi', loc),
              _ticketRow('Tanggal', _formatDate(date)),
              _ticketRow('Waktu', _formatTime(time)),
              _ticketRow('Jumlah tamu', '$guests Orang'),
              _ticketRow('Area meja', area),
              const Divider(color: borderColor),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7ECE8),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Ketentuan Kedatangan: Pelanggan wajib terkonfirmasi hadir paling lambat 15 menit sebelum jam reservasi. Apabila belum terkonfirmasi H-15 menit dari jam reservasi, sistem akan membatalkan reservasi secara otomatis dan mengembalikan slot meja.',
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.45,
                    color: textColor,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  child: const Text('Selesai'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _ticketRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: mutedColor)),
          const SizedBox(width: 16),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _counterButton(IconData icon, VoidCallback? onTap) {
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 39,
        height: 39,
        decoration: BoxDecoration(
          color: enabled ? const Color(0xFFE7ECE8) : const Color(0xFFF0F2F0),
          shape: BoxShape.circle,
        ),
        child: Icon(
          icon,
          size: 19,
          color: enabled ? const Color(0xFF344A3D) : const Color(0xFFBBC3BD),
        ),
      ),
    );
  }

  Widget _buildDropdownField({
    required String hint,
    required String? value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return _buildField(
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: value,
          hint: Text(
            hint,
            style: const TextStyle(fontSize: 11, color: mutedColor),
          ),
          icon: const Icon(Icons.keyboard_arrow_down,
              size: 20, color: mutedColor),
          style: const TextStyle(fontSize: 11, color: textColor),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildPaymentOptionTile({
    required String title,
    required String subtitle,
  }) {
    final bool isSelected = _selectedEventPaymentMethod == title;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => setState(() => _selectedEventPaymentMethod = title),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFE7ECE8) : Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isSelected ? primaryColor : borderColor,
              width: isSelected ? 1.2 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 10,
                        color: mutedColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                isSelected
                    ? Icons.check_circle
                    : Icons.radio_button_unchecked,
                color: isSelected ? primaryColor : mutedColor,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        children: [
          const Text(
            'Reservasi Restoran',
            style: TextStyle(
              fontFamily: 'Times New Roman',
              fontSize: 25,
              color: textColor,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Halo, Pelanggan!',
            style: TextStyle(fontSize: 12, color: mutedColor),
          ),
          const Text(
            'Pilih jenis reservasi dan jadwal kedatangan Anda.',
            style: TextStyle(fontSize: 12, color: mutedColor),
          ),
          const SizedBox(height: 23),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: const Color(0xFFE7ECE8),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: [
                _buildTab('Regular (2-10 Org)', false),
                _buildTab('Booking Event', true),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: isBookingEvent ? _buildBookingEvent() : _buildRegular(),
          ),
          const SizedBox(height: 14),
          if (isBookingEvent) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Tipe Pembayaran DP',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildPaymentOptionTile(
                    title: 'QRIS',
                    subtitle: 'Scan kode QR dari e-wallet atau m-banking',
                  ),
                  _buildPaymentOptionTile(
                    title: 'Transfer Bank',
                    subtitle: 'Transfer ke virtual account bank pilihan',
                  ),
                  _buildPaymentOptionTile(
                    title: 'Kartu Kredit',
                    subtitle: 'Visa atau Mastercard',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 16,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFE7ECE8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Total Estimasi Biaya:',
                        style: TextStyle(fontSize: 10, color: textColor),
                      ),
                      Text(
                        rupiah(_eventTotal),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'DP 50%:',
                        style: TextStyle(fontSize: 10, color: textColor),
                      ),
                      Text(
                        rupiah(_eventDp),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
          ],
          GestureDetector(
            onTap: isBookingEvent ? _confirmEvent : _confirmRegular,
            child: Container(
              height: 48,
              decoration: BoxDecoration(
                color: primaryColor,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    isBookingEvent
                        ? 'Ajukan Reservasi'
                        : 'Konfirmasi & Cetak Tiket',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 9),
                  const Icon(
                    Icons.arrow_forward,
                    size: 19,
                    color: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(String label, bool eventTab) {
    final selected = isBookingEvent == eventTab;

    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            isBookingEvent = eventTab;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            color: selected ? primaryColor : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : mutedColor,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRegular() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Jadwal Reservasi',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 11),
        _buildDropdownField(
          hint: 'Pilih Lokasi',
          value: _selectedLocation,
          items: _locations,
          onChanged: (v) => setState(() => _selectedLocation = v),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _pickDate,
                child: _buildField(
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 16, color: mutedColor),
                      const SizedBox(width: 6),
                      Text(
                        _selectedDate == null
                            ? 'Pilih tanggal'
                            : _formatDate(_selectedDate!),
                        style: TextStyle(
                          fontSize: 10,
                          color:
                          _selectedDate == null ? mutedColor : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _pickTime,
                child: _buildField(
                  child: Row(
                    children: [
                      const Icon(Icons.access_time,
                          size: 16, color: mutedColor),
                      const SizedBox(width: 6),
                      Text(
                        _selectedTime == null
                            ? 'Pilih waktu'
                            : _formatTime(_selectedTime!),
                        style: TextStyle(
                          fontSize: 10,
                          color:
                          _selectedTime == null ? mutedColor : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 25),
        const Text(
          'Jumlah tamu',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _counterButton(
              Icons.remove,
              _guestCount - _guestStep >= _minGuests
                  ? () => setState(() => _guestCount -= _guestStep)
                  : null,
            ),
            Text(
              '$_guestCount Orang',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
            _counterButton(
              Icons.add,
              _guestCount + _guestStep <= _guestLimit
                  ? () => setState(() => _guestCount += _guestStep)
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        _buildSlotInfo(),
        const SizedBox(height: 17),
        const Text(
          'Pilih Area Meja',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 10),
        _buildDropdownField(
          hint: 'Pilih area meja',
          value: _selectedArea,
          items: _tableAreas,
          onChanged: (v) => setState(() => _selectedArea = v),
        ),
      ],
    );
  }

  Widget _buildBookingEvent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Jadwal Reservasi',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 11),
        _buildDropdownField(
          hint: 'Pilih Lokasi',
          value: _eventLocation,
          items: _locations,
          onChanged: (v) {
            setState(() => _eventLocation = v);
            if (v != null) {
              _refreshEventMasterForBranch(_branchIdForName(v));
            }
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _pickEventDate,
                child: _buildField(
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today_outlined,
                          size: 16, color: mutedColor),
                      const SizedBox(width: 6),
                      Text(
                        _eventDate == null
                            ? 'Pilih tanggal'
                            : _formatDate(_eventDate!),
                        style: TextStyle(
                          fontSize: 10,
                          color: _eventDate == null ? mutedColor : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _pickEventTime,
                child: _buildField(
                  child: Row(
                    children: [
                      const Icon(Icons.access_time,
                          size: 16, color: mutedColor),
                      const SizedBox(width: 6),
                      Text(
                        _eventTime == null
                            ? 'Pilih waktu'
                            : _formatTime(_eventTime!),
                        style: TextStyle(
                          fontSize: 10,
                          color: _eventTime == null ? mutedColor : textColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'Pemesanan event minimal 3 hari sebelum acara.',
          style: TextStyle(fontSize: 9, color: mutedColor),
        ),
        const SizedBox(height: 14),
        const Divider(color: borderColor),
        const SizedBox(height: 20),
        const Text(
          '1. Pilih Jenis Acara',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 16),
        _buildDropdownField(
          hint: 'Pilih Jenis Acara',
          value: _eventType,
          items: _eventTypes,
          onChanged: (v) => setState(() => _eventType = v),
        ),
        const SizedBox(height: 27),
        const Text(
          '2. Pilih Ruangan & Estimasi Kapasitas',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 16),
        _buildDropdownField(
          hint: 'Pilih Ruangan Event',
          value: _eventRoom?.label,
          items: _eventRooms.map((r) => r.label).toList(),
          onChanged: (v) {
            if (v == null) return;
            _selectEventRoom(_eventRooms.firstWhere((r) => r.label == v));
          },
        ),
        const SizedBox(height: 27),
        const Text(
          '3. Pilih Paket Makanan (Per Pax)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 16),
        _buildDropdownField(
          hint: 'Pilih Paket Pax Makanan',
          value: _eventPackage?.label,
          items: _eventPackages.map((p) => p.label).toList(),
          onChanged: (v) {
            if (v == null) return;
            setState(() {
              _eventPackage = _eventPackages.firstWhere((p) => p.label == v);
            });
          },
        ),
        const SizedBox(height: 27),
        const Text(
          '4. Jumlah Porsi',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _counterButton(
              Icons.remove,
              _eventPortionActive && _eventPortions > _eventPortionMin
                  ? () => _changeEventPortions(-_eventPortionStep)
                  : null,
            ),
            Text(
              '$_eventPortions porsi',
              style: TextStyle(
                fontSize: 14,
                fontWeight:
                _eventPortionActive ? FontWeight.w600 : FontWeight.normal,
                color: _eventPortionActive ? textColor : mutedColor,
              ),
            ),
            _counterButton(
              Icons.add,
              _eventPortionActive && _eventPortions < _eventPortionMax
                  ? () => _changeEventPortions(_eventPortionStep)
                  : null,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Minimum $_eventPortionMin · Maks. $_eventPortionMax porsi '
              '(kelipatan $_eventPortionStep)\n'
              'Pilih ruangan dan paket terlebih dahulu untuk mengaktifkan '
              'penyesuaian porsi.',
          style: const TextStyle(
            fontSize: 9,
            height: 1.45,
            color: mutedColor,
          ),
        ),
        const SizedBox(height: 27),
        const Text(
          '5. Catatan Khusus (Opsional)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _eventNoteController,
          maxLines: 3,
          style: const TextStyle(fontSize: 11, color: textColor),
          decoration: InputDecoration(
            hintText: 'Contoh: dekorasi ulang tahun, kue, alergi makanan',
            hintStyle: const TextStyle(fontSize: 11, color: mutedColor),
            contentPadding: const EdgeInsets.all(12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: primaryColor),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'Ketentuan: DP 50% dibayar maksimal 24 jam setelah reservasi '
              'disetujui restoran. Pelunasan paling lambat H-1 acara.',
          style: TextStyle(fontSize: 9, height: 1.45, color: mutedColor),
        ),
      ],
    );
  }

  Widget _buildSlotInfo() {
    final left = _slotRemaining;
    final area = _selectedArea;

    if (left == null || area == null) {
      return const Text(
        'Pilih lokasi, tanggal, waktu, dan area meja untuk melihat sisa slot.',
        style: TextStyle(fontSize: 9, height: 1.45, color: mutedColor),
      );
    }

    final total = regularSlotStore.capacityOf(
      area,
      branchId: _branchIdForName(_selectedLocation),
    );
    final tooMany = _guestCount > left;
    final full = left == 0;
    final color = (full || tooMany) ? Colors.red.shade700 : primaryColor;

    final text = full
        ? 'Slot penuh untuk area ini. Pilih jam, tanggal, atau area lain.'
        : tooMany
        ? 'Sisa slot hanya $left orang. Kurangi jumlah tamu atau pilih slot lain.'
        : 'Sisa slot: $left dari $total orang (jam ${_selectedTime!.hour.toString().padLeft(2, '0')}.00).';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFE7ECE8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.event_seat_outlined, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildField({required Widget child}) {
    return Container(
      width: double.infinity,
      height: 43,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.centerLeft,
      child: child,
    );
  }
}

// ==========================================
// HALAMAN SIMULASI PEMBAYARAN DP EVENT
// ==========================================

class _EventDpPaymentPage extends StatefulWidget {
  final String code;
  final String paymentMethod;
  final String location;
  final String eventType;
  final String roomName;
  final String packageName;
  final int portions;
  final int totalEstimate;
  final int dpAmount;
  final int? reservationId;
  final int? paymentId;
  final DateTime payDeadline;

  const _EventDpPaymentPage({
    required this.code,
    required this.paymentMethod,
    required this.location,
    required this.eventType,
    required this.roomName,
    required this.packageName,
    required this.portions,
    required this.totalEstimate,
    required this.dpAmount,
    this.reservationId,
    this.paymentId,
    required this.payDeadline,
  });

  @override
  State<_EventDpPaymentPage> createState() => _EventDpPaymentPageState();
}

class _EventDpPaymentPageState extends State<_EventDpPaymentPage> {
  static const Color primaryColor = Color(0xFF19352B);
  static const Color textColor = Color(0xFF26352C);
  static const Color mutedColor = Color(0xFF78847B);
  static const Color borderColor = Color(0xFFD8E0DA);
  static const Color activeTileBg = Color(0xFFE7ECE8);

  String _selectedBank = 'BCA Virtual Account';
  bool _isProcessing = false;
  late Duration _timeLeft;
  Timer? _timer;
  bool _isExpired = false;

  final Map<String, String> _bankVaMap = const {
    'BCA Virtual Account': '88081 0812 3456 7890',
    'Mandiri Virtual Account': '88908 0812 3456 7890',
    'BNI Virtual Account': '88100 0812 3456 7890',
  };

  @override
  void initState() {
    super.initState();
    _calcTimeLeft();
    _startTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _calcTimeLeft() {
    final diff = widget.payDeadline.difference(DateTime.now());
    if (diff.isNegative) {
      _timeLeft = Duration.zero;
      _isExpired = true;
    } else {
      _timeLeft = diff;
    }
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      final diff = widget.payDeadline.difference(DateTime.now());
      if (diff.isNegative || diff.inSeconds <= 0) {
        t.cancel();
        setState(() {
          _timeLeft = Duration.zero;
          _isExpired = true;
        });
        _handleExpire();
      } else {
        setState(() {
          _timeLeft = diff;
        });
      }
    });
  }

  Future<void> _handleExpire() async {
    if (widget.reservationId != null) {
      await _ReservationDataService().cancelExpiredDpPayment(
        reservationId: widget.reservationId!,
        paymentId: widget.paymentId,
      );
    }
  }

  String get _formattedTimer {
    final m = _timeLeft.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _timeLeft.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _handlePay() async {
    if (_isExpired) return;
    setState(() => _isProcessing = true);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() => _isProcessing = false);
    Navigator.pop(context, true);
  }

  Widget _buildTimerBanner() {
    // QRIS: timer ditampilkan di bawah kode QR (sama seperti pembayaran pickup).
    if (!_isExpired && widget.paymentMethod == 'QRIS') {
      return const SizedBox.shrink();
    }
    if (_isExpired) {
      return Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Waktu Pembayaran DP Telah Habis. Transaksi & Reservasi Event ini Dibatalkan.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Colors.red.shade700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFFE7ECE8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Row(
            children: [
              Icon(Icons.timer_outlined, color: primaryColor, size: 20),
              SizedBox(width: 8),
              Text(
                'Sisa Waktu Pembayaran DP:',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              _formattedTimer,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQrisCard() {
    return SectionCard(
      title: 'Pembayaran ${widget.paymentMethod}',
      child: Center(
        child: Column(
          children: [
            Container(
              width: 200,
              height: 200,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(color: kBorder),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SizedBox(
                width: 160,
                height: 160,
                child: CustomPaint(
                  painter: _QrPatternPainter(
                    seedData:
                    '${widget.code}|${widget.paymentMethod}|${widget.dpAmount}',
                    color: kGreen,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Kode: ${widget.code}',
              style: const TextStyle(fontSize: 10, color: kMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              rupiah(widget.dpAmount),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: kGreen,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Status pembayaran: Menunggu',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: kMuted,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Bayar dalam',
              style: TextStyle(fontSize: 11, color: kMuted),
            ),
            Text(
              _formattedTimer,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _isExpired ? Colors.red : kGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMethodSimulation() {
    if (widget.paymentMethod == 'QRIS') {
      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            SizedBox(
              width: 170,
              height: 170,
              child: CustomPaint(
                painter: _QrPatternPainter(
                  seedData:
                  '${widget.code}|${widget.paymentMethod}|${widget.dpAmount}',
                  color: textColor,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Kode: ${widget.code}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              rupiah(widget.dpAmount),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Status pembayaran: Menunggu',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: mutedColor,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Bayar dalam',
              style: TextStyle(fontSize: 11, color: mutedColor),
            ),
            Text(
              _formattedTimer,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: _isExpired ? Colors.red : primaryColor,
              ),
            ),
          ],
        ),
      );
    }

    if (widget.paymentMethod == 'Transfer Bank') {
      final vaNumber = _bankVaMap[_selectedBank] ?? '88081 0812 3456 7890';
      return Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 8),
            DropdownButtonHideUnderline(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor),
                ),
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: _selectedBank,
                  style: const TextStyle(fontSize: 12, color: textColor),
                  items: _bankVaMap.keys
                      .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedBank = v);
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Nomor Virtual Account',
              style: TextStyle(fontSize: 10, color: mutedColor),
            ),
            const SizedBox(height: 4),
            Text(
              vaNumber,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: primaryColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Nominal DP 50%: ${rupiah(widget.dpAmount)}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'VISA · MASTERCARD',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: primaryColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F6F4),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '4532 •••• •••• 8821',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'EXP 09/29',
                      style: TextStyle(fontSize: 10, color: mutedColor),
                    ),
                    Text(
                      'DP: ${rupiah(widget.dpAmount)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: primaryColor,
                      ),
                    ),
                  ],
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
    final subtitleText = switch (widget.paymentMethod) {
      'Transfer Bank' => 'Transfer ke virtual account bank pilihan',
      'Kartu Kredit' => 'Visa atau Mastercard',
      _ => 'Scan kode QR dari e-wallet atau m-banking',
    };

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9F8),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: CircleAvatar(
            backgroundColor: const Color(0xFFF0F3F1),
            child: IconButton(
              icon: const Icon(Icons.arrow_back, color: textColor, size: 18),
              onPressed: () => Navigator.pop(context, false),
            ),
          ),
        ),
        titleSpacing: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Pembayaran',
              style: TextStyle(
                fontFamily: 'Times New Roman',
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildTimerBanner(),
                if (widget.paymentMethod == 'QRIS')
                  _buildQrisCard()
                else
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Tipe Pembayaran Terpilih',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: activeTileBg,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: primaryColor, width: 1.2),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          widget.paymentMethod,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: textColor,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          subtitleText,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: mutedColor,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.check_circle,
                                    color: primaryColor,
                                    size: 22,
                                  ),
                                ],
                              ),
                              _buildMethodSimulation(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ringkasan Reservasi Event',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _summaryRow('Lokasi', widget.location),
                      _summaryRow(
                        'Acara & Ruangan',
                        '${widget.eventType} · ${widget.roomName}',
                      ),
                      _summaryRow(
                        'Paket & Porsi',
                        '${widget.packageName} (${widget.portions} porsi)',
                      ),
                      const Divider(color: borderColor),
                      _summaryRow('Total Estimasi', rupiah(widget.totalEstimate)),
                      _summaryRow(
                        'DP 50%',
                        rupiah(widget.dpAmount),
                        isBold: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Total Bayar DP',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: textColor,
                            ),
                          ),
                          Text(
                            '${widget.paymentMethod} · DP 50%',
                            style: const TextStyle(
                              fontSize: 11,
                              color: mutedColor,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        rupiah(widget.dpAmount),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isProcessing ? null : _handlePay,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                      child: _isProcessing
                          ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                          : const Text(
                        'Bayar',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: mutedColor),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w600,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QrPatternPainter extends CustomPainter {
  final String seedData;
  final Color color;

  _QrPatternPainter({required this.seedData, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const int grid = 21;
    final double cell = size.width / grid;
    final Paint paint = Paint()..color = color;

    void drawFinder(int gx, int gy) {
      canvas.drawRect(
        Rect.fromLTWH(gx * cell, gy * cell, 7 * cell, 7 * cell),
        paint,
      );
      canvas.drawRect(
        Rect.fromLTWH((gx + 1) * cell, (gy + 1) * cell, 5 * cell, 5 * cell),
        Paint()..color = Colors.white,
      );
      canvas.drawRect(
        Rect.fromLTWH((gx + 2) * cell, (gy + 2) * cell, 3 * cell, 3 * cell),
        paint,
      );
    }

    drawFinder(0, 0);
    drawFinder(grid - 7, 0);
    drawFinder(0, grid - 7);

    int hash =
    seedData.codeUnits.fold(17, (acc, c) => (acc * 31 + c) & 0x7fffffff);
    for (int y = 0; y < grid; y++) {
      for (int x = 0; x < grid; x++) {
        final bool inTopLeft = x < 8 && y < 8;
        final bool inTopRight = x >= grid - 8 && y < 8;
        final bool inBottomLeft = x < 8 && y >= grid - 8;
        if (inTopLeft || inTopRight || inBottomLeft) continue;

        hash = (hash * 1103515245 + 12345) & 0x7fffffff;
        if ((hash >> 16) % 2 == 0) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            paint,
          );
        }
      }
    }
  }
  @override
  bool shouldRepaint(covariant _QrPatternPainter oldDelegate) =>
      oldDelegate.seedData != seedData || oldDelegate.color != color;
}