#!/bin/bash

echo "Linting all RTL modules..."
echo "=============================="

MODULES=(
  "rtl/utils/reset_sync.v"
  "rtl/sensor_clock/sensor_clk_ctrl.v"
  "rtl/async_fifo/async_fifo.v"
  "rtl/pixel_capture/pixel_capture.v"
  "rtl/formatter/pixel_formatter.v"
  "rtl/spi_slave/spi_slave.v"
  "rtl/spi_slave/spi_tx_fifo.v"
  "rtl/reg_file/register_file.v"
  "rtl/interrupt/interrupt_ctrl.v"
  "rtl/i2c_master/i2c_master.v"
)

FAILED=0

for module in "${MODULES[@]}"; do
  echo ""
  echo "Linting $module..."
  if verilator --lint-only --Wno-EOFNEWLINE -Wall "$module" 2>&1 | grep -i "error\|warning"; then
    FAILED=$((FAILED + 1))
  else
    echo "  ✓ PASSED"
  fi
done

echo ""
echo "=============================="
echo "Linting top-level module..."
verilator --lint-only --Wno-EOFNEWLINE -Wall \
  rtl/utils/reset_sync.v \
  rtl/sensor_clock/sensor_clk_ctrl.v \
  rtl/async_fifo/async_fifo.v \
  rtl/pixel_capture/pixel_capture.v \
  rtl/formatter/pixel_formatter.v \
  rtl/spi_slave/spi_slave.v \
  rtl/spi_slave/spi_tx_fifo.v \
  rtl/reg_file/register_file.v \
  rtl/interrupt/interrupt_ctrl.v \
  rtl/i2c_master/i2c_master.v \
  rtl/mt9v034_camera_top.v 2>&1 | tail -30

echo ""
if [ $FAILED -eq 0 ]; then
  echo "✓ All modules passed linting!"
else
  echo "✗ $FAILED module(s) had issues"
fi
