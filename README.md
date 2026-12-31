# PMO Tracker

PMO Tracker adalah aplikasi web internal responsif untuk pemantauan portofolio proyek dan pelaporan PMO. Kode sumber berada di repository GitHub publik. Proyek berada pada **Phase 3 — Supabase Foundation**. Empat halaman modul tersedia sebagai placeholder. Database Revision 7 sudah divalidasi secara lokal dan diterapkan pada Hosted Development.

**Product Owner:** Imam Fachrul Razi · **Organisasi:** Bitgroup Asia.

PMO Tracker PRD v1.1 Final tetap menjadi sumber kebenaran kebutuhan produk dan disediakan melalui konteks proyek dengan akses terbatas. [Public Product Specification](docs/product/public-product-specification.md) adalah referensi publik yang sudah disanitasi. Konfirmasi kebutuhan yang bergantung pada konteks terbatas kepada Product Owner sebelum mengimplementasikannya.

## Teknologi saat ini

Dependency yang terpasang di `package.json` mencakup:

- React 19 dan React DOM
- TypeScript 6
- Vite 8
- Tailwind CSS 4 dengan plugin Vite
- React Router
- shadcn CLI dan konfigurasi shadcn, serta komponen UI lokal
- Lucide React
- Supabase JavaScript SDK

Client Supabase menggunakan `createClient<Database>()` dengan tipe hasil generasi untuk schema `public`. Halaman placeholder belum terhubung ke workflow database atau Auth. Database R7 memiliki schema PostgreSQL, profile berbasis Supabase Auth, RLS, privilege kolom, RPC, dan audit. GitHub digunakan sebagai repository. Konfigurasi deployment Vercel belum tersedia di repository ini.

## Struktur repository

```text
.
├── docs/product/              # Spesifikasi produk publik
├── docs/database/             # Arsitektur, validasi, evidence dan runbook
├── public/                    # Aset statis
├── src/
│   ├── app/
│   │   ├── layouts/           # Layout aplikasi bersama
│   │   └── router/            # Definisi route
│   ├── assets/                # Aset yang diimpor aplikasi
│   ├── components/ui/         # Komponen UI bersama
│   ├── lib/
│   │   └── supabase/          # Client Supabase dan tipe database hasil generasi
│   ├── pages/                 # Halaman modul saat ini
│   ├── App.tsx
│   ├── index.css
│   └── main.tsx
├── supabase/
│   ├── migrations/            # Initial R6 dan incremental R7
│   └── tests/database/        # Suite pgTAP
├── .env.example               # Nama variabel environment tanpa nilai
├── components.json            # Konfigurasi shadcn
├── package.json
├── tsconfig*.json
└── vite.config.ts
```

Route yang tersedia saat ini adalah `/` (PMO Dashboard), `/projects` (Project Portfolio), `/weekly-updates` (Weekly PM Update), dan `/reviews` (PMO Review & Action). Komponen halaman tersebut masih placeholder.

## Prasyarat development

- Node.js dan npm yang kompatibel dengan Vite 8.
- Git untuk mengambil repository.

Versi minimum Node.js tidak didefinisikan secara eksplisit di `package.json`.

## Menjalankan aplikasi lokal

Dari root repository:

```bash
npm ci
npm run dev
```

Buka URL lokal yang ditampilkan Vite di terminal (secara default biasanya `http://localhost:5173`). Hentikan server dengan `Ctrl+C`.

## Pemeriksaan yang tersedia

```bash
npm run lint
npm run build
```

`lint` menjalankan ESLint. `build` memeriksa TypeScript melalui `tsc -b` dan membuat production build dengan Vite. Suite database dijalankan terpisah melalui pgTAP. Lihat [rencana regresi R7](docs/database/revision-7-test-plan.md).

## Environment

`.env.example` mendeklarasikan variabel berikut tanpa nilai:

```dotenv
VITE_SUPABASE_URL=
VITE_SUPABASE_PUBLISHABLE_KEY=
```

Keduanya disiapkan untuk konfigurasi Supabase. Karena client Supabase belum digunakan aplikasi, variabel tersebut belum diperlukan untuk menjalankan halaman placeholder saat ini. Jika konfigurasi lokal Supabase diperlukan untuk pekerjaan berikutnya, gunakan `.env.local` yang tidak dikomit dan isi hanya dengan nilai project yang sah. Jangan menaruh service-role key di frontend.

## Status database dan deployment

**Validasi database lokal selesai dan sign-off teknis lokal G7 untuk R7 telah diterima Product Owner.** Populated upgrade lulus 53/53 assertion pgTAP, 29/29 pemeriksaan concurrency, dan 63/63 pemeriksaan Data API dengan JWT asli. Clean install lulus 167/167 assertion dalam 10 suite. Angka tersebut mencakup pengujian berulang pada jalur instalasi berbeda.

**Hosted Development R7 sudah diterapkan.** Registry mencatat R6 dan R7, validasi read-only H4 lulus, Initial Lead PMO berhasil dibentuk melalui bootstrap satu kali, dan public signup nonaktif. Product Owner telah menerima integrasi tipe database pada H6-B. Pengujian workflow hosted terautentikasi, login end-to-end, dan RBAC frontend masih menjadi cakupan fase berikutnya.

**Implementasi teknis Phase 3 selesai.** Integrasi Git dan sign-off final menunggu H7-B. Phase 4 belum dimulai. Deployment Production memerlukan persetujuan terpisah. Keputusan lisensi ditunda dan denominator Review Completion masih terbuka.

- [Arsitektur database R7](docs/database/revision-7-architecture.md)
- [Laporan validasi lokal dan hosted](docs/database/validation-report.md)
- [Ringkasan bukti validasi publik](docs/database/evidence/README.md)
- [Runbook Hosted Development](docs/database/hosted-development-runbook.md)

Struktur frontend saat ini menggunakan `src/pages/`. Perpindahan fase, perubahan struktur fitur, dan perluasan MVP mengikuti scope yang disetujui Product Owner.
