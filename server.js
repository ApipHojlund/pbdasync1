require('dotenv').config();
const express = require('express');
const db = require('./db');

const app = express();
app.use(express.json());
app.use(express.static('public'));

const MIN_MHS = Number(process.env.MIN_MHS || 3);
const BATAS_IPK = Number(process.env.BATAS_IPK || 3.35);

function databaseError(res, message, err) {
  console.error(message, err);
  return res.status(500).json({
    error: message,
    detail: err && err.code ? err.code : undefined
  });
}

app.get('/api/statistik', async (req, res) => {
  try {
    const [mhsRows] = await db.execute(`
      SELECT COUNT(*) AS total_mahasiswa,
             ROUND(AVG(ipk), 2) AS rata_rata,
             MAX(ipk) AS ipk_tertinggi,
             MIN(ipk) AS ipk_terendah
      FROM mahasiswa
    `);
    const [mkRows] = await db.execute(
      'SELECT COALESCE(SUM(sks), 0) AS total_sks FROM mata_kuliah'
    );
    res.json({ ...mhsRows[0], total_sks: mkRows[0].total_sks });
  } catch (err) {
    databaseError(res, 'Gagal mengambil statistik', err);
  }
});

app.get('/api/filter-prodi', async (req, res) => {
  try {
    const min = Number(req.query.min ?? 0);
    if (!Number.isInteger(min) || min < 0) {
      return res.status(400).json({ error: 'Parameter min harus >= 0' });
    }
    const [rows] = await db.execute(`
      SELECT p.kode_prodi, p.nama_prodi,
             COUNT(m.nim) AS jumlah,
             ROUND(AVG(m.ipk), 2) AS rata_rata
      FROM program_studi p
      LEFT JOIN mahasiswa m ON p.kode_prodi = m.kode_prodi
      GROUP BY p.kode_prodi, p.nama_prodi
      HAVING COUNT(m.nim) >= ?
      ORDER BY jumlah DESC
    `, [min]);
    res.json(rows);
  } catch (err) {
    databaseError(res, 'Gagal memfilter data prodi', err);
  }
});

app.get('/api/asesmen/prodi-analitik', async (req, res) => {
  try {
    const [rows] = await db.execute(`
      SELECT p.kode_prodi,
             p.nama_prodi,
             COUNT(m.nim) AS jumlah_mahasiswa,
             ROUND(AVG(m.ipk), 2) AS rata_rata_ipk,
             MAX(m.ipk) AS ipk_tertinggi
      FROM program_studi p
      LEFT JOIN mahasiswa m ON p.kode_prodi = m.kode_prodi
      GROUP BY p.kode_prodi, p.nama_prodi
      HAVING COUNT(m.nim) >= ? OR AVG(m.ipk) >= ?
      ORDER BY jumlah_mahasiswa DESC, p.nama_prodi
    `, [MIN_MHS, BATAS_IPK]);
    res.json({
      parameter: { min_mhs: MIN_MHS, batas_ipk: BATAS_IPK },
      data: rows
    });
  } catch (err) {
    databaseError(res, 'Gagal mengambil analitik prodi asesmen', err);
  }
});

app.get('/api/ipk-analisis', async (req, res) => {
  try {
    const mode = req.query.mode === 'bawah' ? '<' : '>';
    const [rows] = await db.execute(`
      SELECT m.nim, m.nama, p.nama_prodi, m.ipk,
             status_akademik(m.ipk) AS status
      FROM mahasiswa m
      INNER JOIN program_studi p ON m.kode_prodi = p.kode_prodi
      WHERE m.ipk ${mode} (SELECT AVG(ipk) FROM mahasiswa)
      ORDER BY m.ipk DESC
    `);
    res.json(rows);
  } catch (err) {
    databaseError(res, 'Gagal mengambil analisis IPK', err);
  }
});

app.get('/api/asesmen/status-mahasiswa', async (req, res) => {
  try {
    const [rows] = await db.execute(`
      SELECT m.nim, m.nama, p.nama_prodi, m.ipk,
             status_akademik(m.ipk) AS status
      FROM mahasiswa m
      INNER JOIN program_studi p ON m.kode_prodi = p.kode_prodi
      WHERE m.ipk IS NOT NULL
        AND m.ipk < (SELECT AVG(ipk) FROM mahasiswa)
      ORDER BY m.ipk ASC
    `);
    res.json({
      batas_ipk: BATAS_IPK,
      data: rows
    });
  } catch (err) {
    databaseError(res, 'Gagal mengambil evaluasi mahasiswa', err);
  }
});

app.get('/api/mahasiswa', async (req, res) => {
  try {
    const keyword = String(req.query.q || '').trim();
    if (keyword) {
      const [result] = await db.execute('CALL cari_mahasiswa(?)', [keyword]);
      const data = result[0].map((row) => ({
        ...row,
        kategori: row.ipk >= 3.5 ? 'Sangat Baik'
          : row.ipk >= 3.0 ? 'Baik'
          : 'Perlu Evaluasi'
      }));
      return res.json(data);
    }
    const [rows] = await db.execute(
      'SELECT *, kategori_ipk(ipk) AS kategori FROM v_mahasiswa ORDER BY nim'
    );
    res.json(rows);
  } catch (err) {
    databaseError(res, 'Gagal mengambil data mahasiswa', err);
  }
});

app.get('/api/asesmen/cari-krs', async (req, res) => {
  try {
    const keyword = String(req.query.q || '').trim();
    if (!keyword) {
      return res.status(400).json({ error: 'Parameter q wajib diisi' });
    }
    const [result] = await db.execute('CALL cari_krs_mahasiswa(?)', [keyword]);
    res.json(result[0]);
  } catch (err) {
    databaseError(res, 'Gagal mencari laporan KRS', err);
  }
});

app.get('/api/krs', async (req, res) => {
  try {
    const [rows] = await db.execute(
      'SELECT * FROM v_krs ORDER BY id_krs DESC'
    );
    res.json(rows);
  } catch (err) {
    databaseError(res, 'Gagal mengambil laporan KRS', err);
  }
});

app.post('/api/krs', async (req, res) => {
  const { nim, mk1, mk2 } = req.body;
  if (!nim || !mk1 || !mk2 || mk1 === mk2) {
    return res.status(400).json({
      error: 'NIM dan 2 kode MK berbeda wajib diisi'
    });
  }

  let conn;
  try {
    conn = await db.getConnection();
    await conn.beginTransaction();
    await conn.execute(
      'INSERT INTO krs (nim, kode_mk) VALUES (?, ?)',
      [nim, mk1]
    );
    await conn.execute(
      'INSERT INTO krs (nim, kode_mk) VALUES (?, ?)',
      [nim, mk2]
    );
    await conn.commit();
    res.json({ message: 'Pengisian KRS berhasil disimpan (COMMIT)' });
  } catch (err) {
    if (conn) await conn.rollback();
    res.status(500).json({
      error: 'Pengisian KRS dibatalkan (ROLLBACK): ' + err.message
    });
  } finally {
    if (conn) conn.release();
  }
});

app.put('/api/mahasiswa/:nim/ipk', async (req, res) => {
  try {
    const nim = req.params.nim;
    const ipk = Number(req.body.ipk);
    if (!Number.isFinite(ipk) || ipk < 0 || ipk > 4) {
      return res.status(400).json({
        error: 'IPK harus angka 0.00 sampai 4.00'
      });
    }
    const [result] = await db.execute(
      'UPDATE mahasiswa SET ipk = ? WHERE nim = ?',
      [ipk, nim]
    );
    if (result.affectedRows === 0) {
      return res.status(404).json({
        error: 'Mahasiswa tidak ditemukan'
      });
    }
    res.json({ message: 'IPK berhasil diperbarui (Trigger log aktif)' });
  } catch (err) {
    res.status(500).json({
      error: 'Akses ditolak atau gagal memperbarui IPK',
      detail: err.message
    });
  }
});

app.get('/api/log-ipk', async (req, res) => {
  try {
    const [rows] = await db.execute(
      'SELECT * FROM log_ipk ORDER BY id_log DESC'
    );
    res.json(rows);
  } catch (err) {
    databaseError(res, 'Gagal mengambil riwayat log IPK', err);
  }
});

const PORT = Number(process.env.PORT || 3000);
app.listen(PORT, () => {
  console.log(`AkademikKu berjalan di http://localhost:${PORT}`);
  console.log(`Parameter: min_mhs=${MIN_MHS}, batas_ipk=${BATAS_IPK}`);
});
