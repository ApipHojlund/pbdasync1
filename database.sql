CREATE DATABASE IF NOT EXISTS db_akademik_join;
USE db_akademik_join;

DROP VIEW IF EXISTS v_mahasiswa;
DROP VIEW IF EXISTS v_krs;

CREATE TABLE IF NOT EXISTS program_studi (
  kode_prodi VARCHAR(10) PRIMARY KEY,
  nama_prodi VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS mahasiswa (
  nim VARCHAR(10) PRIMARY KEY,
  nama VARCHAR(100) NOT NULL,
  kode_prodi VARCHAR(10) NOT NULL,
  angkatan INT NOT NULL,
  ipk DECIMAL(3,2) DEFAULT NULL,
  FOREIGN KEY (kode_prodi) REFERENCES program_studi(kode_prodi)
    ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS mata_kuliah (
  kode_mk VARCHAR(10) PRIMARY KEY,
  nama_mk VARCHAR(100) NOT NULL,
  sks INT NOT NULL
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS krs (
  id_krs INT AUTO_INCREMENT PRIMARY KEY,
  nim VARCHAR(10) NOT NULL,
  kode_mk VARCHAR(10) NOT NULL,
  nilai VARCHAR(2) DEFAULT 'B',
  UNIQUE KEY uq_krs_mhs_mk (nim, kode_mk),
  FOREIGN KEY (nim) REFERENCES mahasiswa(nim)
    ON UPDATE CASCADE ON DELETE CASCADE,
  FOREIGN KEY (kode_mk) REFERENCES mata_kuliah(kode_mk)
    ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS log_ipk (
  id_log INT AUTO_INCREMENT PRIMARY KEY,
  nim VARCHAR(10) NOT NULL,
  ipk_lama DECIMAL(3,2),
  ipk_baru DECIMAL(3,2),
  waktu DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT IGNORE INTO program_studi (kode_prodi, nama_prodi) VALUES
  ('IF', 'Informatika'),
  ('SI', 'Sistem Informasi'),
  ('TE', 'Teknik Elektro'),
  ('MI', 'Manajemen Informatika');

INSERT IGNORE INTO mahasiswa (nim, nama, kode_prodi, angkatan, ipk) VALUES
  ('g', 'Andi Saputra', 'IF', 2023, 3.65),
  ('231002', 'Rina Putri', 'IF', 2023, 3.91),
  ('231003', 'Ahmad Rizky', 'SI', 2023, 3.88),
  ('231004', 'Siti Rahma', 'TE', 2023, 3.78),
  ('231005', 'Lina Maharani', 'IF', 2023, 3.70),
  ('231006', 'Dina Anjani', 'TE', 2023, 3.54),
  ('231007', 'Budi Santoso', 'SI', 2023, 3.42),
  ('241008', 'Bella Permata', 'IF', 2024, 2.95),
  ('241009', 'Fajar Nugraha', 'SI', 2024, 3.10),
  ('241010', 'Citra Lestari', 'TE', 2024, 3.24);

INSERT IGNORE INTO mata_kuliah (kode_mk, nama_mk, sks) VALUES
  ('IF101', 'Basis Data', 3),
  ('IF102', 'Pemrograman Web', 3),
  ('IF103', 'Algoritma & Struktur Data', 4),
  ('SI201', 'Analisis Sistem Informasi', 3);

INSERT IGNORE INTO krs (nim, kode_mk, nilai) VALUES
  ('231001', 'IF101', 'A'),
  ('231001', 'IF102', 'AB'),
  ('231002', 'IF101', 'A');

CREATE OR REPLACE VIEW v_mahasiswa AS
SELECT m.nim, m.nama, p.nama_prodi, m.kode_prodi, m.angkatan, m.ipk
FROM mahasiswa m
INNER JOIN program_studi p ON m.kode_prodi = p.kode_prodi;

CREATE OR REPLACE VIEW v_krs AS
SELECT k.id_krs, m.nim, m.nama AS nama_mahasiswa, p.nama_prodi,
       mk.kode_mk, mk.nama_mk, mk.sks, k.nilai
FROM krs k
INNER JOIN mahasiswa m ON k.nim = m.nim
INNER JOIN program_studi p ON m.kode_prodi = p.kode_prodi
INNER JOIN mata_kuliah mk ON k.kode_mk = mk.kode_mk;

DROP PROCEDURE IF EXISTS cari_mahasiswa;
DELIMITER $$
CREATE PROCEDURE cari_mahasiswa(IN keyword VARCHAR(100))
BEGIN
  SELECT * FROM v_mahasiswa
  WHERE nama LIKE CONCAT('%', keyword, '%')
     OR nim LIKE CONCAT('%', keyword, '%');
END $$
DELIMITER ;

DROP PROCEDURE IF EXISTS cari_krs_mahasiswa;
DELIMITER $$
CREATE PROCEDURE cari_krs_mahasiswa(IN kata_kunci VARCHAR(100))
BEGIN
  SELECT * FROM v_krs
  WHERE nim LIKE CONCAT('%', kata_kunci, '%')
     OR nama_mahasiswa LIKE CONCAT('%', kata_kunci, '%')
     OR kode_mk LIKE CONCAT('%', kata_kunci, '%')
     OR nama_mk LIKE CONCAT('%', kata_kunci, '%');
END $$
DELIMITER ;

DROP FUNCTION IF EXISTS kategori_ipk;
DELIMITER $$
CREATE FUNCTION kategori_ipk(nilai DECIMAL(3,2))
RETURNS VARCHAR(30)
DETERMINISTIC
NO SQL
BEGIN
  IF nilai IS NULL THEN RETURN 'Belum tersedia';
  ELSEIF nilai >= 3.50 THEN RETURN 'Sangat Baik';
  ELSEIF nilai >= 3.00 THEN RETURN 'Baik';
  ELSE RETURN 'Perlu Evaluasi';
  END IF;
END $$
DELIMITER ;

DROP FUNCTION IF EXISTS status_akademik;
DELIMITER $$
CREATE FUNCTION status_akademik(nilai DECIMAL(3,2))
RETURNS VARCHAR(30)
DETERMINISTIC
NO SQL
BEGIN
  IF nilai IS NULL THEN RETURN 'Belum tersedia';
  ELSEIF nilai >= 3.50 THEN RETURN 'Sangat Baik';
  ELSEIF nilai >= 3.35 THEN RETURN 'Baik';
  ELSE RETURN 'Perlu Pembinaan';
  END IF;
END $$
DELIMITER ;

DROP TRIGGER IF EXISTS catat_perubahan_ipk;
DELIMITER $$
CREATE TRIGGER catat_perubahan_ipk
AFTER UPDATE ON mahasiswa
FOR EACH ROW
BEGIN
  IF NOT (OLD.ipk <=> NEW.ipk) THEN
    INSERT INTO log_ipk (nim, ipk_lama, ipk_baru)
    VALUES (OLD.nim, OLD.ipk, NEW.ipk);
  END IF;
END $$
DELIMITER ;

SET @idx_nama_exists = (
  SELECT COUNT(*)
  FROM information_schema.statistics
  WHERE table_schema = 'db_akademik_join'
    AND table_name = 'mahasiswa'
    AND index_name = 'idx_nama'
);
SET @create_idx_nama = IF(
  @idx_nama_exists = 0,
  'CREATE INDEX idx_nama ON mahasiswa(nama)',
  'SELECT 1'
);
PREPARE stmt_idx_nama FROM @create_idx_nama;
EXECUTE stmt_idx_nama;
DEALLOCATE PREPARE stmt_idx_nama;

CREATE ROLE IF NOT EXISTS 'role_akademik_read', 'role_admin_krs', 'role_kaprodi';
CREATE ROLE IF NOT EXISTS 'role_dosen_wali_d';

GRANT SELECT ON db_akademik_join.* TO 'role_akademik_read';

GRANT 'role_akademik_read' TO 'role_admin_krs';
GRANT INSERT ON db_akademik_join.krs TO 'role_admin_krs';
GRANT EXECUTE ON PROCEDURE db_akademik_join.cari_mahasiswa TO 'role_admin_krs';
GRANT EXECUTE ON PROCEDURE db_akademik_join.cari_krs_mahasiswa TO 'role_admin_krs';
GRANT EXECUTE ON FUNCTION db_akademik_join.kategori_ipk TO 'role_admin_krs';
GRANT EXECUTE ON FUNCTION db_akademik_join.status_akademik TO 'role_admin_krs';

GRANT 'role_akademik_read' TO 'role_kaprodi';
GRANT UPDATE (ipk) ON db_akademik_join.mahasiswa TO 'role_kaprodi';

GRANT 'role_akademik_read' TO 'role_dosen_wali_d';
GRANT SELECT ON db_akademik_join.v_mahasiswa TO 'role_dosen_wali_d';
GRANT SELECT ON db_akademik_join.v_krs TO 'role_dosen_wali_d';
GRANT INSERT ON db_akademik_join.krs TO 'role_dosen_wali_d';
GRANT EXECUTE ON PROCEDURE db_akademik_join.cari_mahasiswa TO 'role_dosen_wali_d';
GRANT EXECUTE ON PROCEDURE db_akademik_join.cari_krs_mahasiswa TO 'role_dosen_wali_d';
GRANT EXECUTE ON FUNCTION db_akademik_join.kategori_ipk TO 'role_dosen_wali_d';
GRANT EXECUTE ON FUNCTION db_akademik_join.status_akademik TO 'role_dosen_wali_d';

CREATE USER IF NOT EXISTS 'akademik_app'@'localhost'
  IDENTIFIED BY 'AkademikAman2026!';
ALTER USER 'akademik_app'@'localhost'
  IDENTIFIED BY 'AkademikAman2026!';
GRANT 'role_admin_krs', 'role_kaprodi' TO 'akademik_app'@'localhost';
SET DEFAULT ROLE ALL TO 'akademik_app'@'localhost';

CREATE USER IF NOT EXISTS 'asesmen_app'@'localhost'
  IDENTIFIED BY 'AsesmenAman2026!';
ALTER USER 'asesmen_app'@'localhost'
  IDENTIFIED BY 'AsesmenAman2026!';
GRANT 'role_dosen_wali_d' TO 'asesmen_app'@'localhost';
SET DEFAULT ROLE ALL TO 'asesmen_app'@'localhost';
