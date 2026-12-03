# Rencana Integrasi Database untuk "Status Kapasitas Area & Ruangan" di Dashboard Admin

Rencana menghubungkan bagian "Status Kapasitas Area & Ruangan" pada `AdminDashboardPage` (`admin_screens.dart`) ke data riil dari tabel `meja`, `ruangan`, dan `reservasi` di Supabase.

---

## Goal Description
Saat ini bagian **Status Kapasitas Area & Ruangan** di Dashboard Admin masih menggunakan data tiruan (mock data: *6 Tersedia, 2 Terisi*, dll.).
Tujuan dari rencana ini adalah:
1. **Query Data Meja & Ruangan Riil**: Mengambil data kapasitas total dan meja/ruangan per cabang dari tabel `meja` dan `ruangan` di Supabase.
2. **Kalkulasi Okupansi/Kapasitas Terisi**: Menghitung jumlah tamu atau meja yang sedang terisi/dipesan hari ini berdasarkan data reservasi aktif pada tabel `reservasi`.
3. **Tampilan Dinamis di Dashboard**: Mengganti kartu area (Indoor Non-Smoking, Indoor Smoking, Outdoor) dan ruangan event (VIP Rooms) di `AdminDashboardPage` dengan data asli dari database.

---

## User Review Required

> [!IMPORTANT]
> **Sumber Data Area & Ruangan:**
> - **Area Regular**: Mengelompokkan tabel `meja` berdasarkan `area_meja` (`Indoor (Non-Smoking)`, `Indoor (Smoking)`, `Outdoor`) dan menghitung kursi tersedia vs terisi dari reservasi aktif hari ini.
> - **Ruangan Event**: Mengambil data dari tabel `ruangan` yang terdaftar untuk cabang tersebut beserta jadwal reservasi event yang sedang aktif.

---

## Open Questions
- Tidak ada pertanyaan terbuka; logika kalkulasi akan diselaraskan dengan `RegularSlotStore` yang sudah dibuat pada `reservasi_screen.dart`.

---

## Proposed Changes

### 1. Database Service Layer (`supabase_service.dart`)
- Tambahkan metode `fetchAreaAndRoomCapacityStatus(int idCabang)` untuk:
  - Mengambil daftar meja dari tabel `meja` untuk cabang tersebut.
  - Mengambil daftar reservasi regular & event hari ini untuk cabang tersebut.
  - Menghitung sisa ketersediaan (tersedia vs terisi) per area meja dan status ruangan event.

### 2. Admin Dashboard Layer (`admin_screens.dart`)
- Perbarui `AdminDashboardPage` untuk memanggil `SupabaseService.fetchAreaAndRoomCapacityStatus` berdasarkan `branchId` saat inisialisasi / perubahan cabang.
- Render kartu area meja dan ruangan event secara dinamis dari hasil query database.

---

## Verification Plan

### Automated Verification
- Menjalankan analisis static analyzer Dart (`analyze_file`) untuk memastikan 0 error kompilasi.

### Manual Verification
1. **Dashboard Admin**: Buka Dashboard Admin untuk cabang tertentu (misal: *IBC Jemursari-Surabaya*), verifikasi bahwa kartu status kapasitas area meja dan ruangan event menampilkan data yang sesuai dengan isi tabel `meja` dan `reservasi` di Supabase.
