# EMC-PRU Wiegand Reader Protocol Document

## Overview
This protocol document guides on using the PRU (Programmable Real-time Unit) Wiegand card reader system. The system consists of two independent readers (IN and OUT) that capture card data in real-time using ARM's PRU subsystem and expose data via shared memory for user-space access.

Card formats from **24 to 48 bits** are supported (HID H10301 26-bit, H10306 34-bit, Corporate 1000 35-bit and 48-bit, 37-bit, and raw 32-bit).

---

## 1. PREREQUISITES & SETUP

### Hardware Requirements
- BeagleBone Black or AM335x-based system
- Two Wiegand readers connected to PRU GPIO pins
- USB power or 5V supply

### Software Requirements
```bash
# System packages
sudo apt-get update
sudo apt-get install -y build-essential git wget

# TI PRU C Compiler (2.3.3 or later)
# Installs to: /usr/share/ti/cgt-pru

# PRU Software Support Package
# Installs to: /usr/lib/ti/pru-software-support-package

# Python 3.6+
sudo apt-get install -y python3 python3-mmap
```

### Automated Setup
Run the setup script to install all prerequisites:
```bash
cd emc-pru
chmod +x pru_setup.sh
./pru_setup.sh
```

This script will:
- Verify gcc, make, and git installation
- Check remoteproc kernel driver availability
- Install TI PRU C Compiler
- Configure environment variables (PRU_CGT, PRU_SUPPORT, PATH)

### Pin Configuration
The system uses these BeagleBone pins (must be configured as PRU inputs):
```
P8_15 → PRU0 (IN reader,  D0)
P8_16 → PRU0 (IN reader,  D1)
P8_39 → PRU1 (OUT reader, D1)
P8_40 → PRU1 (OUT reader, D0)
```
> Confirm D0/D1 pin-to-mask mapping against your wiring before relying on decoded output — a swapped D0/D1 assignment will silently invert every bit captured from that reader.

---

## 2. STARTING & STOPPING PRU

### Start PRU System
```bash
cd emc-pru
chmod +x pru_start.sh
sudo ./pru_start.sh
```

**What happens:**
1. Checks current PRU status (running/offline)
2. Stops any running PRUs gracefully
3. Removes old firmware files from `/lib/firmware/`
4. Compiles PRU_C_IN (reads IN reader → stores in shared memory)
5. Compiles PRU_C_OUT (reads OUT reader → stores in shared memory)
6. Loads firmware to PRU0 and PRU1
7. Starts both PRUs
8. Configures GPIO pins as `pruin` mode
9. Displays final status

**Expected output:**
```
PRU0 → running
PRU1 → running
PRU pins configured.
```

### Stop PRU System
```bash
sudo ./pru_stop.sh
```
This gracefully stops both PRU0 and PRU1.

---

## 3. SHARED MEMORY DATA FRAME

The PRU firmware writes data to shared memory at **address 0x4A310000** with size **0x2000** (8KB).

### Data Structure (20 bytes, little-endian)

To support card formats wider than 32 bits, `bit_buffer` is split across two 32-bit words (low and high halves of a 64-bit value):

```c
struct pru_data {
    uint32_t bit_count;       // Offset +0:  Number of bits captured (24-48)
    uint32_t bit_buffer_low;  // Offset +4:  Raw bit data, low 32 bits
    uint32_t data_ready;      // Offset +8:  Flag (1 = data ready, 0 = no new data)
    uint32_t reader_id;       // Offset +12: Reader source (1 = IN, 2 = OUT)
    uint32_t bit_buffer_high; // Offset +16: Raw bit data, high 32 bits
};
```

> **Note:** `reader_id` is `1` for the IN reader and `2` for the OUT reader (not `0` — `0` is reserved as the uninitialized/idle value before any card has been read on either PRU).

The full raw card value is reconstructed as:
```python
bit_buffer = (bit_buffer_high << 32) | bit_buffer_low
```

### Supported Wiegand Formats

| Total Bits | Format | Facility Code Bits | Card Number Bits |
|---|---|---|---|
| 26 | HID H10301 | 8 | 16 |
| 32 | Raw (no parity stripped) | — | 32 |
| 34 | HID H10306 | 16 | 16 |
| 35 | HID Corporate 1000 | 12 | 20 |
| 37 | 37-bit (no facility code) | — | 37 |
| 48 | HID Corporate 1000 (48-bit) | 22 | 23 |

Bit counts outside 24–48, or counts within that range that aren't in the table above (e.g. 27, 33, 36), are not decodable into facility/card fields — they fall back to raw-bit output.

### Decoding Logic

The bit string is rebuilt with explicit zero-padding to `bit_count` length before any field extraction, since leading zero bits (common in Wiegand frames) would otherwise be lost if the raw integer were formatted naively:

```python
bits_str = format(bit_buffer, f"0{bit_count}b")
```

Field offsets differ slightly by format:
- **26 / 32 / 34 / 37-bit:** a single leading parity bit is skipped; facility code (if present) starts at bit index 1.
- **35 / 48-bit:** two leading bits are skipped; facility code (if present) starts at bit index 2.

**Decoding example (26-bit):**
- Bit 0: leading parity (skipped)
- Bits 1–8: Facility Code (0–255)
- Bits 9–24: Card Number (0–65535)
- Bit 25: trailing parity (not separately validated — see Known Limitations)

### 26-Bit Wiegand Format
```
Bit Layout:  [P0][FC(8-bits)][CN(16-bits)][P1]
            └─────┬──────┬──────────────┬───┘
              Parity  Facility  Card Number  Parity
```

**Decoding example:**
- Bits 1-8: Facility Code (0-255)
- Bits 9-24: Card Number (0-65535)
- Example: `bit_buffer = 0x1A2B3C4D` → Facility: 102, Card: 12345

**Decoding example (48-bit):**
- Bits 0–1: leading parity bits (skipped)
- Bits 2–23: Facility Code (22 bits)
- Bits 24–46: Card Number (23 bits)
- Bit 47: trailing parity (not separately validated)

### Reading Data with pru_read.py
```bash
python3 pru_read.py
```

This script:
1. Opens `/dev/mem` to access shared memory
2. Continuously monitors `data_ready` flag
3. When `data_ready == 1`:
   - Reads `bit_count`, `bit_buffer_low`, `bit_buffer_high`, and `reader_id`
   - Reassembles the full 64-bit `bit_buffer`
   - Zero-pads to a `bit_count`-length bit string
   - Decodes to facility code + card number using the format table above (falls back to raw bits if the bit count isn't in the table)
   - Prints formatted output with reader ID (IN/OUT) and bit width
   - Resets `data_ready` flag to 0 for next read
   - Outputs JSON payload with statistics

**Output format:**
```
[IN] Facility: 102, Card: 12345 (26-bit)
Payload -> {"total_count": 1, "reader": "IN", "bit_count": 26, "facility_code": "102",
            "card_number": "12345", "raw_bits": "1100110...", "success_count": 1,
            "failure_count": 0, "timestamp": "2026-01-19T10:30:45.123456"}
```

### Known Limitations
- **No parity validation.** The decode logic extracts facility code and card number fields but does not verify the leading/trailing Wiegand parity bits. A corrupted or misread bit will produce a wrong-but-plausible-looking facility/card pair rather than a detected error.
- **Single shared slot per memory region.** Both IN and OUT PRUs gate writes on the same `data_ready` flag (`shared_mem[2] == 0`). If both readers are badged at nearly the same time, the second reader's data is dropped until the first is consumed and the flag cleared. If concurrent dual-reader reads are required, separate shared memory offsets per reader should be used instead.

---

## 4. MEMORY MANAGEMENT

### ⚠️ CRITICAL: Clear Memory Between Card Reads
**The `data_ready` flag MUST be reset to 0 after processing each card.**

This is **automatically handled** by `pru_read.py`:
```python
write_ready(mem, 0)  # Clears data_ready flag
```

**What happens if you don't clear memory:**
- PRU firmware reads the next card
- `data_ready` flag is set to 1
- **If not cleared**, old data persists
- Python script may re-process the same card data
- Duplicate entries in logs/database

### Manual Memory Check
```python
import mmap, os, struct

fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
mem = mmap.mmap(fd, 0x2000, mmap.MAP_SHARED,
                mmap.PROT_READ | mmap.PROT_WRITE, offset=0x4A310000)

# Read data (5 words now, not 4 — includes bit_buffer_high)
mem.seek(0)
data = struct.unpack('<IIIII', mem.read(20))
bit_buffer = (data[4] << 32) | data[1]
print(f"Bit Count: {data[0]}, Ready: {data[2]}, Reader: {data[3]}, Buffer: {bit_buffer}")

# Clear flag
mem.seek(8)
mem.write(struct.pack('<I', 0))

mem.close()
os.close(fd)
```

---

## 5. TROUBLESHOOTING

| Issue | Solution |
|-------|----------|
| "ERROR: Folder PRU_C_IN not found" | Run from emc-pru root directory |
| "Permission denied" in pru_start.sh | Use `sudo ./pru_start.sh` |
| PRU firmware compile fails | Verify `PRU_CGT=/usr/share/ti/cgt-pru` is set |
| pru_read.py shows no data | Ensure PRU status is "running" via `cat /sys/class/remoteproc/remoteproc*/state` |
| Duplicate card reads | Memory not cleared; verify `write_ready(mem, 0)` in pru_read.py is called |
| Permission denied accessing /dev/mem | Run Python script with `sudo` |
| Card data shows as raw bits, never decodes | `bit_count` isn't one of the supported formats (26/32/34/35/37/48) — confirm the connected reader's actual Wiegand bit width |
| Facility/card values look inverted or wrong | Check D0/D1 pin mapping against actual wiring (see Pin Configuration note) |
| One reader's badge events seem to go missing under simultaneous use | Single shared `data_ready` slot — see Known Limitations in Section 3 |

---

## 6. QUICK START WORKFLOW
```bash
# 1. Setup (one-time)
./pru_setup.sh

# 2. Start PRU system
sudo ./pru_start.sh

# 3. Run reader (in another terminal)
sudo python3 pru_read.py

# 4. Scan cards with IN/OUT readers
# Output appears in Python terminal

# 5. Stop PRU
sudo ./pru_stop.sh
```

---

**Document Version:** 2.0
**Last Updated:** June 2026
**Target Audience:** Python Developers
**Python Compatibility:** 3.6+
