# PMO Tracker

PMO Tracker adalah fondasi aplikasi web internal responsif untuk pemantauan portofolio proyek dan pelaporan PMO Bitgroup Asia. Repository saat ini berada pada **Phase 1 — Environment & Repository Setup**. Empat halaman modul sudah memiliki route dan komponen placeholder; fitur bisnis MVP belum diimplementasikan.

Dokumen kebutuhan produk kanonis adalah [`docs/product/PMO_Tracker_PRD_v1.1_FINAL.pdf`](docs/product/PMO_Tracker_PRD_v1.1_FINAL.pdf). Implementasi harus mengikuti PRD dan fase pengembangan yang telah disetujui.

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

Supabase SDK dan konfigurasi client tersedia, tetapi client belum digunakan oleh aplikasi. Database, autentikasi, RLS, dan RPC belum diimplementasikan. GitHub digunakan sebagai repository; konfigurasi deployment Vercel belum tersedia di repository ini.

## Struktur repository

```text
.
├── docs/product/              # PRD produk
├── public/                    # Aset statis
├── src/
│   ├── app/
│   │   ├── layouts/           # Layout aplikasi bersama
│   │   └── router/            # Definisi route
│   ├── assets/                # Aset yang diimpor aplikasi
│   ├── components/ui/         # Komponen UI bersama
│   ├── lib/
│   │   └── supabase/          # Konfigurasi client Supabase (belum dipakai aplikasi)
│   ├── pages/                 # Halaman modul saat ini
│   ├── App.tsx
│   ├── index.css
│   └── main.tsx
├── supabase/                  # Konfigurasi lokal dan README Supabase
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

`lint` menjalankan ESLint. `build` menjalankan pemeriksaan TypeScript melalui `tsc -b`, lalu membuat production build dengan Vite. Belum ada script test di `package.json`.

## Environment

`.env.example` mendeklarasikan variabel berikut tanpa nilai:

```dotenv
VITE_SUPABASE_URL=
VITE_SUPABASE_PUBLISHABLE_KEY=
```

Keduanya disiapkan untuk konfigurasi Supabase. Karena client Supabase belum digunakan aplikasi, variabel tersebut belum diperlukan untuk menjalankan halaman placeholder saat ini. Jika konfigurasi lokal Supabase diperlukan untuk pekerjaan berikutnya, gunakan `.env.local` yang tidak dikomit dan isi hanya dengan nilai project yang sah. Jangan menaruh service-role key di frontend.

## Arsitektur yang direncanakan

Blueprint target mencakup Supabase PostgreSQL, Supabase Auth, RLS, dan database functions/RPC untuk operasi sensitif. Itu adalah arsitektur yang direncanakan, bukan status implementasi saat ini. Jangan menganggap layanan atau kontrol keamanan tersebut sudah aktif hanya karena dependency atau konfigurasi client tersedia.

Struktur fitur di `src/features/` juga merupakan arah arsitektur yang direncanakan. Struktur repository saat ini menggunakan `src/pages/`; perubahan struktur dilakukan hanya sebagai bagian dari tugas yang disetujui. Perluasan MVP dan perpindahan fase memerlukan persetujuan Product Owner.
