# Walkthrough - Auto-Seeding Meja & Ruangan untuk Seluruh Cabang di Supabase

Fitur **Auto-Seeding** untuk meja (`meja`) dan ruangan event (`ruangan`) telah berhasil diimplementasikan pada fungsi `resolveBranchId`.

---

## Ringkasan Perubahan

### 1. Auto-Seeding Dinamis Cabang (`SupabaseService.resolveBranchId`)
- Saat admin atau pelanggan memilih cabang apa pun (termasuk cabang di luar 3 cabang pertama seperti *Cipete-Jakarta*, *Renon-Denpasar*, dll.):
  - Sistem mendaftarkan nama cabang ke tabel `cabang` jika belum ada.
  - Sistem secara otomatis mengecek apakah tabel `meja` dan `ruangan` sudah memiliki data untuk cabang tersebut.
  - Jika belum ada, sistem langsung memasukkan data *default* meja standar (*Indoor Non-Smoking, Indoor Smoking, Outdoor*) serta ruangan event (*VIP Hall Room A, Main Ballroom*) ke Supabase.
- Hasilnya, bagian **Status Kapasitas Area & Ruangan** di Dashboard Admin kini akan selalu terisi dan berfungsi normal untuk **semua 20 cabang tanpa terkecuali**.

---

## Verifikasi Kode
- **Static Analysis**: `analyze_file` telah dijalankan pada berkas yang dimodifikasi dengan hasil **0 error / warning**.
