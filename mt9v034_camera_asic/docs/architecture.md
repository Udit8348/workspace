# MT9V034 Camera ASIC - Detailed Architecture

## 1. System Overview

The MT9V034 Camera ASIC is a streaming video capture system designed for 130nm CMOS implementation. It interfaces with the MT9V034 image sensor and streams pixel data to a host via SPI without requiring external frame memory.

### Key Design Principles
- **Streaming Architecture**: No full-frame buffering, continuous data flow
- **Dual Clock Domain**: Clean separation between sensor and core domains
- **Drop-on-Overflow**: Frame dropping policy when bandwidth insufficient
- **Verification-Friendly**: Observable state, clean interfaces, testable CDC
- **Area-Efficient**: Minimal SRAM usage, optimized datapath

## 2. Clock and Reset Architecture

### Clock Domains

#### Primary Clock: CLK_CORE
- Source: External system clock input
- Typical frequency: 50-100 MHz (configurable)
- Drives: Core logic, SPI slave, formatter, register file

#### Secondary Clock: S_PIXCLK
- Source: MT9V034 sensor output
- Typical frequency: 27 MHz (depends on sensor configuration)
- Drives: Pixel capture front-end only

#### Generated Clock: S_SYSCLK_OUT
- Source: Programmable divider from CLK_CORE
- Frequency: Configurable via register (e.g., CLK_CORE/2, /4, /8)
- Purpose: Sensor master clock input

### Reset Architecture

```
External RST_N ──┐
                  │
                  v
         ┌─────────────────┐
         │  Reset Sync     │  RST_N (async assert,
         │  (CLK_CORE)     │  sync release)
         └────────┬────────┘
                  │
                  ├──> Core domain reset
                  │
         ┌────────v────────┐
         │  Reset Sync     │  S_RST_N (re-synchronized
         │  (S_PIXCLK)     │  to sensor clock)
         └─────────────────┘
                  │
                  └──> Sensor domain reset
```

**Reset Synchronizer Implementation**:
- Async assertion (immediate response to RST_N)
- Synchronous de-assertion (2-FF synchronizer)
- Separate synchronizers for each clock domain

## 3. Block-Level Architecture

### 3.1 Sensor Clock and Reset Controller

**Module**: `sensor_clk_ctrl`

**Purpose**: Generate programmable clock for sensor and manage reset sequencing

**Interfaces**:
```verilog
Inputs:
  - clk_core          // Core clock
  - rst_n             // System reset
  - clk_div[2:0]      // Clock divider setting
  - clk_enable        // Clock output enable
  
Outputs:
  - s_sysclk_out      // Sensor master clock
  - sensor_reset_n    // Sensor reset output
  - clk_locked        // Clock stable indicator
```

**Features**:
- Programmable clock divider (÷1, ÷2, ÷4, ÷8)
- Reset sequencing FSM (delay after clock stable)
- Clock enable control

### 3.2 Two-Wire Serial Master

**Module**: `i2c_master`

**Purpose**: I2C-compatible master for sensor register access

**Interfaces**:
```verilog
Inputs:
  - clk               // Core clock
  - rst_n             // Reset
  - cmd_valid         // Command valid
  - cmd_rw            // 0=write, 1=read
  - cmd_addr[6:0]     // I2C device address
  - cmd_reg[15:0]     // Register address
  - cmd_data[15:0]    // Write data
  
Outputs:
  - cmd_ready         // Ready for command
  - rsp_valid         // Response valid
  - rsp_data[15:0]    // Read data
  - rsp_error         // Transaction error
  
Inouts:
  - sda               // I2C data line
  - scl               // I2C clock line
```

**Features**:
- Standard I2C protocol support
- Configurable clock rate
- 16-bit register addressing (MT9V034 compatible)
- Optional auto-initialization ROM

### 3.3 Pixel Capture Front-End

**Module**: `pixel_capture`

**Purpose**: Capture pixel data in sensor clock domain and generate stream tokens

**Interfaces**:
```verilog
Inputs:
  - s_pixclk          // Sensor pixel clock
  - s_rst_n           // Sensor domain reset
  - s_frame_valid     // Frame valid from sensor
  - s_line_valid      // Line valid from sensor
  - s_dout[9:0]       // Pixel data from sensor
  - capture_enable    // Global capture enable (CDC sync'd)
  - fifo_almost_full  // Back-pressure from FIFO
  
Outputs:
  - fifo_wr_en        // Write enable to async FIFO
  - fifo_wr_data[15:0] // Data to async FIFO
  - frame_active      // Frame in progress indicator
  - line_count[9:0]   // Current line number
  - pixel_count[10:0] // Current pixel in line
```

**Token Format** (16-bit):
```
Type               | Encoding
-------------------|------------------
SOF (Start Frame)  | 0xF000 | line_cnt[11:0]
SOL (Start Line)   | 0xE000 | line_num[11:0]
PIXEL DATA         | 0x0xxx (10-bit pixel in [9:0])
EOL (End Line)     | 0xD000 | pixel_cnt[11:0]
EOF (End Frame)    | 0xC000 | frame_cnt[11:0]
```

**Behavior**:
- Sample `s_dout` when both `s_frame_valid` and `s_line_valid` are high
- Generate SOF at first valid pixel of frame
- Generate SOL at start of each line
- Generate EOL/EOF tokens at end of line/frame
- Monitor `fifo_almost_full` and drop frame if overflow imminent

### 3.4 Async FIFO (CDC)

**Module**: `async_fifo`

**Purpose**: Safe clock domain crossing with Gray-code pointers

**Parameters**:
```verilog
parameter DATA_WIDTH = 16;
parameter ADDR_WIDTH = 10;  // 1024 entries
```

**Interfaces**:
```verilog
// Write side (sensor clock domain)
Inputs:
  - wr_clk
  - wr_rst_n
  - wr_en
  - wr_data[DATA_WIDTH-1:0]
Outputs:
  - wr_full
  - wr_almost_full     // Programmable threshold
  - wr_count[ADDR_WIDTH:0]

// Read side (core clock domain)
Inputs:
  - rd_clk
  - rd_rst_n
  - rd_en
Outputs:
  - rd_data[DATA_WIDTH-1:0]
  - rd_empty
  - rd_almost_empty
  - rd_count[ADDR_WIDTH:0]
```

**Features**:
- Gray-code pointer synchronization
- Dual-port SRAM storage
- Configurable almost-full/empty thresholds
- Async reset handling
- No metastability on full/empty flags

**Implementation Notes**:
- Write pointer in write domain, read pointer in read domain
- Pointers synchronized via 2-stage Gray-code synchronizers
- Full condition: write pointer catches read pointer
- Empty condition: read pointer catches write pointer

### 3.5 Formatter / Packer

**Module**: `pixel_formatter`

**Purpose**: Convert token stream to output format with optional crop/downsample

**Interfaces**:
```verilog
Inputs:
  - clk
  - rst_n
  - token_valid        // From async FIFO read
  - token_data[15:0]   // Token/pixel data
  - output_format[1:0] // 0=RAW8, 1=RAW10, 2=RAW16
  - crop_enable
  - crop_x0[9:0], crop_y0[9:0]
  - crop_x1[9:0], crop_y1[9:0]
  - downsample_enable  // Simple ÷2 in each dimension
  
Outputs:
  - token_ready        // Read from FIFO
  - out_valid          // Output byte valid
  - out_data[7:0]      // Output byte stream
  - out_sof            // Start of frame
  - out_eof            // End of frame
  - frame_width[15:0]  // Actual output width
  - frame_height[15:0] // Actual output height
```

**Format Conversions**:

1. **RAW8**: Take upper 8 bits of 10-bit pixel
2. **RAW10**: Pack 4 pixels into 5 bytes
   ```
   Byte 0: P0[9:2]
   Byte 1: P1[9:2]
   Byte 2: P2[9:2]
   Byte 3: P3[9:2]
   Byte 4: P3[1:0] | P2[1:0] | P1[1:0] | P0[1:0]
   ```
3. **RAW16**: Zero-extend to 16-bit (2 bytes per pixel, big-endian)

**Crop Operation**:
- Check each pixel coordinate against crop window
- Only pass pixels within [x0:x1, y0:y1]
- Update frame dimensions accordingly

**Downsample Operation**:
- Simple 2x2 decimation (skip odd rows and columns)
- Halve frame dimensions

### 3.6 SPI Slave with TX FIFO

**Module**: `spi_slave`

**Purpose**: SPI slave interface for register access and data streaming

**SPI Mode**: Mode 0 (CPOL=0, CPHA=0)

**Interfaces**:
```verilog
// SPI Interface
Inputs:
  - h_sclk            // SPI clock
  - h_csn             // Chip select (active low)
  - h_mosi            // Master out, slave in
Outputs:
  - h_miso            // Master in, slave out

// Internal Interface (core clock domain)
Inputs:
  - clk               // Core clock
  - rst_n
  - tx_data[7:0]      // Data to transmit
  - tx_valid          // TX data valid
Outputs:
  - tx_ready          // Ready for TX data
  - rx_data[7:0]      // Received data
  - rx_valid          // RX data valid
```

**Command Protocol**:

First byte (command):
```
0x00: Stream data (return TX FIFO contents)
0x10: Read register (followed by 1-byte address)
0x11: Write register (followed by 1-byte address, 4-byte data)
0xFF: Status query
```

**Module**: `spi_tx_fifo`

Small synchronous FIFO buffering formatted output stream.

**Parameters**:
```verilog
parameter DEPTH = 512;  // 512 bytes
```

### 3.7 Register File

**Module**: `register_file`

**Purpose**: Memory-mapped configuration and status registers

**Interfaces**:
```verilog
Inputs:
  - clk
  - rst_n
  - reg_addr[7:0]     // Register address
  - reg_wr_en         // Write enable
  - reg_wr_data[31:0] // Write data
  - reg_rd_en         // Read enable
  
  // Status inputs from various blocks
  - frame_active
  - fifo_overflow
  - frame_count[31:0]
  - drop_count[31:0]
  
Outputs:
  - reg_rd_data[31:0] // Read data
  - reg_rd_valid
  
  // Control outputs to various blocks
  - capture_enable
  - arm_capture
  - soft_reset
  - output_format[1:0]
  - crop_enable
  - crop_x0[9:0], crop_y0[9:0]
  - crop_x1[9:0], crop_y1[9:0]
  - downsample_enable
```

**Register Map**:

| Offset | Name            | Access | Reset      | Description                                    |
|--------|-----------------|--------|------------|------------------------------------------------|
| 0x00   | ID              | RO     | 0x9V034001 | Device ID (MT9V034 interface v1)              |
| 0x04   | CONTROL         | RW     | 0x00000000 | [0]=CAPTURE_EN, [1]=ARM, [2]=SOFT_RESET       |
| 0x08   | MODE            | RW     | 0x00000000 | [1:0]=OUT_FMT, [2]=CROP_EN, [3]=DOWNSAMPLE_EN |
| 0x0C   | CROP_X0         | RW     | 0x00000000 | Crop window X start [9:0]                     |
| 0x10   | CROP_Y0         | RW     | 0x00000000 | Crop window Y start [9:0]                     |
| 0x14   | CROP_X1         | RW     | 0x000002EF | Crop window X end [9:0] (default 751)         |
| 0x18   | CROP_Y1         | RW     | 0x000001DF | Crop window Y end [9:0] (default 479)         |
| 0x1C   | RESERVED        | -      | -          |                                                |
| 0x20   | STATUS          | RO     | 0x00000000 | [0]=IN_FRAME, [1]=OVERFLOW, [2]=FRAME_DROPPED |
| 0x24   | FRAME_COUNTER   | RO     | 0x00000000 | Total frames captured                         |
| 0x28   | DROP_COUNTER    | RO     | 0x00000000 | Total frames dropped                          |
| 0x2C   | FIFO_LEVEL      | RO     | 0x00000000 | Current async FIFO fill level                 |
| 0x30   | IRQ_ENABLE      | RW     | 0x00000000 | Interrupt enable mask                         |
| 0x34   | IRQ_STATUS      | RW1C   | 0x00000000 | Interrupt status (write 1 to clear)           |

### 3.8 Interrupt Unit

**Module**: `interrupt_ctrl`

**Purpose**: Generate interrupts for frame events and errors

**Interfaces**:
```verilog
Inputs:
  - clk
  - rst_n
  - irq_enable[7:0]   // Enable mask
  - frame_start       // SOF event
  - frame_end         // EOF event
  - fifo_almost_full  // FIFO watermark
  - fifo_overflow     // FIFO overflow
  - frame_dropped     // Frame drop event
  
Outputs:
  - irq_status[7:0]   // Latched interrupt sources
  - irq_output        // Combined IRQ to host
```

**IRQ Bit Mapping**:
```
[0] = Frame start
[1] = Frame end
[2] = FIFO almost full
[3] = FIFO overflow
[4] = Frame dropped
[5] = Reserved
[6] = Reserved
[7] = Reserved
```

**Behavior**:
- Edge-sensitive interrupt capture
- Level output to host (active high)
- Write-1-to-clear status bits

## 4. Data Flow

### Normal Operation Flow

```
1. Host configures camera via SPI register writes:
   - Set output format (RAW8/RAW10/RAW16)
   - Configure crop window (optional)
   - Enable capture

2. Host sends I2C commands to MT9V034 sensor:
   - Configure resolution, frame rate, exposure
   - Start streaming

3. Sensor begins outputting frames:
   - Assert S_FRAME_VALID at start of frame
   - Assert S_LINE_VALID during active lines
   - Output pixels on S_DOUT[9:0] at S_PIXCLK rate

4. Pixel Capture samples data:
   - Generate token stream (SOF/SOL/pixels/EOL/EOF)
   - Write to async FIFO

5. Formatter reads from FIFO:
   - Apply crop/downsample if enabled
   - Convert to selected output format
   - Generate frame header
   - Write to TX FIFO

6. Host reads data via SPI:
   - Send 0x00 (stream) command
   - Clock out data bytes from TX FIFO
   - Parse frame header and pixel data

7. Interrupt (optional):
   - IRQ asserted on frame start/end
   - Host can synchronize reads to frame boundaries
```

### Frame Drop Scenario

```
If TX FIFO cannot be emptied fast enough:
  1. Async FIFO fill level rises
  2. wr_almost_full asserts to pixel capture
  3. Pixel capture sets drop flag at next EOF
  4. Current frame completes normally
  5. Next frame: SOF detected but capture disabled
  6. Entire next frame dropped until FIFO has space
  7. DROP_COUNTER incremented
  8. Frame drop interrupt fires (if enabled)
```

## 5. Timing Analysis

### Critical Paths

1. **Pixel Capture Path** (S_PIXCLK domain):
   - Input register → token generation → FIFO write
   - Must meet setup/hold for FIFO write
   - Estimated: < 10 ns (100 MHz capable)

2. **FIFO Read Path** (CLK_CORE domain):
   - FIFO read → format conversion → TX FIFO write
   - RAW10 packing is critical path
   - Estimated: < 15 ns (66 MHz capable)

3. **SPI Interface** (H_SCLK domain):
   - External SPI clock, no timing constraints imposed
   - Synchronizer latency to core domain

### Clock Domain Crossings

All CDC points:
1. **Control signals**: Core → Sensor domain (enable, config)
   - Method: 2-FF synchronizer
2. **Pixel data**: Sensor → Core domain
   - Method: Async FIFO with Gray-code pointers
3. **Status signals**: Sensor → Core domain (frame_active)
   - Method: 2-FF synchronizer
4. **SPI to Core**: H_SCLK → CLK_CORE
   - Method: Handshake protocol with synchronizers

## 6. Memory Requirements

### SRAM Blocks

1. **Async FIFO**: 1024 × 16-bit = 16 Kbit = 2 KB
2. **SPI TX FIFO**: 512 × 8-bit = 4 Kbit = 512 bytes
3. **Register File**: 64 × 32-bit = 2 Kbit = 256 bytes
4. **I2C Init ROM** (optional): 128 × 16-bit = 2 Kbit = 256 bytes

**Total SRAM**: ~20 Kbit (~2.6 KB)

## 7. Power Optimization

### Clock Gating
- Gate S_PIXCLK path when capture disabled
- Gate formatter when no data in FIFO
- Gate SPI TX FIFO when empty

### Data Gating
- Zero pixel data bus when LINE_VALID low
- Disable counter increments when inactive

### FSM Encoding
- Gray encoding for low-power state machines
- One-hot for performance-critical FSMs

## 8. Design for Test (DFT)

### Scan Chain Readiness
- All state registers in single clock domain
- Avoid asynchronous feedback
- Test mode bypass for CDC

### Observability
- Export internal counters to registers
- Status flags for all major blocks
- Debug mode with raw token access

### BIST
- FIFO memory BIST (optional)
- Pattern generator for self-test

## 9. Verification Strategy

### Block-Level Tests
- Each module verified standalone
- Directed tests for corner cases
- Random stimulus for FIFOs

### Integration Tests
- End-to-end with sensor model
- Various frame sizes and formats
- Back-pressure and overflow scenarios
- CDC stress testing

### Coverage Metrics
- Code coverage > 95%
- FSM state coverage 100%
- Toggle coverage on interfaces > 90%
- Functional coverage for protocols

## 10. Future Enhancements (Beyond v1)

- On-chip frame buffer option
- Multi-frame ping-pong buffering
- Basic ISP functions (scaling, color correction)
- Parallel SPI or faster serial interface
- Multi-sensor support
- Hardware timestamp insertion
- Low-power modes

---

Document Version: 1.0
Last Updated: 2026-02-28
