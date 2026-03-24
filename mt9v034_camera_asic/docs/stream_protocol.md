# Stream Protocol Specification

## Overview

The MT9V034 Camera ASIC streams frame data to the host via SPI slave interface. This document defines the SPI command protocol and frame streaming format.

## SPI Physical Layer

### Mode
- **SPI Mode**: 0 (CPOL=0, CPHA=0)
- **Bit Order**: MSB first
- **Max Clock**: 20 MHz
- **CS Polarity**: Active low

### Timing
```
         ___     ___     ___     ___     ___     ___
SCLK  __|   |___|   |___|   |___|   |___|   |___|   |___
      
CSN   \_____________________________________________/
      
MOSI  --< B7 >< B6 >< B5 >< B4 >< B3 >< B2 >< B1 >< B0 >--
      
MISO  ------< B7 >< B6 >< B5 >< B4 >< B3 >< B2 >< B1 >< B0 >
               ^Sample on rising edge
```

## Command Protocol

### Command Structure

Every SPI transaction begins with a command byte from the host (MOSI).

| Command | Name           | Description                                     |
|---------|----------------|-------------------------------------------------|
| 0x00    | STREAM_DATA    | Stream pixel data from TX FIFO                  |
| 0x10    | READ_REG       | Read register (followed by 1-byte address)      |
| 0x11    | WRITE_REG      | Write register (addr + 4-byte data)             |
| 0x20    | GET_STATUS     | Quick status query                              |
| 0xFF    | NOP            | No operation (idle)                             |

### Command: STREAM_DATA (0x00)

**Purpose**: Retrieve buffered pixel data from TX FIFO

**Transaction**:
```
Host sends:   [0x00] [dummy] [dummy] ... [dummy]
Device returns: [0x00] [byte0] [byte1] ... [byteN]
```

- Host continues clocking to retrieve all available data
- If TX FIFO empty, device returns `0x00` (underrun pattern)
- Recommended: Host monitors IRQ or polls STATUS register for frame events

### Command: READ_REG (0x10)

**Purpose**: Read 32-bit register

**Transaction**:
```
Host sends:   [0x10] [addr] [0x00] [0x00] [0x00] [0x00]
Device returns: [0x10] [0x00] [D31:24] [D23:16] [D15:8] [D7:0]
```

- Address byte selects register (see register map)
- Data returned big-endian (MSB first)

### Command: WRITE_REG (0x11)

**Purpose**: Write 32-bit register

**Transaction**:
```
Host sends:   [0x11] [addr] [D31:24] [D23:16] [D15:8] [D7:0]
Device returns: [0x11] [0x00] [0x00]   [0x00]   [0x00] [0x00]
```

- Address byte selects register
- Data written big-endian (MSB first)
- Write takes effect after CS de-assertion

### Command: GET_STATUS (0x20)

**Purpose**: Quick status check without full register read

**Transaction**:
```
Host sends:   [0x20] [0x00] [0x00]
Device returns: [0x20] [status] [fifo_level]
```

Status byte:
```
[7] = Frame active
[6] = TX FIFO not empty
[5] = TX FIFO almost full
[4] = Async FIFO overflow
[3] = Frame dropped
[2:0] = Reserved
```

FIFO level byte:
```
[7:0] = TX FIFO fill level / 2 (0-255 representing 0-510 bytes)
```

## Frame Streaming Format

### Frame Header

Each frame begins with a 12-byte header:

| Offset | Size | Field          | Type   | Description                        |
|--------|------|----------------|--------|------------------------------------|
| 0      | 2    | Magic          | uint16 | 0xCAFE (frame start marker)        |
| 2      | 1    | Version        | uint8  | Protocol version (0x01)            |
| 3      | 1    | Format         | uint8  | Pixel format (see below)           |
| 4      | 2    | Width          | uint16 | Frame width in pixels              |
| 6      | 2    | Height         | uint16 | Frame height in lines              |
| 8      | 4    | Frame Number   | uint32 | Sequential frame counter           |

All multi-byte fields are **big-endian**.

### Format Field

| Value | Name   | Description                          | Bytes/Pixel |
|-------|--------|--------------------------------------|-------------|
| 0x00  | RAW8   | 8-bit raw grayscale                  | 1           |
| 0x01  | RAW10  | 10-bit packed (4 pixels = 5 bytes)   | 1.25        |
| 0x02  | RAW16  | 16-bit zero-extended (debug mode)    | 2           |

### RAW8 Format

- Simplest format: one byte per pixel
- 10-bit sensor data truncated to 8-bit (upper 8 bits)
- Sequential raster scan order

**Example** (3×2 pixels):
```
Header: [CA FE 01 00 00 03 00 02 00 00 00 01]
Data:   [P00] [P01] [P02] [P10] [P11] [P12]
```

### RAW10 Format

- Efficient packing: 4 pixels in 5 bytes
- Byte 0-3: Upper 8 bits of pixels 0-3
- Byte 4: Lower 2 bits of each pixel, packed

**Packing Scheme**:
```
Pixel:  P0 = 10'b_AAAAAA_AAAA
        P1 = 10'b_BBBBBB_BBBB
        P2 = 10'b_CCCCCC_CCCC
        P3 = 10'b_DDDDDD_DDDD

Bytes:  [0] = AAAAAAAA
        [1] = BBBBBBBB
        [2] = CCCCCCCC
        [3] = DDDDDDDD
        [4] = DDCCBBAA  (2 LSBs of each)
```

**Example** (4 pixels: 0x3FF, 0x200, 0x100, 0x000):
```
Bytes: [FF] [80] [40] [00] [C3]
              └─ 0x200 = 10'b10_0000_0000 → upper=0x80, lower=2'b00
                               └─ Byte 4 = {2'b00, 2'b01, 2'b00, 2'b11} = 0b00_01_00_11 = 0x13
```

**Correction**: Byte 4 = 0b11_01_00_11 = 0xC3 (from LSBs of FF, 80, 40, 00 = 11, 00, 00, 00... reversed = 00, 00, 00, 11... no, packed as D3D2 C1C0 B1B0 A1A0)

Actual encoding:
- P0=0x3FF: bits [1:0] = 11
- P1=0x200: bits [1:0] = 00
- P2=0x100: bits [1:0] = 00
- P3=0x000: bits [1:0] = 00
- Byte4 = {P3[1:0], P2[1:0], P1[1:0], P0[1:0]} = {00, 00, 00, 11} = 0x03

**Corrected Example**:
```
Bytes: [FF] [80] [40] [00] [03]
```

- If frame width not multiple of 4, pad last group with zeros

### RAW16 Format

- Debug/diagnostic format
- Each pixel: 16-bit big-endian, upper 10 bits = pixel, lower 6 bits = 0
- Two bytes per pixel

**Example** (pixel value 0x3FF):
```
Bytes: [03] [FC]  (0x3FF << 6 = 0x03FC)
```

### Frame Payload

After header, pixel data follows in raster scan order:
- Top-left to top-right (row 0)
- Then row 1, row 2, ..., row (height-1)

**Total Frame Size**:
- RAW8: 12 + (width × height) bytes
- RAW10: 12 + ceil(width × height × 1.25) bytes
- RAW16: 12 + (width × height × 2) bytes

### End of Frame

No explicit EOF marker. Host determines end by byte count:
```
expected_bytes = 12 + (width * height * bytes_per_pixel)
```

### Multi-Frame Stream

Frames are back-to-back with no inter-frame gap:
```
[Header0] [Payload0] [Header1] [Payload1] [Header2] [Payload2] ...
```

Host uses magic bytes (0xCAFE) to detect frame boundaries.

## Host Software Flow

### Initialization

```python
# 1. Configure camera
write_reg(0x04, 0x00000000)  # Disable capture
write_reg(0x08, 0x00000000)  # Set RAW8 format, no crop
write_reg(0x04, 0x00000001)  # Enable capture

# 2. Configure sensor via I2C (separate transaction)
# ...

# 3. Arm capture
write_reg(0x04, 0x00000003)  # CAPTURE_EN | ARM
```

### Frame Capture Loop

```python
while True:
    # Wait for frame event (polling or IRQ)
    status = read_reg(0x20)  # STATUS register
    if status & 0x01:  # IN_FRAME flag
        # Start streaming
        spi_cs_low()
        spi_transfer(0x00)  # STREAM_DATA command
        
        # Read header
        header = spi_transfer_n(12)
        magic = (header[0] << 8) | header[1]
        
        if magic == 0xCAFE:
            version = header[2]
            fmt = header[3]
            width = (header[4] << 8) | header[5]
            height = (header[6] << 8) | header[7]
            frame_num = (header[8] << 24) | (header[9] << 16) | \
                        (header[10] << 8) | header[11]
            
            # Calculate payload size
            if fmt == 0:  # RAW8
                payload_size = width * height
            elif fmt == 1:  # RAW10
                payload_size = ceil(width * height * 1.25)
            elif fmt == 2:  # RAW16
                payload_size = width * height * 2
            
            # Read payload
            payload = spi_transfer_n(payload_size)
            
            process_frame(payload, width, height, fmt)
        
        spi_cs_high()
```

## Error Handling

### TX FIFO Underrun

**Symptom**: During STREAM_DATA, host reads more bytes than available

**Behavior**: Device returns 0x00 for each underrun byte

**Recovery**: 
- Host should track expected frame size
- Alternatively, monitor FIFO level via GET_STATUS

### Frame Drop

**Symptom**: Frame counter skips values

**Detection**:
```python
if received_frame_num != expected_frame_num:
    dropped_frames = received_frame_num - expected_frame_num
    log_warning(f"Dropped {dropped_frames} frames")
    expected_frame_num = received_frame_num
```

**Mitigation**:
- Increase SPI clock speed
- Reduce frame rate
- Reduce resolution
- Enable downsample or crop

### Malformed Header

**Symptom**: Magic bytes != 0xCAFE

**Recovery**:
- Flush TX FIFO (read until empty)
- Check STATUS register for overflow/drop flags
- Re-arm capture if needed

## Performance Considerations

### Bandwidth Requirements

**Example**: 752×480 @ 30 fps, RAW8
```
Data rate = 752 * 480 * 30 * 1 byte = 10.8 MB/s
SPI bitrate = 10.8 MB/s * 8 * 1.1 (overhead) = ~95 Mbps
Minimum SPI clock = 95 MHz (too high for this design)
```

**Practical Limits**:
- SPI @ 20 MHz → ~2 MB/s → 752×480 @ 5 fps (RAW8)
- For higher frame rates: crop, downsample, or use RAW10

### Latency

- Frame start to first byte available: ~20 µs (FIFO fill delay)
- TX FIFO capacity: 512 bytes → ~1-2 lines buffered
- Host should stream continuously to avoid frame drops

## Register Access During Streaming

**Safe**: Read-only registers (STATUS, COUNTERS)

**Unsafe**: Changing MODE or CONTROL during active frame
- Recommendation: Wait for frame end before reconfiguring

## Debug and Diagnostics

### Frame Header Inspection

Host can validate headers to ensure synchronization:
```python
assert magic == 0xCAFE, "Frame sync lost"
assert version == 0x01, "Protocol mismatch"
assert format in [0, 1, 2], "Invalid format"
assert width <= 752 and height <= 480, "Size out of range"
```

### Drop Counter Monitoring

```python
drop_count_prev = 0
while capturing:
    drop_count = read_reg(0x28)  # DROP_COUNTER
    if drop_count != drop_count_prev:
        print(f"Warning: {drop_count - drop_count_prev} frames dropped")
        drop_count_prev = drop_count
```

---

Document Version: 1.0
Last Updated: 2026-02-28
