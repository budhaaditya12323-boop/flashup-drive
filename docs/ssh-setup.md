# Catatan Setup SSH Key + Command Berguna

Catatan ini mencakup setup login SSH dengan key dari laptop (Windows) ke server (Linux/Ubuntu), cara mengamankannya, dan kumpulan command yang sering dipakai.

**Placeholder yang dipakai di catatan ini (ganti dengan nilai asli):**

| Placeholder | Arti | Cara mengeceknya |
|---|---|---|
| `USER` | Nama user di server | `whoami` (di server) |
| `SERVER_IP` | IP lokal server | `hostname -I` (di server) |
| `~/.ssh/id_ed25519` | Private key di laptop | - |

> Jangan menulis username, IP, atau key asli di repo publik.

## Daftar Isi

1. [Konsep dasar](#1-konsep-dasar)
2. [Setup dari nol](#2-setup-dari-nol)
3. [Matikan login password](#3-matikan-login-password)
4. [Alias di ~/.ssh/config](#4-alias-di-sshconfig)
5. [ssh-agent (opsional)](#5-ssh-agent-opsional)
6. [Command berguna](#6-command-berguna)
7. [Troubleshooting](#7-troubleshooting)
8. [Checklist keamanan](#8-checklist-keamanan)
9. [Langkah berikutnya: Cloudflare Tunnel](#9-langkah-berikutnya-cloudflare-tunnel)

---

## 1. Konsep dasar

SSH adalah cara masuk ke terminal komputer lain lewat jaringan dengan koneksi terenkripsi. Perintah diketik di laptop, tetapi dijalankan di server.

Login bisa memakai password atau **pasangan kunci**:

| Bagian | Analogi | Lokasi | Boleh dibagikan? |
|---|---|---|---|
| Public key (`id_ed25519.pub`) | Gembok | Dipasang di server (`~/.ssh/authorized_keys`) | Ya |
| Private key (`id_ed25519`) | Kunci | Tetap di laptop | **Tidak pernah** |
| Passphrase | Kata sandi yang mengunci private key | Di kepalamu | Tidak |

Server memastikan kamu memegang kunci yang cocok dengan gembok, tanpa kuncinya pernah dikirim lewat jaringan.

**Kenapa key lebih aman dari password:** server yang terbuka ke internet terus dicoba bot yang menebak password. Private key berisi data acak yang sangat panjang, jadi tidak praktis ditebak.

**Kenapa perlu passphrase:** kalau laptop hilang atau dicuri, file private key tidak bisa langsung dipakai. Key tanpa passphrase = siapa pun yang memegang filenya bisa masuk ke servermu.

---

## 2. Setup dari nol

### Langkah 1: Pastikan SSH server berjalan (di server)

```bash
sudo apt update && sudo apt install -y openssh-server
sudo systemctl status ssh
hostname -I        # catat IP lokal
whoami             # catat nama user
```

Status harus `active (running)`. Pada Ubuntu/Debian nama layanannya `ssh`. Pada distro lain (misalnya RHEL/Fedora) namanya `sshd`.

### Langkah 2: Buat pasangan kunci (di laptop)

```bash
ssh-keygen -t ed25519 -C "laptop-nama"
```

- Tekan Enter untuk lokasi default.
- **Isi passphrase** di kedua prompt. Ketikan tidak tampil di layar, itu normal.
- `-C` hanya komentar/label untuk membedakan key antar perangkat.

Hasil (Windows: `C:\Users\<nama>\.ssh\`):
- `id_ed25519` : private key (rahasia)
- `id_ed25519.pub` : public key

**Verifikasi key benar-benar terenkripsi:**

```bash
ssh-keygen -y -f ~/.ssh/id_ed25519
```

- Diminta passphrase: key terlindungi.
- Langsung mencetak `ssh-ed25519 AAAA...` tanpa bertanya: key **tanpa passphrase**. Ganti dengan `ssh-keygen -p -f ~/.ssh/id_ed25519`.

PowerShell Windows: ganti `~/.ssh/id_ed25519` dengan `$env:USERPROFILE\.ssh\id_ed25519`.

### Langkah 3: Pasang public key di server (dari laptop)

Pada tahap ini login masih memakai **password server**, karena key belum terpasang.

**Linux / macOS / WSL:**
```bash
ssh-copy-id USER@SERVER_IP
```

**Windows PowerShell** (tidak punya `ssh-copy-id`):
```powershell
type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh USER@SERVER_IP "mkdir -p ~/.ssh && cat >> ~/.ssh/authorized_keys"
```

Perbaiki permission di server (SSH menolak memakai file ini kalau terlalu longgar):
```bash
chmod 700 ~/.ssh
chmod 600 ~/.ssh/authorized_keys
```

Cek isi file di server. Setiap key harus satu baris dan tidak ada karakter Windows (`^M`):
```bash
cat -A ~/.ssh/authorized_keys
```
Baris yang benar berakhir `$`, bukan `^M$`.

### Langkah 4: Tes login dengan key (di laptop)

```bash
ssh -o PasswordAuthentication=no USER@SERVER_IP
```

- Yang diminta adalah **passphrase key**, bukan password server.
- Kalau berhasil masuk, key bekerja. Lanjut ke bagian berikutnya.
- Pertama kali terhubung akan muncul fingerprint server dan pertanyaan `Are you sure...`. Ketik `yes`. Identitas server dicatat di `~/.ssh/known_hosts`, dan kamu akan diperingatkan kalau suatu saat berubah (mungkin server palsu).

---

## 3. Matikan login password

**Lakukan hanya setelah Langkah 4 berhasil**, dan setelah public key dari **semua perangkat** yang akan dipakai sudah terpasang di server.

### Edit konfigurasi (di server)

```bash
sudo nano /etc/ssh/sshd_config
```
Ubah atau tambahkan:
```
PasswordAuthentication no
PermitRootLogin no
```

| Pengaturan | Alasan |
|---|---|
| `PasswordAuthentication no` | Bot tidak bisa lagi menebak password, karena pintunya tidak ada |
| `PermitRootLogin no` | `root` pasti ada di setiap server sehingga jadi target utama. Masuk sebagai user biasa lalu pakai `sudo` |

### Jebakan: file override di Ubuntu

File di `/etc/ssh/sshd_config.d/*.conf` (misalnya `50-cloud-init.conf`) bisa menimpa pengaturanmu. Cek nilai yang **benar-benar berlaku**:

```bash
sudo sshd -T | grep -Ei "passwordauthentication|permitrootlogin"
```

Kalau masih `yes`, cari file penimpanya:
```bash
grep -ri "PasswordAuthentication" /etc/ssh/sshd_config /etc/ssh/sshd_config.d/
```

### Terapkan dengan aman

```bash
sudo sshd -t && sudo systemctl restart ssh
```
`sshd -t` mengecek sintaks dulu, jadi konfigurasi yang salah tidak sampai membuat SSH mati.

### Uji sebelum menutup sesi lama

1. **Jangan tutup** sesi SSH yang sedang terbuka.
2. Buka terminal **baru** di laptop dan login:
   ```bash
   ssh USER@SERVER_IP
   ```
3. Pastikan login password benar-benar ditolak:
   ```bash
   ssh -o PubkeyAuthentication=no USER@SERVER_IP
   ```
   Hasil yang diharapkan: `Permission denied (publickey)`.
4. Baru tutup sesi lama.

**Kenapa:** kalau konfigurasi salah dan semua sesi sudah ditutup, kamu terkunci dari server. Siapkan jalur cadangan (monitor + keyboard langsung ke server, atau konsol VPS).

---

## 4. Alias di `~/.ssh/config`

Supaya tidak mengetik panjang. Di laptop, buat atau edit `~/.ssh/config` (Windows: `C:\Users\<nama>\.ssh\config`):

```
Host homeserver
    HostName SERVER_IP
    User USER
    IdentityFile ~/.ssh/id_ed25519
```

Setelah itu cukup:
```bash
ssh homeserver
scp file.txt homeserver:~/
```

---

## 5. ssh-agent (opsional)

`ssh-agent` menyimpan key yang sudah terbuka di memori, sehingga passphrase cukup diketik sekali per sesi.

**Linux / macOS:**
```bash
eval "$(ssh-agent -s)"
ssh-add ~/.ssh/id_ed25519
```

**Windows:** layanan `ssh-agent` biasanya nonaktif. Gejala: `Error connecting to agent: No such file or directory`. Aktifkan lewat PowerShell sebagai **Administrator**:
```powershell
Set-Service ssh-agent -StartupType Automatic
Start-Service ssh-agent
```
Lalu di PowerShell biasa:
```powershell
ssh-add $env:USERPROFILE\.ssh\id_ed25519
```

Perintah agent:

| Perintah | Fungsi |
|---|---|
| `ssh-add -l` | Lihat key yang sedang tersimpan |
| `ssh-add -D` | Hapus semua key dari memori agent (file key tidak terhapus) |
| `ssh-add -d ~/.ssh/id_ed25519` | Hapus satu key dari agent |

Setelah mengganti passphrase, jalankan `ssh-add -D` supaya versi lama yang sudah terbuka tidak tetap dipakai.

---

## 6. Command berguna

### Mengelola key

| Tujuan | Command |
|---|---|
| Buat key baru | `ssh-keygen -t ed25519 -C "label"` |
| Ganti passphrase | `ssh-keygen -p -f ~/.ssh/id_ed25519` |
| Ganti passphrase + derivasi lebih kuat | `ssh-keygen -p -a 100 -f ~/.ssh/id_ed25519` |
| Tampilkan public key dari private key | `ssh-keygen -y -f ~/.ssh/id_ed25519` |
| Lihat fingerprint key | `ssh-keygen -l -f ~/.ssh/id_ed25519.pub` |
| Hapus entri server dari `known_hosts` | `ssh-keygen -R SERVER_IP` |

Passphrase **tidak bisa direset** kalau lupa. Satu-satunya jalan: buat key baru, pasang public key barunya ke server lewat jalur yang masih bisa dipakai, lalu hapus public key lama dari `authorized_keys`.

### Koneksi

| Tujuan | Command |
|---|---|
| Login | `ssh USER@SERVER_IP` |
| Login dengan port lain | `ssh -p 2222 USER@SERVER_IP` |
| Login dengan key tertentu | `ssh -i ~/.ssh/id_ed25519 USER@SERVER_IP` |
| Jalankan satu perintah lalu keluar | `ssh USER@SERVER_IP "docker compose ps"` |
| Debug koneksi (detail) | `ssh -v USER@SERVER_IP` (tambah `-vv` / `-vvv` untuk lebih rinci) |
| Paksa tanpa password (uji key) | `ssh -o PasswordAuthentication=no USER@SERVER_IP` |
| Paksa tanpa key (uji password ditolak) | `ssh -o PubkeyAuthentication=no USER@SERVER_IP` |
| Keluar dari sesi | `exit` atau `Ctrl+D` |

### Transfer file

```bash
# Laptop -> server
scp file.txt USER@SERVER_IP:~/
scp -r folder/ USER@SERVER_IP:~/folder/

# Server -> laptop
scp USER@SERVER_IP:~/file.txt .

# Sinkronisasi (hanya yang berubah). Linux/macOS/WSL
rsync -avz --progress folder/ USER@SERVER_IP:~/folder/
```

Catatan `rsync`: tanda `/` di akhir path sumber berpengaruh. `folder/` menyalin isinya, `folder` menyalin folder itu sendiri.

### Port forwarding (tunnel lewat SSH)

Mengakses layanan di server yang tidak terbuka ke jaringan, misalnya FileBrowser di `127.0.0.1:8080`:

```bash
ssh -L 9090:localhost:8080 USER@SERVER_IP
```
Lalu buka `http://localhost:9090` di browser laptop. Tutup sesi SSH untuk menghentikan tunnel.

### Di server: cek dan kelola layanan SSH

```bash
sudo systemctl status ssh              # status layanan
sudo systemctl restart ssh             # terapkan konfigurasi baru
sudo sshd -t                           # cek sintaks konfigurasi
sudo sshd -T                           # lihat konfigurasi yang benar-benar berlaku
sudo journalctl -u ssh -n 50           # 50 baris log terakhir
sudo journalctl -u ssh -f              # log live
last -a | head                         # riwayat login berhasil
sudo lastb | head                      # percobaan login gagal
who                                    # siapa yang sedang login
```

### Di server: cek key yang diizinkan

```bash
cat ~/.ssh/authorized_keys             # daftar public key yang boleh masuk
ls -la ~/.ssh                          # cek permission
```

Permission yang benar: folder `~/.ssh` = `700`, file `authorized_keys` = `600`.

---

## 7. Troubleshooting

| Gejala | Kemungkinan penyebab | Solusi |
|---|---|---|
| `Permission denied (publickey)` | Public key belum terpasang, permission salah, atau key yang dipakai berbeda | `ssh -v USER@SERVER_IP`, cek `authorized_keys` dan permission |
| Masih diminta password padahal key sudah terpasang | Permission `~/.ssh` / `authorized_keys` terlalu longgar | `chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys` |
| Password masih diterima setelah dimatikan | Override di `sshd_config.d/` atau belum restart | `sudo sshd -T \| grep passwordauthentication`, lalu restart |
| Passphrase lama masih diterima setelah diganti | Key lama masih tersimpan di agent | `ssh-add -D`, lalu coba lagi |
| `Error connecting to agent` | `ssh-agent` tidak berjalan (umum di Windows) | Aktifkan layanan (bagian 5), atau abaikan kalau tidak memakai agent |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | Server di-install ulang, IP dipakai perangkat lain, atau memang ada yang menyamar | Pastikan penyebabnya wajar, lalu `ssh-keygen -R SERVER_IP` |
| `Connection refused` | `sshd` tidak berjalan atau port salah | `sudo systemctl status ssh` di server |
| `Connection timed out` | IP salah, beda jaringan, atau firewall | Cek IP, `ping SERVER_IP`, `sudo ufw status` |
| Key di `authorized_keys` tidak terbaca | Karakter `^M` dari penyalinan Windows | `cat -A ~/.ssh/authorized_keys`, perbaiki jadi satu baris bersih |
| Lupa passphrase key | Tidak bisa dipulihkan | Buat key baru dan pasang ulang (lihat bagian 6) |
| Terkunci setelah password dimatikan | Public key belum terpasang di perangkat yang dipakai | Masuk lewat akses fisik/konsol, pasang key, atau aktifkan password sementara |

---

## 8. Checklist keamanan

- [ ] Private key punya **passphrase** (diuji dengan `ssh-keygen -y`)
- [ ] Private key dicadangkan di tempat aman (password manager atau media terenkripsi)
- [ ] Public key dari semua perangkat yang dipakai sudah terpasang di server
- [ ] Login dengan key berhasil dari terminal baru
- [ ] `PasswordAuthentication no` dan `PermitRootLogin no` aktif (dicek dengan `sshd -T`)
- [ ] Login password terbukti ditolak (`-o PubkeyAuthentication=no`)
- [ ] Ada jalur cadangan ke server (akses fisik atau konsol)
- [ ] Private key tidak pernah ada di Git, chat, atau email
- [ ] Satu key per perangkat, dan key perangkat yang hilang dihapus dari `authorized_keys`
- [ ] (Opsional) `fail2ban` terpasang untuk memblokir IP yang berulang gagal login

---

## 9. Langkah berikutnya: Cloudflare Tunnel

Setelah semua di atas beres, SSH bisa dijangkau dari luar jaringan lewat Cloudflare Tunnel:

1. Tambahkan `extra_hosts: - "host.docker.internal:host-gateway"` pada service `cloudflared` di `docker-compose.yml`.
2. Tambahkan Public Hostname bertipe **SSH** di tunnel (misalnya `ssh.domainmu.com`), dengan URL `host.docker.internal:22` atau IP lokal server yang sudah dikunci.
3. Pasang aplikasi Cloudflare Access di depannya.
4. Di laptop, pasang `cloudflared` lalu tambahkan di `~/.ssh/config`:
   ```
   Host ssh.domainmu.com
       ProxyCommand cloudflared access ssh --hostname %h
   ```
5. Uji dari luar jaringan (misalnya lewat hotspot HP): `ssh USER@ssh.domainmu.com`.

Detail langkah ini dicatat terpisah setelah bagian SSH key selesai diuji.
