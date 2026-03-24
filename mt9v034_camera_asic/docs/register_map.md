# Register Map

## Overview

The MT9V034 Camera ASIC contains a set of memory-mapped registers for configuration and status monitoring. Registers are accessed via SPI commands (READ_REG 0x10, WRITE_REG 0x11).

## Register Summary

| Address | Name            | Access | Reset Value | Description                          |
|---------|-----------------|--------|-------------|--------------------------------------|
| 0x00    | ID              | RO     | 0x9V034001  | Device identification                |
| 0x04    | CONTROL         | RW     | 0x00000000  | Control register                     |
| 0x08    | MODE            | RW     | 0x00000000  | Mode configuration                   |
| 0x0C    | CROP_X0         | RW     | 0x00000000  | Crop window X start                  |
| 0x10    | CROP_Y0         | RW     | 0x00000000  | Crop window Y start                  |
| 0x14    | CROP_X1         | RW     | 0x000002EF  | Crop window X end (751)              |
| 0x18    | CROP_Y1         | RW     | 0x000001DF  | Crop window Y end (479)              |
| 0x1C    | RESERVED        | -      | -           | Reserved for future use              |
| 0x20    | STATUS          | RO     | 0x00000000  | Status register                      |
| 0x24    | FRAME_COUNTER   | RO     | 0x00000000  | Frame capture counter                |
| 0x28    | DROP_COUNTER    | RO     | 0x00000000  | Frame drop counter                   |
| 0x2C    | FIFO_LEVEL      | RO     | 0x00000000  | Async FIFO fill level                |
| 0x30    | IRQ_ENABLE      | RW     | 0x00000000  | Interrupt enable mask                |
| 0x34    | IRQ_STATUS      | RW1C   | 0x00000000  | Interrupt status (write 1 to clear)  |
| 0x38    | CLK_DIV         | RW     | 0x00000002  | Sensor clock divider                 |
| 0x3C    | FIFO_THRESHOLD  | RW     | 0x00000300  | Async FIFO almost-full threshold     |

**Access Types**:
- **RO**: Read Only
- **RW**: Read/Write
- **RW1C**: Read/Write-1-to-Clear (write 1 to clear bit, write 0 has no effect)

## Detailed Register Descriptions

---

### 0x00 - ID (Read Only)

**Device Identification Register**

| Bits  | Name    | Access | Reset      | Description           |
|-------|---------|--------|------------|-----------------------|
| 31:0  | DEV_ID  | RO     | 0x9V034001 | Device ID             |

**Reset Value**: `0x9V034001` (ASCII-like "9V034" + version "001")

**Description**: Static identification value for software to verify correct device.

---

### 0x04 - CONTROL (Read/Write)

**Control Register**

| Bits  | Name          | Access | Reset | Description                           |
|-------|---------------|--------|-------|---------------------------------------|
| 31:3  | RESERVED      | -      | 0     | Reserved, read as 0                   |
| 2     | SOFT_RESET    | RW     | 0     | Software reset (self-clearing)        |
| 1     | ARM           | RW     | 0     | Arm capture                           |
| 0     | CAPTURE_EN    | RW     | 0     | Capture enable                        |

**Bit Descriptions**:

- **SOFT_RESET [2]**: 
  - Write 1 to initiate software reset
  - Resets all registers to default except ID
  - Self-clears to 0 after reset complete
  - Does not reset frame/drop counters (use for debugging)

- **ARM [1]**:
  - Must be set to 1 (along with CAPTURE_EN) to begin capture
  - Allows configuration before starting
  - Typical sequence: Configure → Set CAPTURE_EN → Set ARM

- **CAPTURE_EN [0]**:
  - Master enable for pixel capture
  - When 0, pixel capture front-end is idle
  - When 1, ready to capture (if ARM also set)

**Typical Usage**:
```
1. Write 0x00000000 - Disable capture
2. Configure MODE, CROP, etc.
3. Write 0x00000001 - Enable capture (not armed)
4. Write 0x00000003 - Enable + Arm (start capturing)
```

---

### 0x08 - MODE (Read/Write)

**Mode Configuration Register**

| Bits  | Name            | Access | Reset | Description                         |
|-------|-----------------|--------|-------|-------------------------------------|
| 31:4  | RESERVED        | -      | 0     | Reserved, read as 0                 |
| 3     | DOWNSAMPLE_EN   | RW     | 0     | Enable 2x downsample                |
| 2     | CROP_EN         | RW     | 0     | Enable crop window                  |
| 1:0   | OUT_FMT         | RW     | 0     | Output format select                |

**OUT_FMT Encoding**:
| Value | Format | Description                      |
|-------|--------|----------------------------------|
| 0     | RAW8   | 8-bit per pixel (truncated)      |
| 1     | RAW10  | 10-bit packed (4px → 5 bytes)    |
| 2     | RAW16  | 16-bit per pixel (zero-extended) |
| 3     | Reserved | Invalid                        |

**CROP_EN**:
- When 0: Full frame (752×480)
- When 1: Use CROP_X0/Y0/X1/Y1 window

**DOWNSAMPLE_EN**:
- When 0: Full resolution
- When 1: 2x downsample (every other pixel and line)
- Applied before format conversion
- Effective resolution = (width/2) × (height/2)

**Examples**:
```
MODE = 0x00 → RAW8, full frame, no downsample
MODE = 0x01 → RAW10, full frame, no downsample
MODE = 0x04 → RAW8, cropped, no downsample
MODE = 0x0B → RAW10, cropped, downsampled
```

---

### 0x0C - CROP_X0 (Read/Write)

**Crop Window X Start**

| Bits  | Name    | Access | Reset | Description              |
|-------|---------|--------|-------|--------------------------|
| 31:10 | RESERVED| -      | 0     | Reserved, read as 0      |
| 9:0   | X0      | RW     | 0     | X coordinate start (0-751)|

**Description**: Left edge of crop window (inclusive). Must be < CROP_X1.

---

### 0x10 - CROP_Y0 (Read/Write)

**Crop Window Y Start**

| Bits  | Name    | Access | Reset | Description              |
|-------|---------|--------|-------|--------------------------|
| 31:10 | RESERVED| -      | 0     | Reserved, read as 0      |
| 9:0   | Y0      | RW     | 0     | Y coordinate start (0-479)|

**Description**: Top edge of crop window (inclusive). Must be < CROP_Y1.

---

### 0x14 - CROP_X1 (Read/Write)

**Crop Window X End**

| Bits  | Name    | Access | Reset | Description              |
|-------|---------|--------|-------|--------------------------|
| 31:10 | RESERVED| -      | 0     | Reserved, read as 0      |
| 9:0   | X1      | RW     | 751   | X coordinate end (0-751) |

**Description**: Right edge of crop window (inclusive). Must be > CROP_X0.

---

### 0x18 - CROP_Y1 (Read/Write)

**Crop Window Y End**

| Bits  | Name    | Access | Reset | Description              |
|-------|---------|--------|-------|--------------------------|
| 31:10 | RESERVED| -      | 0     | Reserved, read as 0      |
| 9:0   | Y1      | RW     | 479   | Y coordinate end (0-479) |

**Description**: Bottom edge of crop window (inclusive). Must be > CROP_Y0.

**Crop Example**:
```
X0=100, Y0=50, X1=300, Y1=150 → 201x101 window
```

---

### 0x20 - STATUS (Read Only)

**Status Register**

| Bits  | Name          | Access | Reset | Description                       |
|-------|---------------|--------|-------|-----------------------------------|
| 31:4  | RESERVED      | -      | 0     | Reserved, read as 0               |
| 3     | FRAME_DROPPED | RO     | 0     | Frame was dropped (sticky)        |
| 2     | FIFO_OVERFLOW | RO     | 0     | FIFO overflow occurred (sticky)   |
| 1     | TX_FIFO_EMPTY | RO     | 0     | TX FIFO empty                     |
| 0     | IN_FRAME      | RO     | 0     | Currently capturing frame         |

**Bit Descriptions**:

- **IN_FRAME [0]**: Real-time indicator
  - 1 = Frame capture in progress (FRAME_VALID asserted)
  - 0 = Between frames

- **TX_FIFO_EMPTY [1]**: Real-time indicator
  - 1 = No data available in TX FIFO
  - 0 = Data available for streaming

- **FIFO_OVERFLOW [2]**: Sticky flag
  - Set to 1 when async FIFO overflow detected
  - Cleared by SOFT_RESET or writing IRQ_STATUS

- **FRAME_DROPPED [3]**: Sticky flag
  - Set to 1 when frame dropped due to back-pressure
  - Cleared by SOFT_RESET or writing IRQ_STATUS

---

### 0x24 - FRAME_COUNTER (Read Only)

**Frame Capture Counter**

| Bits  | Name        | Access | Reset | Description                    |
|-------|-------------|--------|-------|--------------------------------|
| 31:0  | FRAME_CNT   | RO     | 0     | Total frames captured          |

**Description**: 
- Increments on each complete frame capture (EOF)
- Wraps around at 0xFFFFFFFF
- Not reset by SOFT_RESET (persistent for debugging)
- Reset only by hard reset (RST_N)

---

### 0x28 - DROP_COUNTER (Read Only)

**Frame Drop Counter**

| Bits  | Name      | Access | Reset | Description                    |
|-------|-----------|--------|-------|--------------------------------|
| 31:0  | DROP_CNT  | RO     | 0     | Total frames dropped           |

**Description**: 
- Increments each time a frame is dropped
- Wraps around at 0xFFFFFFFF
- Not reset by SOFT_RESET
- Reset only by hard reset (RST_N)

---

### 0x2C - FIFO_LEVEL (Read Only)

**Async FIFO Fill Level**

| Bits  | Name        | Access | Reset | Description                          |
|-------|-------------|--------|-------|--------------------------------------|
| 31:11 | RESERVED    | -      | 0     | Reserved, read as 0                  |
| 10:0  | FIFO_CNT    | RO     | 0     | Number of entries in async FIFO      |

**Description**: 
- Real-time fill level of async FIFO (0-1024)
- Useful for monitoring back-pressure
- Updated in core clock domain (may lag slightly)

---

### 0x30 - IRQ_ENABLE (Read/Write)

**Interrupt Enable Mask**

| Bits  | Name        | Access | Reset | Description                       |
|-------|-------------|--------|-------|-----------------------------------|
| 31:8  | RESERVED    | -      | 0     | Reserved                          |
| 7:5   | RESERVED    | -      | 0     | Reserved                          |
| 4     | DROP_EN     | RW     | 0     | Enable frame drop interrupt       |
| 3     | OFLOW_EN    | RW     | 0     | Enable FIFO overflow interrupt    |
| 2     | AFULL_EN    | RW     | 0     | Enable FIFO almost-full interrupt |
| 1     | EOF_EN      | RW     | 0     | Enable end-of-frame interrupt     |
| 0     | SOF_EN      | RW     | 0     | Enable start-of-frame interrupt   |

**Description**: 
- Each bit enables corresponding interrupt source
- When enabled and event occurs, IRQ_STATUS bit sets and H_IRQ asserts
- Write 1 to enable, 0 to disable

---

### 0x34 - IRQ_STATUS (Read/Write-1-to-Clear)

**Interrupt Status Register**

| Bits  | Name        | Access | Reset | Description                       |
|-------|-------------|--------|-------|-----------------------------------|
| 31:8  | RESERVED    | -      | 0     | Reserved                          |
| 7:5   | RESERVED    | -      | 0     | Reserved                          |
| 4     | DROP_IRQ    | RW1C   | 0     | Frame drop interrupt pending      |
| 3     | OFLOW_IRQ   | RW1C   | 0     | FIFO overflow interrupt pending   |
| 2     | AFULL_IRQ   | RW1C   | 0     | FIFO almost-full interrupt pending|
| 1     | EOF_IRQ     | RW1C   | 0     | End-of-frame interrupt pending    |
| 0     | SOF_IRQ     | RW1C   | 0     | Start-of-frame interrupt pending  |

**Description**: 
- Each bit latches when corresponding event occurs (if enabled)
- Write 1 to clear the bit (write 0 has no effect)
- H_IRQ output = OR of all enabled and pending interrupts
- Read to check which interrupt(s) fired

**Typical ISR Flow**:
```
1. Read IRQ_STATUS to determine source(s)
2. Handle interrupt(s)
3. Write back read value to clear (write-1-to-clear)
4. H_IRQ de-asserts when all pending cleared
```

---

### 0x38 - CLK_DIV (Read/Write)

**Sensor Clock Divider**

| Bits  | Name        | Access | Reset | Description                    |
|-------|-------------|--------|-------|--------------------------------|
| 31:3  | RESERVED    | -      | 0     | Reserved, read as 0            |
| 2:0   | DIV_SEL     | RW     | 2     | Clock divider select           |

**DIV_SEL Encoding**:
| Value | Divider | S_SYSCLK_OUT (for CLK_CORE=100MHz) |
|-------|---------|-------------------------------------|
| 0     | ÷1      | 100 MHz (not recommended)           |
| 1     | ÷2      | 50 MHz                              |
| 2     | ÷4      | 25 MHz (default)                    |
| 3     | ÷8      | 12.5 MHz                            |
| 4-7   | Reserved| -                                   |

**Description**: 
- Configures sensor master clock frequency
- MT9V034 typical requirement: 12-48 MHz
- Default ÷4 provides 25 MHz (safe for most configs)
- Change only when capture disabled

---

### 0x3C - FIFO_THRESHOLD (Read/Write)

**Async FIFO Almost-Full Threshold**

| Bits  | Name          | Access | Reset | Description                    |
|-------|---------------|--------|-------|--------------------------------|
| 31:11 | RESERVED      | -      | 0     | Reserved, read as 0            |
| 10:0  | THRESHOLD     | RW     | 768   | Almost-full threshold (entries)|

**Description**: 
- When FIFO fill level exceeds this value, almost-full flag asserts
- Triggers frame drop mechanism
- Default 768/1024 = 75% full
- Lower values: more conservative, drop frames earlier
- Higher values: maximize throughput, risk overflow

---

## Register Access Examples

### Example 1: Configure for RAW8, Full Frame

```python
# Disable capture
write_reg(0x04, 0x00000000)

# Set mode: RAW8, no crop, no downsample
write_reg(0x08, 0x00000000)

# Enable interrupts for frame events
write_reg(0x30, 0x00000003)  # SOF_EN | EOF_EN

# Enable and arm capture
write_reg(0x04, 0x00000003)  # CAPTURE_EN | ARM
```

### Example 2: Configure for RAW10, Cropped, Downsampled

```python
# Disable capture
write_reg(0x04, 0x00000000)

# Set crop window: 200x200 centered
write_reg(0x0C, 176)   # X0 = (752-400)/2
write_reg(0x10, 140)   # Y0 = (480-280)/2
write_reg(0x14, 576)   # X1 = X0 + 400
write_reg(0x18, 420)   # Y1 = Y0 + 280

# Set mode: RAW10, crop enabled, downsample enabled
write_reg(0x08, 0x0000000D)  # OUT_FMT=1 | CROP_EN=1 | DOWNSAMPLE_EN=1

# Result: 200x140 output (400x280 cropped, then ÷2)

# Enable and arm
write_reg(0x04, 0x00000003)
```

### Example 3: Monitor Frame Drops

```python
while True:
    status = read_reg(0x20)
    if status & 0x08:  # FRAME_DROPPED flag
        drop_count = read_reg(0x28)
        print(f"Frame drop detected! Total drops: {drop_count}")
        
        # Check FIFO level
        fifo_level = read_reg(0x2C)
        print(f"FIFO level: {fifo_level}/1024")
        
        # Clear status by clearing interrupt
        irq_status = read_reg(0x34)
        write_reg(0x34, irq_status)  # Clear all pending
```

### Example 4: Interrupt-Driven Capture

```python
# Setup
write_reg(0x30, 0x00000013)  # Enable SOF, EOF, OFLOW interrupts
write_reg(0x04, 0x00000003)  # Start capture

# In interrupt handler (triggered by H_IRQ)
def irq_handler():
    irq_status = read_reg(0x34)
    
    if irq_status & 0x01:  # SOF
        print("Frame started")
    
    if irq_status & 0x02:  # EOF
        print("Frame complete")
        # Start streaming data
        stream_frame()
    
    if irq_status & 0x08:  # OFLOW
        print("ERROR: FIFO overflow!")
    
    # Clear interrupts
    write_reg(0x34, irq_status)
```

---

Document Version: 1.0
Last Updated: 2026-02-28
