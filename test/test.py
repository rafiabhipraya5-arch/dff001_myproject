import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


async def tekan(dut, bit, kode):
    dut.ui_in.value = kode | (1 << bit)
    await ClockCycles(dut.clk, 5)
    dut.ui_in.value = kode
    await ClockCycles(dut.clk, 5)


@cocotb.test()
async def test_vending(dut):
    cocotb.start_soon(Clock(dut.clk, 100, unit="ns").start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 5)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)

    kode = 0b10                      # barang Rp5.000
    await tekan(dut, 2, kode)        # pilih
    await tekan(dut, 4, kode)        # Rp2.000
    await tekan(dut, 6, kode)        # lanjut
    assert int(dut.uo_out.value) & 0b111 == 0b010
    assert (int(dut.uo_out.value) >> 5) & 1 == 1   # saldo kurang

    await tekan(dut, 5, kode)        # Rp5.000
    await tekan(dut, 6, kode)        # lanjut
    assert (int(dut.uo_out.value) >> 3) & 1 == 1   # barang keluar
