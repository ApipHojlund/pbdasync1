# AkademikKu - Tugas Asesmen 3

Identitas tugas:
- Nama: Idris Abdul Kayyis
- NIM: 152025088
- Kelas: B
- Digit akhir: 8
- Minimal mahasiswa: 3
- Batas IPK: 3.35
- Role: role_dosen_wali_d

## Persiapan

1. Jalankan MySQL 8 dan buat akun root.
2. Jalankan `database.sql` di DBeaver/MySQL menggunakan Execute Script.
3. Salin `.env.example` menjadi `.env`.
4. Jalankan:

```powershell
npm install
npm start
```

5. Buka `http://localhost:3000`.

## Pengujian

- ROLLBACK: NIM `241008`, MK `IF101` dan `XX999`.
- COMMIT: NIM `241008`, MK `IF101` dan `IF102`.
- Trigger: ubah IPK NIM `231001` menjadi `3.85`.
- Endpoint asesmen:
  - `GET /api/asesmen/prodi-analitik`
  - `GET /api/asesmen/status-mahasiswa`
  - `GET /api/asesmen/cari-krs?q=Andi`
- PUT IPK yang ditolak: gunakan akun `asesmen_app` pada `.env`.

## Akun MySQL

- `akademik_app` dipakai untuk demonstrasi normal dan memiliki role admin KRS serta kaprodi.
- `asesmen_app` dipakai untuk demonstrasi RBAC dan memiliki `role_dosen_wali_d`.
