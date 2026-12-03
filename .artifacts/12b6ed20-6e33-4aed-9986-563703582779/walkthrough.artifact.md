# Walkthrough - Integrasi "Status Kapasitas Area & Ruangan" Dashboard Admin ke Supabase

Bagian **Status Kapasitas Area & Ruangan** pada Dashboard Admin kini telah berhasil dihubungkan ke database Supabase secara riil.

---

## Ringkasan Perubahan

### 1. Database Service Layer (`lib/services/supabase_service.dart`)
- **`fetchAreaAndRoomCapacityStatus`**:
  - Mengambil data total kapasitas meja (`meja`) per area (`Indoor (Non-Smoking)`, `Indoor (Smoking)`, `Outdoor`) untuk cabang aktif.
  - Menghitung jumlah tamu dari reservasi regular aktif hari ini untuk menentukan kursi yang **Terisi** vs **Tersedia**.
  - Mengambil daftar ruangan event (`ruangan`) serta jadwal reservasi event aktif hari ini.

### 2. Admin Dashboard View (`lib/screens/admin_screens.dart`)
- `AdminDashboardPage` memuat data kapasitas area meja dan ruangan event secara dinamis saat inisialisasi maupun saat berganti cabang.
- Menampilkan status ketersediaan kursi riil per area dan status pemesanan ruangan event (`Dipesan (Event)` beserta jamnya).

---

## Verifikasi Kode
- **Static Analysis**: `analyze_file` telah dijalankan pada berkas yang dimodifikasi dengan hasil **0 error / warning**.
