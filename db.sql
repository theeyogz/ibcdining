-- ============================================================
-- SCHEMA DATABASE SUPABASE UNTUK IBC DINING (MANAJEMEN PELANGGAN & RESERVASI)
-- ============================================================

-- 1. TABEL USERS (PELANGGAN & AKUN)
CREATE TABLE IF NOT EXISTS users (
    id_user SERIAL PRIMARY KEY,
    nama VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    no_telp VARCHAR(20),
    foto TEXT,
    role VARCHAR(20) DEFAULT 'Pelanggan' CHECK (role IN ('Pelanggan', 'Staff', 'Resepsionis', 'Admin')),
    is_blocked BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 2. TABEL CABANG
CREATE TABLE IF NOT EXISTS cabang (
    id_cabang SERIAL PRIMARY KEY,
    nama_cabang VARCHAR(100) NOT NULL,
    alamat_cabang TEXT,
    no_telp_cabang VARCHAR(20),
    jam_buka TIME DEFAULT '10:00:00',
    jam_tutup TIME DEFAULT '22:00:00'
);

-- 3. TABEL MEJA
CREATE TABLE IF NOT EXISTS meja (
    id_meja SERIAL PRIMARY KEY,
    id_cabang INT NOT NULL REFERENCES cabang(id_cabang) ON DELETE CASCADE,
    nomor_meja VARCHAR(20) NOT NULL,
    area_meja VARCHAR(50) NOT NULL CHECK (area_meja IN ('Indoor (Non-Smoking)', 'Indoor (Smoking)', 'Outdoor')),
    kapasitas INT NOT NULL DEFAULT 4,
    status_meja VARCHAR(20) DEFAULT 'Tersedia' CHECK (status_meja IN ('Tersedia', 'Terisi', 'Dipesan'))
);

-- 4. TABEL RUANGAN
CREATE TABLE IF NOT EXISTS ruangan (
    id_ruangan SERIAL PRIMARY KEY,
    id_cabang INT NOT NULL REFERENCES cabang(id_cabang) ON DELETE CASCADE,
    nama_ruangan VARCHAR(100) NOT NULL,
    jenis_ruangan VARCHAR(50),
    kapasitas_min INT NOT NULL DEFAULT 30,
    kapasitas_max INT NOT NULL DEFAULT 100,
    deskripsi TEXT,
    status_ruangan VARCHAR(20) DEFAULT 'Tersedia' CHECK (status_ruangan IN ('Tersedia', 'Ditutup'))
);

-- 5. TABEL MENU
CREATE TABLE IF NOT EXISTS menu (
    id_menu SERIAL PRIMARY KEY,
    id_cabang INT REFERENCES cabang(id_cabang) ON DELETE CASCADE,
    nama_menu VARCHAR(100) NOT NULL,
    kategori_menu VARCHAR(30) NOT NULL CHECK (kategori_menu IN ('Makanan', 'Minuman', 'Camilan')),
    deskripsi TEXT,
    harga INT NOT NULL CHECK (harga >= 0),
    foto TEXT,
    stok INT DEFAULT 100 CHECK (stok >= 0),
    status VARCHAR(20) DEFAULT 'Tersedia' CHECK (status IN ('Tersedia', 'Habis'))
);

-- 6. TABEL PAKET RESERVASI
CREATE TABLE IF NOT EXISTS paket_reservasi (
    id_paket SERIAL PRIMARY KEY,
    id_cabang INT REFERENCES cabang(id_cabang) ON DELETE CASCADE,
    nama_paket VARCHAR(100) NOT NULL,
    deskripsi TEXT,
    harga_per_pax INT NOT NULL CHECK (harga_per_pax >= 0)
);

-- 7. TABEL RESERVASI
CREATE TABLE IF NOT EXISTS reservasi (
    id_reservasi SERIAL PRIMARY KEY,
    kode_reservasi VARCHAR(30) UNIQUE NOT NULL,
    id_user INT NOT NULL REFERENCES users(id_user) ON DELETE CASCADE,
    id_cabang INT NOT NULL REFERENCES cabang(id_cabang) ON DELETE CASCADE,
    id_meja INT REFERENCES meja(id_meja) ON DELETE SET NULL,
    id_ruangan INT REFERENCES ruangan(id_ruangan) ON DELETE SET NULL,
    id_paket INT REFERENCES paket_reservasi(id_paket) ON DELETE SET NULL,
    jenis_reservasi VARCHAR(20) NOT NULL CHECK (jenis_reservasi IN ('Regular', 'Private')),
    tanggal_reservasi DATE NOT NULL,
    waktu TIME NOT NULL,
    jumlah_tamu INT NOT NULL CHECK (jumlah_tamu > 0),
    area_pilihan VARCHAR(50),
    jenis_acara VARCHAR(50),
    jumlah_porsi INT,
    catatan_khusus TEXT,
    total_estimasi INT DEFAULT 0,
    status_reservasi VARCHAR(40) DEFAULT 'Menunggu DP' CHECK (
        status_reservasi IN (
            'Menunggu DP',
            'Reservasi Aktif',
            'Lunas',
            'Selesai',
            'Dibatalkan'
        )
    ),
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 8. TABEL KERANJANG
CREATE TABLE IF NOT EXISTS keranjang (
    id_keranjang SERIAL PRIMARY KEY,
    id_user INT NOT NULL REFERENCES users(id_user) ON DELETE CASCADE,
    id_menu INT NOT NULL REFERENCES menu(id_menu) ON DELETE CASCADE,
    jumlah INT NOT NULL DEFAULT 1 CHECK (jumlah > 0),
    catatan VARCHAR(100) DEFAULT '',
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- 9. TABEL PICKUP
CREATE TABLE IF NOT EXISTS pickup (
    id_pickup SERIAL PRIMARY KEY,
    kode_pesanan VARCHAR(30) UNIQUE NOT NULL,
    id_user INT NOT NULL REFERENCES users(id_user) ON DELETE CASCADE,
    id_cabang INT NOT NULL REFERENCES cabang(id_cabang) ON DELETE CASCADE,
    nama_pengambil VARCHAR(100) NOT NULL,
    tanggal TIMESTAMPTZ DEFAULT NOW(),
    waktu_pickup TIME NOT NULL,
    total_harga INT NOT NULL DEFAULT 0 CHECK (total_harga >= 0),
    status VARCHAR(30) DEFAULT 'Menunggu Pembayaran' CHECK (
        status IN (
            'Menunggu Pembayaran',
            'Pesanan disiapkan',
            'Pesanan siap diambil',
            'Pesanan diambil',
            'Selesai',
            'Dibatalkan'
        )
    )
);

-- 10. TABEL DETAIL PICKUP
CREATE TABLE IF NOT EXISTS detail_pickup (
    id_detail_pickup SERIAL PRIMARY KEY,
    id_pickup INT NOT NULL REFERENCES pickup(id_pickup) ON DELETE CASCADE,
    id_menu INT NOT NULL REFERENCES menu(id_menu) ON DELETE RESTRICT,
    jumlah INT NOT NULL CHECK (jumlah > 0),
    harga_satuan INT NOT NULL CHECK (harga_satuan >= 0),
    subtotal INT NOT NULL CHECK (subtotal >= 0),
    catatan VARCHAR(100) DEFAULT ''
);

-- 11. TABEL PEMBAYARAN
CREATE TABLE IF NOT EXISTS pembayaran (
    id_pembayaran SERIAL PRIMARY KEY,
    id_reservasi INT REFERENCES reservasi(id_reservasi) ON DELETE CASCADE,
    id_pickup INT REFERENCES pickup(id_pickup) ON DELETE CASCADE,
    kode_pembayaran VARCHAR(40) UNIQUE NOT NULL,
    jenis_pembayaran VARCHAR(30) NOT NULL CHECK (jenis_pembayaran IN ('QRIS', 'Transfer Bank', 'Kartu Kredit')),
    kategori_tagihan VARCHAR(20) NOT NULL CHECK (kategori_tagihan IN ('Pickup_Full', 'DP_50', 'Pelunasan')),
    jumlah_pembayaran INT NOT NULL CHECK (jumlah_pembayaran >= 0),
    batas_waktu_bayar TIMESTAMPTZ,
    status_pembayaran VARCHAR(20) DEFAULT 'Pending' CHECK (status_pembayaran IN ('Pending', 'Berhasil', 'Gagal')),
    created_at TIMESTAMPTZ DEFAULT NOW(),
    CONSTRAINT chk_target_pembayaran CHECK (
        (id_reservasi IS NOT NULL AND id_pickup IS NULL) OR
        (id_reservasi IS NULL AND id_pickup IS NOT NULL)
    )
);

-- ============================================================
-- SEED DATA CONTOH UNTUK SUPABASE
-- ============================================================

INSERT INTO cabang (nama_cabang, alamat_cabang, no_telp_cabang)
VALUES
('IBC Jemursari-Surabaya', 'Jl. Raya Jemursari No. 120, Surabaya', '031-8411234'),
('IBC Indragiri-Surabaya', 'Jl. Indragiri No. 45, Surabaya', '031-5678901'),
('IBC Manyar Kartoarjo-Surabaya', 'Jl. Manyar Kartoarjo No. 88, Surabaya', '031-5987654')
ON CONFLICT DO NOTHING;

INSERT INTO users (nama, email, password, no_telp, role, is_blocked)
VALUES
('Budi Santoso', 'budi.santoso@gmail.com', 'hashed_pass_1', '081234567890', 'Pelanggan', false),
('Siti Aminah', 'siti.aminah@yahoo.com', 'hashed_pass_2', '085712345678', 'Pelanggan', false),
('Andi Wijaya', 'andi.wijaya@gmail.com', 'hashed_pass_3', '081398765432', 'Pelanggan', false),
('Dewi Lestari', 'dewi.lestari@gmail.com', 'hashed_pass_4', '082145678901', 'Pelanggan', false),
('Rizky Pratama', 'rizky.pratama@outlook.com', 'hashed_pass_5', '087811223344', 'Pelanggan', true)
ON CONFLICT DO NOTHING;

INSERT INTO menu (id_cabang, nama_menu, kategori_menu, deskripsi, harga, status)
VALUES
(1, 'Kopi Susu', 'Minuman', 'Kopi susu gula aren', 18000, 'Tersedia'),
(1, 'Roti Bakar', 'Camilan', 'Roti bakar coklat keju', 15000, 'Tersedia'),
(1, 'Nasi Goreng', 'Makanan', 'Nasi goreng ayam kampung', 25000, 'Tersedia'),
(1, 'Es Teh', 'Minuman', 'Es teh manis jumbo', 7000, 'Tersedia')
ON CONFLICT DO NOTHING;

INSERT INTO pickup (kode_pesanan, id_user, id_cabang, nama_pengambil, waktu_pickup, total_harga, status)
VALUES
('ORD-001', 1, 1, 'Budi Santoso', '12:30:00', 51000, 'Selesai'),
('ORD-002', 2, 1, 'Siti Aminah', '15:00:00', 18000, 'Selesai')
ON CONFLICT DO NOTHING;

INSERT INTO detail_pickup (id_pickup, id_menu, jumlah, harga_satuan, subtotal)
VALUES
(1, 1, 2, 18000, 36000),
(1, 2, 1, 15000, 15000),
(2, 1, 1, 18000, 18000)
ON CONFLICT DO NOTHING;

INSERT INTO reservasi (kode_reservasi, id_user, id_cabang, jenis_reservasi, tanggal_reservasi, waktu, jumlah_tamu, status_reservasi)
VALUES
('RSV-001', 1, 1, 'Regular', CURRENT_DATE, '18:00:00', 4, 'Selesai'),
('RSV-002', 2, 2, 'Private', CURRENT_DATE + INTERVAL '1 day', '19:30:00', 2, 'Menunggu DP')
ON CONFLICT DO NOTHING;

-- ============================================================
-- HAK AKSES & PERMISSION SUPABASE (SOLUSI PERMISSION DENIED)
-- ============================================================

-- Tambahkan kolom foto ke tabel users (jika belum ada)
ALTER TABLE users ADD COLUMN IF NOT EXISTS foto TEXT;

-- Memberikan Hak Akses ke Role Anonim & Authenticated
GRANT ALL ON ALL TABLES IN SCHEMA public TO anon, authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon, authenticated;

-- Mematikan RLS (Row Level Security) agar tabel bisa diakses/dibaca oleh aplikasi
ALTER TABLE users DISABLE ROW LEVEL SECURITY;
ALTER TABLE cabang DISABLE ROW LEVEL SECURITY;
ALTER TABLE meja DISABLE ROW LEVEL SECURITY;
ALTER TABLE ruangan DISABLE ROW LEVEL SECURITY;
ALTER TABLE menu DISABLE ROW LEVEL SECURITY;
ALTER TABLE paket_reservasi DISABLE ROW LEVEL SECURITY;
ALTER TABLE reservasi DISABLE ROW LEVEL SECURITY;
ALTER TABLE keranjang DISABLE ROW LEVEL SECURITY;
ALTER TABLE pickup DISABLE ROW LEVEL SECURITY;
ALTER TABLE detail_pickup DISABLE ROW LEVEL SECURITY;
ALTER TABLE pembayaran DISABLE ROW LEVEL SECURITY;

-- PERMISSION UNTUK SUPABASE STORAGE BUCKET (avatars)
DROP POLICY IF EXISTS "Allow All Avatars Storage" ON storage.objects;
CREATE POLICY "Allow All Avatars Storage" ON storage.objects
FOR ALL USING (bucket_id = 'avatars') WITH CHECK (bucket_id = 'avatars');
