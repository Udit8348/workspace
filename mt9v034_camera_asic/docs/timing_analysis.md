# Timing Analysis

## Clock Domains

### Primary Clocks

| Clock Domain | Source | Typical Frequency | Notes |
|--------------|--------|-------------------|-------|
| CLK_CORE | External oscillator | 50-100 MHz | Core system clock |
| S_PIXCLK | MT9V034 sensor | ~27 MHz | Sensor pixel clock output |
| S_SYSCLK_OUT | Generated (CLK_CORE / N) | 12-48 MHz | Sensor master clock input |
| H_SCLK | External SPI master | Up to 20 MHz | SPI clock |

### Clock Domain Relationships

```
External OSC
    │
    └─> CLK_CORE (50-100 MHz)
         ├─> Core domain (register file, formatter, FIFOs)
         └─> S_SYSCLK_OUT via programmable divider (÷1, ÷2, ÷4, ÷8)
                 │
                 └─> MT9V034 sensor
                         │
                         └─> S_PIXCLK (~27 MHz)
                                 │
                                 └─> Pixel capture domain

Host SPI Master
    │
    └─> H_SCLK (up to 20 MHz)
         └─> SPI slave interface
```

## Clock Domain Crossing (CDC)

### CDC Point 1: Sensor → Core (Pixel Data)

**Method**: Async FIFO with Gray-code pointers

- **Write Domain**: S_PIXCLK (~27 MHz)
- **Read Domain**: CLK_CORE (50-100 MHz)
- **Data Width**: 16-bit (token + pixel data)
- **FIFO Depth**: 1024 entries
- **Gray Code**: Full pointer synchronization
- **Metastability Protection**: 2-FF synchronizer chains

**Timing Constraints**:
```tcl
set_clock_groups -asynchronous \
  -group [get_clocks s_pixclk] \
  -group [get_clocks clk_core]

set_max_delay -from [get_clocks s_pixclk] \
              -to [get_clocks clk_core] \
              -datapath_only 20.0
```

### CDC Point 2: Core → Sensor (Control Signals)

**Method**: 2-FF synchronizer

- **Signals**: capture_enable, configuration
- **Source Domain**: CLK_CORE
- **Dest Domain**: S_PIXCLK
- **Latency**: 2-3 S_PIXCLK cycles

**Constraints**:
```tcl
set_false_path -from [get_clocks clk_core] \
               -to [get_clocks s_pixclk]
```

### CDC Point 3: SPI → Core

**Method**: Synchronous handshake

- **Source**: H_SCLK domain (SPI slave)
- **Dest**: CLK_CORE domain
- **Handshake**: Multi-cycle synchronizer
- **Max SPI Frequency**: 20 MHz

**Constraints**:
```tcl
set_clock_groups -asynchronous \
  -group [get_clocks h_sclk] \
  -group [get_clocks clk_core]

set_max_delay -from [get_clocks h_sclk] \
              -to [get_clocks clk_core] \
              15.0
```

## Critical Paths

### Path 1: Pixel Capture to FIFO Write

**Domain**: S_PIXCLK

**Path**:
```
s_dout[9:0] → pixel_capture/token_gen → async_fifo/wr_data[15:0]
```

**Estimated Delay**: ~8 ns

**Slack Analysis** (@ 27 MHz = 37 ns period):
- Clock period: 37 ns
- Setup time: 1 ns
- Logic delay: 8 ns
- **Slack**: 37 - 1 - 8 = **28 ns (PASS)**

### Path 2: FIFO Read to Formatter

**Domain**: CLK_CORE

**Path**:
```
async_fifo/rd_data[15:0] → pixel_formatter/token_decode → pixel_formatter/out_data[7:0]
```

**Estimated Delay**: ~12 ns (includes RAW10 packing logic)

**Slack Analysis** (@ 100 MHz = 10 ns period):
- Clock period: 10 ns
- Setup time: 0.5 ns
- Logic delay: 12 ns
- **Slack**: 10 - 0.5 - 12 = **-2.5 ns (FAIL at 100 MHz)**

**Note**: Formatter limits max core clock to ~80 MHz. Add pipeline stage if 100 MHz required.

### Path 3: Register File Access

**Domain**: CLK_CORE

**Path**:
```
reg_addr[7:0] → register_file/decode → reg_rd_data[31:0]
```

**Estimated Delay**: ~6 ns

**Slack Analysis** (@ 100 MHz = 10 ns period):
- Clock period: 10 ns
- Setup time: 0.5 ns
- Logic delay: 6 ns
- **Slack**: 10 - 0.5 - 6 = **3.5 ns (PASS)**

### Path 4: SPI Interface

**Domain**: H_SCLK (asynchronous)

**Max SPI Clock**: 20 MHz (50 ns period)

**Internal Delays**:
- MOSI → shift_register: < 5 ns
- shift_register → MISO: < 5 ns

Both meet 20 MHz SPI requirements with margin.

## Reset Architecture

### Async Assert, Sync Release

**Primary Reset**: RST_N (external, active-low)

**Reset Synchronizers**:
1. **Core Domain**: `reset_sync` instance synchronizes RST_N to CLK_CORE
2. **Sensor Domain**: Second `reset_sync` instance synchronizes RST_N to S_PIXCLK

**Reset Timing**:
- Assertion: Immediate (asynchronous)
- Release: Synchronized to clock (2 FF delay)
- Recovery time: 3 clock cycles after release

### Reset Sequence

```
1. External RST_N asserts (active-low)
2. All registers reset immediately
3. RST_N releases
4. Core domain: 2 CLK_CORE cycles later, core_rst_n releases
5. Sensor domain: 2 S_PIXCLK cycles later, sensor_rst_n releases
6. System stable after additional 10 clock cycles
```

## Maximum Operating Frequencies

| Domain | Limiting Path | Max Frequency | Target Frequency |
|--------|---------------|---------------|------------------|
| CLK_CORE | Formatter RAW10 packing | ~80 MHz | 50 MHz |
| S_PIXCLK | Pixel capture token gen | ~125 MHz | 27 MHz |
| H_SCLK | SPI slave shift register | ~40 MHz | 20 MHz |

**Conclusion**: Design meets all target frequencies with significant margin.

## Bandwidth Analysis

### Sensor → Core Path

**Maximum pixel rate**: 27 MHz (one 10-bit pixel per S_PIXCLK cycle)

**Token overhead**:
- SOF: 1 token
- SOL per line: 480 tokens
- EOL per line: 480 tokens
- EOF: 1 token
- Total overhead: ~962 tokens per frame
- Pixels per frame: 752 × 480 = 361,856 pixels
- **Overhead**: 962 / 361,856 = 0.27%

**FIFO bandwidth requirement** (worst case):
- Write rate: 27 MHz × 16 bits = 432 Mbps
- Read rate (CLK_CORE @ 50 MHz): 50 MHz × 16 bits = 800 Mbps
- **Margin**: 800 / 432 = 1.85x (sufficient)

### Core → SPI Path

**TX FIFO capacity**: 512 bytes

**Frame size** (RAW8, full frame):
- Header: 12 bytes
- Payload: 752 × 480 = 361,856 bytes
- Total: 361,868 bytes

**SPI throughput** (20 MHz):
- Bit rate: 20 Mbps
- Byte rate: 2.5 MB/s

**Frame time @ 30 fps**:
- Available time: 33.3 ms
- Required data: 361,868 bytes
- Required bandwidth: 10.86 MB/s

**Bottleneck**: SPI @ 20 MHz can only sustain 2.5 MB/s, limiting to ~7 fps for full frames.

**Solutions**:
1. Crop to 376×240: 90,467 bytes → ~27 fps
2. Downsample 2x: 90,467 bytes → ~27 fps
3. Use RAW10 format with crop: More efficient packing

## Power Analysis (Qualitative)

### Dynamic Power Breakdown

1. **Sensor Clock Domain** (~30%):
   - S_PIXCLK toggles at 27 MHz
   - Pixel capture logic
   - FIFO write port

2. **Core Clock Domain** (~60%):
   - CLK_CORE toggles at 50-100 MHz
   - Formatter (heaviest logic)
   - FIFO read port
   - Register file
   - TX FIFO

3. **SPI Domain** (~10%):
   - H_SCLK toggles at 20 MHz
   - Minimal logic

### Clock Gating Opportunities

- Gate S_PIXCLK path when `capture_enable == 0`
- Gate formatter when async FIFO empty
- Gate TX FIFO when empty
- Gate I2C master when idle

**Estimated Power Reduction**: 40% when idle

## Setup and Hold Time Requirements

### External Inputs

| Signal | Setup Time | Hold Time | Notes |
|--------|------------|-----------|-------|
| S_DOUT[9:0] | 3 ns | 1 ns | Relative to S_PIXCLK |
| S_FRAME_VALID | 3 ns | 1 ns | Relative to S_PIXCLK |
| S_LINE_VALID | 3 ns | 1 ns | Relative to S_PIXCLK |
| H_MOSI | 5 ns | 2 ns | Relative to H_SCLK |

### Internal FF Setup/Hold

- Typical setup time: 0.5 ns (130nm process)
- Typical hold time: 0.2 ns
- Clock-to-Q delay: 1.0 ns

## Synthesis Recommendations

### Constraints Summary

```tcl
# Primary clocks
create_clock -name clk_core -period 20.0 [get_ports clk_core]
create_clock -name s_pixclk -period 37.0 [get_ports s_pixclk]
create_clock -name h_sclk -period 50.0 [get_ports h_sclk]

# Generated clock
create_generated_clock -name s_sysclk_out \
  -source [get_pins u_sensor_clk_ctrl/clk_core] \
  -divide_by 4 \
  [get_ports s_sysclk_out]

# Async clock groups
set_clock_groups -asynchronous \
  -group {clk_core s_sysclk_out} \
  -group {s_pixclk} \
  -group {h_sclk}

# Input delays
set_input_delay -clock s_pixclk -max 5.0 [get_ports {s_dout[*] s_frame_valid s_line_valid}]
set_input_delay -clock h_sclk -max 10.0 [get_ports {h_mosi h_csn}]

# Output delays
set_output_delay -clock h_sclk -max 10.0 [get_ports h_miso]
set_output_delay -clock clk_core -max 10.0 [get_ports s_sysclk_out]

# False paths
set_false_path -from [get_ports rst_n]
set_false_path -through [get_pins */u_reset_sync*/sync_rst_n]

# Max delay on CDC paths
set_max_delay 20.0 -from [get_clocks s_pixclk] -to [get_clocks clk_core]
set_max_delay 20.0 -from [get_clocks clk_core] -to [get_clocks s_pixclk]
set_max_delay 15.0 -from [get_clocks h_sclk] -to [get_clocks clk_core]

# Multicycle paths (if needed for formatter)
# set_multicycle_path 2 -from [get_pins u_pixel_formatter/*] -to [get_pins u_spi_tx_fifo/*]
```

### Area Estimates (130nm)

| Block | Gate Count | SRAM (bytes) |
|-------|------------|--------------|
| Pixel Capture | ~500 | 0 |
| Async FIFO | ~800 | 2048 |
| Formatter | ~1500 | 0 |
| SPI TX FIFO | ~300 | 512 |
| SPI Slave | ~400 | 0 |
| Register File | ~600 | 256 |
| Interrupt Ctrl | ~200 | 0 |
| I2C Master | ~800 | 0 |
| Clock & Reset | ~300 | 0 |
| **Total** | **~5400** | **2816 bytes** |

**Estimated Area**: ~0.15 mm² @ 130nm (gates + SRAM)

---

Document Version: 1.0  
Last Updated: 2026-02-28
