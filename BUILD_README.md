# Panduan Build Chapar (Linux & Windows)

Dokumen ini menjelaskan prasyarat, konfigurasi, dan cara melakukan kompilasi (*build*) maupun pengemasan (*packaging*) proyek **Chapar** (aplikasi GUI dan `chapar-cli`) untuk target **Linux** dan **Windows** menggunakan `Makefile`.

---

## 1. Prasyarat Sistem (Host Linux Debian/Ubuntu)

Chapar dibangun menggunakan Go dan toolkit UI **Yoga** (GLFW + WebGPU) serta parser **tree-sitter**, sehingga kompilasi aplikasi GUI memerlukan **CGO** dan kompiler C.

### A. Go Toolchain
- **Go `1.26.2`** atau versi yang sesuai dengan `go.mod`.
- `Makefile` otomatis menambahkan `/usr/local/go/bin` dan `$(HOME)/go/bin` ke dalam `PATH`.

### B. Dependensi Build Linux (Native)
Pasang kompiler C dan header library X11/OpenGL yang dibutuhkan GLFW & WebGPU:

```bash
sudo apt-get update
sudo apt-get install -y \
  gcc \
  libx11-dev libxrandr-dev libxinerama-dev \
  libxcursor-dev libxi-dev libxxf86vm-dev \
  libgl1-mesa-dev xz-utils
```

### C. Cross-Compiler Windows (MinGW-w64)
Untuk mengompilasi target Windows (`windows/amd64`) dari host Linux:

```bash
sudo apt-get install -y gcc-mingw-w64-x86-64
```

Pastikan biner `x86_64-w64-mingw32-gcc` tersedia di `PATH`.

> **Catatan Arsitektur Windows:** Target Windows GUI hanya mendukung `windows/amd64` karena library prebuilt `wgpu-native` tidak menyediakan `windows/386`, sedangkan `windows/arm64` membutuhkan MSVC C++ runtime yang tidak dapat di-link oleh MinGW.

### D. Yoga CLI (Opsional — Hanya untuk Target `package_*`)
Jika ingin membuat arsip rilis (`.tar.xz` untuk Linux dan `.zip` untuk Windows) sesuai konfigurasi `yoga.toml`, instal `yoga` CLI sesuai versi pada `go.mod` (`v0.46.0`):

```bash
make install_deps
```

---

## 2. Cara Build Cepat

Masuk ke direktori root proyek, lalu jalankan salah satu target `Makefile` berikut:

### Build Biner Langsung (`go build`)
Menghasilkan biner executable tanpa perlu mengemas arsip installer:

```bash
# Build biner GUI Linux -> dist/linux/chapar
make build_linux

# Cross-compile biner GUI Windows -> dist/windows/Chapar.exe
make build_windows

# Build semua biner (GUI Linux, GUI Windows, CLI Linux, CLI Windows)
make build_all
```

Target default `make` (atau `make all`) menjalankan `make build_all`.

### Build `chapar-cli` (Tanpa CGO / GPU)
`chapar-cli` dikompilasi secara statis (`CGO_ENABLED=0`):

```bash
# CLI untuk OS host -> dist/chapar-cli
make cli

# CLI Linux (amd64) -> dist/cli/chapar-cli-linux-amd64
make cli_linux

# CLI Windows (amd64) -> dist/cli/chapar-cli-windows-amd64.exe
make cli_windows

# Build CLI Linux & Windows sekaligus
make cli_all

# Paket rilis CLI multi-platform (.tar.gz / .zip + checksums) -> dist/cli/
make cli_release
```

### Packaging Rilis (via Yoga CLI)
Menghasilkan paket distribusi siap sebar menggunakan `yoga.toml`:

```bash
# Paket Linux (.tar.xz) -> dist/linux/
make package_linux

# Paket Windows (.zip) -> dist/windows/
make package_windows

# Paket Linux & Windows sekaligus
make package_all
```

> **Catatan Linux AppImage:** Jika `appimagetool` belum terpasang di sistem, `yoga package -os linux` akan tetap membuat arsip `.tar.xz` dan melewati pembuatan AppImage.

---

## 3. Ringkasan Target `Makefile`

| Target | Fungsi | Lokasi Output |
|---|---|---|
| `make build_linux` | Kompilasi biner GUI Linux (`amd64`) | `dist/linux/chapar` |
| `make build_windows` | Cross-compile biner GUI Windows (`amd64`, `-H=windowsgui`) | `dist/windows/Chapar.exe` |
| `make build_all` | Jalankan `build_linux`, `build_windows`, dan `cli_all` | `dist/{linux,windows,cli}/` |
| `make cli` | Kompilasi `chapar-cli` untuk host saat ini | `dist/chapar-cli` |
| `make cli_linux` | Kompilasi `chapar-cli` statis Linux (`amd64`) | `dist/cli/chapar-cli-linux-amd64` |
| `make cli_windows` | Cross-compile `chapar-cli` statis Windows (`amd64`) | `dist/cli/chapar-cli-windows-amd64.exe` |
| `make cli_all` | Jalankan `cli_linux` dan `cli_windows` | `dist/cli/` |
| `make cli_release` | Buat arsip rilis & checksum CLI via `./build/cli-release.sh` | `dist/cli/` |
| `make package_linux` | Kemas aplikasi Linux (`.tar.xz` + aset desktop) via `yoga` | `dist/linux/` |
| `make package_windows` | Kemas aplikasi Windows (`.zip` + ikon) via `yoga` | `dist/windows/` |
| `make package_all` | Jalankan `package_linux` dan `package_windows` | `dist/{linux,windows}/` |
| `make install_deps` | Pasang `yoga` CLI sesuai versi di `go.mod` | `$(HOME)/go/bin/yoga` |
| `make vendor` | Perbarui `vendor/` via `./build/vendor.sh` (menjaga sumber C tree-sitter & wgpu) | `vendor/` |
| `make run` | Jalankan aplikasi langsung (`go run .`) | - |
| `make test` | Jalankan unit test (`go test ./...`) | - |
| `make lint` / `make fmt` | Jalankan linter atau formatter dengan `.golangci-lint.yaml` | - |
| `make clean` | Hapus seluruh artefak build di `dist/` | - |

Target khusus macOS (`build_macos`, `build_macos_signed`, `build_appstore`, `upload_appstore`) juga tetap tersedia di `Makefile` dan membutuhkan environment macOS serta Xcode/signing credentials.

---

## 4. Kustomisasi Variabel Build

Variabel pada `Makefile` dapat ditimpa (*override*) melalui argumen CLI saat memanggil `make`:

| Variabel | Nilai Default | Keterangan |
|---|---|---|
| `TAG_NAME` | Hasil `git describe --tags --abbrev=0`, fallback `0.1.0` | Versi aplikasi yang disuntikkan ke `version.AppVersion` |
| `DIST_DIR` | `dist` | Direktori tujuan hasil build |
| `GO` | `go` | Path biner Go |
| `LINUX_CC` | `gcc` | Kompiler C untuk target Linux |
| `WINDOWS_CC` | `x86_64-w64-mingw32-gcc` | Cross-compiler C untuk target Windows |
| `YOGA` | `yoga` | Path biner Yoga CLI |

Contoh menentukan versi rilis dan direktori output khusus:

```bash
make build_all TAG_NAME=v0.8.0 DIST_DIR=out
```

---

## 5. Catatan Pengembangan & Pemecahan Masalah

1. **Memperbarui Dependensi (`vendor/`):**
   Jangan gunakan `go mod vendor` secara langsung karena `go mod vendor` mengabaikan berkas sumber C (`*.c`, `*.h`) milik grammar `tree-sitter` serta library `wgpu` untuk `linux/arm64`. Selalu gunakan:
   ```bash
   make vendor
   ```
2. **Menjalankan Test di Lingkungan Headless (Tanpa X11/GPU):**
   Gunakan tag `nogpu` agar window GLFW/WebGPU digantikan dengan stub headless:
   ```bash
   go test -tags nogpu ./...
   ```
3. **Membersihkan Build Lama Sebelum Build Ulang:**
   ```bash
   make clean && make build_all
   ```
