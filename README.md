## How it works

FSM enam state: AWAL, SELECT BARANG, INPUT UANG, VALIDASI, OUTPUT BARANG, OUTPUT KEMBALIAN.
Barang 01/10/11 berharga Rp3.000/Rp5.000/Rp7.000 dengan stok awal masing-masing 3.
Tombol memakai debouncing. Tombol batal mengembalikan seluruh saldo.
Tampilan 7-segment menunjukkan harga, saldo, atau kembalian dalam ribuan rupiah.
Untuk nilai 10 ke atas, puluhan (titik menyala) dan satuan tampil bergantian.

## How to test

Gunakan clock 10 MHz lalu reset. Atur `ui[1:0]`, tekan `ui[2]`, masukkan uang lewat `ui[3]` sampai `ui[5]`,
lalu tekan `ui[6]`, atau `ui[7]` untuk batal. Status tersedia di `uio[7:0]`.

## External hardware

Tombol dan display 7-segment (atau yang ada di demoboard Tiny Tapeout).
