`default_nettype none
// Vending machine FSM (Tiny Tapeout). Satuan uang: Rp1.000
// ui_in[1:0] kode barang (01=Rp3000, 10=Rp5000, 11=Rp7000, 00=tidak valid)
// ui_in[2] PILIH, [3] Rp1000, [4] Rp2000, [5] Rp5000, [6] LANJUT, [7] BATAL
// uo_out[6:0] 7-segment (g..a), uo_out[7] titik = digit puluhan
// uio_out[2:0] state, [3] barang keluar, [4] kembalian, [5] saldo kurang,
// uio_out[6] stok habis, [7] transaksi dibatalkan
module tt_um_lolibok_vending #(
    parameter [24:0] HOLD_CYCLES = 25'd20_000_000,  // 2 detik pada 10 MHz
    parameter integer DEB_BITS   = 16,              // sampel tombol tiap 6,5 ms
    parameter integer BLINK_BITS = 23               // ganti digit tiap 0,42 detik
)(
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    localparam [2:0] S_AWAL      = 3'b000,
                     S_SELECT    = 3'b001,
                     S_INPUT     = 3'b010,
                     S_VALIDASI  = 3'b011,
                     S_BARANG    = 3'b100,
                     S_KEMBALIAN = 3'b101;

    // ---- Tombol: sinkronisasi, debouncing, deteksi tepi naik ----
    reg [5:0] sync0, sync1, samp, stabil, prev;
    reg [DEB_BITS-1:0] deb_cnt;
    wire tick = &deb_cnt;
    wire [5:0] sama = ~(sync1 ^ samp);   // dua sampel berurutan sama

    always @(posedge clk) begin
        if (!rst_n) begin
            sync0 <= 6'd0; sync1 <= 6'd0; samp <= 6'd0;
            stabil <= 6'd0; prev <= 6'd0; deb_cnt <= {DEB_BITS{1'b0}};
        end else begin
            sync0   <= ui_in[7:2];
            sync1   <= sync0;
            deb_cnt <= deb_cnt + 1'b1;
            if (tick) begin
                samp   <= sync1;
                stabil <= (sama & sync1) | (~sama & stabil);
            end
            prev <= stabil;
        end
    end
    wire [5:0] press = stabil & ~prev;
    wire pilih  = press[0], u1000 = press[1], u2000 = press[2];
    wire u5000  = press[3], lanjut = press[4], batal = press[5];

    // ---- Data ----
    reg [2:0]  state;
    reg [1:0]  barang;
    reg [4:0]  saldo;
    reg        kurang, dibatalkan;
    reg [24:0] timer;
    reg [1:0]  stok1, stok2, stok3;      // stok awal 3 per barang

    function [4:0] harga_of(input [1:0] k);
        case (k)
            2'b01:   harga_of = 5'd3;
            2'b10:   harga_of = 5'd5;
            2'b11:   harga_of = 5'd7;
            default: harga_of = 5'd0;
        endcase
    endfunction

    wire [4:0] harga = harga_of(barang);
    wire tersedia = (ui_in[1:0] == 2'b01 && stok1 != 2'd0) ||
                    (ui_in[1:0] == 2'b10 && stok2 != 2'd0) ||
                    (ui_in[1:0] == 2'b11 && stok3 != 2'd0);

    wire [4:0] nominal = u5000 ? 5'd5 : u2000 ? 5'd2 : u1000 ? 5'd1 : 5'd0;
    wire [5:0] total   = {1'b0, saldo} + {1'b0, nominal};

    // ---- FSM ----
    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_AWAL; barang <= 2'd0; saldo <= 5'd0;
            kurang <= 1'b0; dibatalkan <= 1'b0; timer <= 25'd0;
            stok1 <= 2'd3; stok2 <= 2'd3; stok3 <= 2'd3;
        end else begin
            case (state)
                S_AWAL: begin
                    barang <= 2'd0; saldo <= 5'd0; timer <= 25'd0;
                    kurang <= 1'b0; dibatalkan <= 1'b0;
                    state  <= S_SELECT;
                end
                S_SELECT:
                    if (pilih && tersedia) begin   // barang valid
                        barang <= ui_in[1:0];
                        state  <= S_INPUT;
                    end
                S_INPUT: begin
                    if (nominal != 5'd0) begin
                        kurang <= 1'b0;
                        if (!total[5]) saldo <= total[4:0];
                    end
                    if (batal) begin
                        dibatalkan <= 1'b1;
                        state      <= S_KEMBALIAN;
                    end else if (lanjut)
                        state <= S_VALIDASI;
                end
                S_VALIDASI:
                    if (saldo >= harga) begin
                        kurang <= 1'b0;
                        state  <= S_BARANG;
                        case (barang)
                            2'b01:   stok1 <= stok1 - 2'd1;
                            2'b10:   stok2 <= stok2 - 2'd1;
                            default: stok3 <= stok3 - 2'd1;
                        endcase
                    end else begin
                        kurang <= 1'b1;
                        state  <= S_INPUT;
                    end
                S_BARANG:
                    if (timer >= HOLD_CYCLES - 25'd1) begin
                        timer <= 25'd0;
                        state <= S_KEMBALIAN;
                    end else timer <= timer + 25'd1;
                S_KEMBALIAN:
                    if (timer >= HOLD_CYCLES - 25'd1) begin
                        timer <= 25'd0;
                        state <= S_AWAL;
                    end else timer <= timer + 25'd1;
                default: state <= S_AWAL;
            endcase
        end
    end

    // ---- Tampilan 7-segment ----
    reg [4:0] nilai;
    always @(*) begin
        case (state)
            S_SELECT:    nilai = harga_of(ui_in[1:0]);
            S_INPUT,
            S_VALIDASI,
            S_BARANG:    nilai = saldo;
            S_KEMBALIAN: nilai = dibatalkan ? saldo : saldo - harga;
            default:     nilai = 5'd0;
        endcase
    end

    reg [BLINK_BITS:0] blink;
    reg [2:0] state_lama;
    always @(posedge clk) begin
        if (!rst_n) begin
            blink <= 0; state_lama <= S_AWAL;
        end else begin
            state_lama <= state;
            blink <= (state != state_lama) ? 0 : blink + 1'b1;
        end
    end

    wire [1:0] puluhan = (nilai >= 5'd30) ? 2'd3 : (nilai >= 5'd20) ? 2'd2 :
                         (nilai >= 5'd10) ? 2'd1 : 2'd0;
    wire [4:0] sisa    = (puluhan == 2'd3) ? nilai - 5'd30 :
                         (puluhan == 2'd2) ? nilai - 5'd20 :
                         (puluhan == 2'd1) ? nilai - 5'd10 : nilai;
    wire tampil_puluhan = (puluhan != 2'd0) && !blink[BLINK_BITS];
    wire [3:0] digit    = tampil_puluhan ? {2'b00, puluhan} : sisa[3:0];

    reg [6:0] seg;
    always @(*) begin
        case (digit)
            4'd0: seg = 7'b0111111;
            4'd1: seg = 7'b0000110;
            4'd2: seg = 7'b1011011;
            4'd3: seg = 7'b1001111;
            4'd4: seg = 7'b1100110;
            4'd5: seg = 7'b1101101;
            4'd6: seg = 7'b1111101;
            4'd7: seg = 7'b0000111;
            4'd8: seg = 7'b1111111;
            4'd9: seg = 7'b1101111;
            default: seg = 7'b0000000;
        endcase
    end

    wire habis = (state == S_SELECT) && (ui_in[1:0] != 2'b00) && !tersedia;

    assign uo_out  = {tampil_puluhan, seg};
    assign uio_out = {dibatalkan, habis, kurang,
                      state == S_KEMBALIAN, state == S_BARANG, state};
    assign uio_oe  = 8'hFF;

    wire _unused = &{ena, uio_in, sisa[4], 1'b0};
endmodule
