`default_nettype none
// Vending machine FSM (Tiny Tapeout). Satuan uang: Rp1.000
// ui_in[1:0] kode barang (01=Rp3000, 10=Rp5000, 11=Rp7000, 00=tidak valid)
// ui_in[2]   tombol PILIH
// ui_in[3] Rp1000, ui_in[4] Rp2000, ui_in[5] Rp5000
// ui_in[6]   tombol LANJUT
// uo_out[2:0] state, [3] barang keluar, [4] kembalian valid,
// uo_out[5]   saldo kurang, [7:6] kode barang
// uio_out[4:0] nilai kembalian
module tt_um_lolibok_vending #(
    parameter [23:0] HOLD_CYCLES = 24'd10_000_000   // 1 detik pada 10 MHz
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

    // Sinkronisasi 2 flip-flop + deteksi tepi naik tombol (ui_in[6:2])
    reg [4:0] sync0, sync1, prev;
    always @(posedge clk) begin
        if (!rst_n) begin
            sync0 <= 5'd0; sync1 <= 5'd0; prev <= 5'd0;
        end else begin
            sync0 <= ui_in[6:2]; sync1 <= sync0; prev <= sync1;
        end
    end
    wire [4:0] press  = sync1 & ~prev;
    wire       pilih  = press[0];
    wire       u1000  = press[1];
    wire       u2000  = press[2];
    wire       u5000  = press[3];
    wire       lanjut = press[4];

    reg [2:0]  state;
    reg [1:0]  barang;
    reg [4:0]  saldo;
    reg        kurang;
    reg [23:0] timer;

    reg [4:0] harga;
    always @(*) begin
        case (barang)
            2'b01:   harga = 5'd3;
            2'b10:   harga = 5'd5;
            2'b11:   harga = 5'd7;
            default: harga = 5'd0;
        endcase
    end

    wire [4:0] nominal = u5000 ? 5'd5 : u2000 ? 5'd2 : u1000 ? 5'd1 : 5'd0;
    wire [5:0] total   = {1'b0, saldo} + {1'b0, nominal};

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_AWAL; barang <= 2'd0; saldo <= 5'd0;
            kurang <= 1'b0;  timer <= 24'd0;
        end else begin
            case (state)
                S_AWAL: begin
                    barang <= 2'd0; saldo <= 5'd0;
                    kurang <= 1'b0; timer <= 24'd0;
                    state  <= S_SELECT;
                end
                S_SELECT:
                    if (pilih && ui_in[1:0] != 2'b00) begin
                        barang <= ui_in[1:0];
                        state  <= S_INPUT;
                    end
                S_INPUT: begin
                    if (nominal != 5'd0) begin
                        kurang <= 1'b0;
                        if (!total[5]) saldo <= total[4:0];  // tolak jika > 31
                    end
                    if (lanjut) state <= S_VALIDASI;
                end
                S_VALIDASI:
                    if (saldo >= harga) begin
                        kurang <= 1'b0;
                        state  <= S_BARANG;
                    end else begin
                        kurang <= 1'b1;
                        state  <= S_INPUT;
                    end
                S_BARANG:
                    if (timer >= HOLD_CYCLES - 1) begin
                        timer <= 24'd0;
                        state <= S_KEMBALIAN;
                    end else timer <= timer + 24'd1;
                S_KEMBALIAN:
                    if (timer >= HOLD_CYCLES - 1) begin
                        timer <= 24'd0;
                        state <= S_AWAL;
                    end else timer <= timer + 24'd1;
                default: state <= S_AWAL;
            endcase
        end
    end

    wire       keluar    = (state == S_BARANG);
    wire       kembali   = (state == S_KEMBALIAN);
    wire [4:0] kembalian = kembali ? (saldo - harga) : 5'd0;

    assign uo_out  = {barang, kurang, kembali, keluar, state};
    assign uio_out = {3'b000, kembalian};
    assign uio_oe  = 8'h1F;

    wire _unused = &{ena, uio_in, ui_in[7], 1'b0};
endmodule
