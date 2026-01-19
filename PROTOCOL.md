# EMC-PRU Wiegand Reader Protocol Document

## Overview
This protocol document guides on using the PRU (Programmable Real-time Unit) Wiegand card reader system. The system consists of two independent readers (IN and OUT) that capture card data in real-time using ARM's PRU subsystem and expose data via shared memory for user-space access.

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
P8_15 → PRU0 (IN reader)
P8_16 → PRU0 (IN reader)
P8_39 → PRU1 (OUT reader)
P8_40 → PRU1 (OUT reader)
```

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

### Data Structure (16 bytes, little-endian):
```c
struct pru_data {
    uint32_t bit_count;      // Offset +0:  Number of bits captured (typically 26)
    uint32_t bit_buffer;     // Offset +4:  Raw bit data (26-bit Wiegand format)
    uint32_t data_ready;     // Offset +8:  Flag (1=data ready, 0=no new data)
    uint32_t reader_id;      // Offset +12: Reader source (1=IN, 0=OUT)
};
```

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

### Reading Data with pru_read.py
```bash
python3 pru_read.py
```

This script:
1. Opens `/dev/mem` to access shared memory
2. Continuously monitors `data_ready` flag
3. When `data_ready == 1`:
   - Extracts `bit_count` and `bit_buffer`
   - Decodes 26-bit Wiegand to facility code + card number
   - Prints formatted output with reader ID (IN/OUT)
   - Resets `data_ready` flag to 0 for next read
   - Outputs JSON payload with statistics

**Output format:**
```
[IN] Facility: 102, Card: 12345 (26-bit)
Payload -> {"total_count": 1, "reader": "IN", "facility_code": "102", 
            "card_number": "12345", "success_count": 1, "failure_count": 0, 
            "timestamp": "2026-01-19T10:30:45.123456"}
```

---

## 4. MEMORY MANAGEMENT

### ⚠️ CRITICAL: Clear Memory Between Card Reads

**The `data_ready` flag MUST be reset to 0 after processing each card.**

This is **automatically handled** by `pru_read.py` at line ~86:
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

# Read data
mem.seek(0)
data = struct.unpack('<IIII', mem.read(16))
print(f"Bit Count: {data[0]}, Ready: {data[2]}, Reader: {data[3]}")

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

**Document Version:** 1.0  
**Last Updated:** January 2026  
**Target Audience:** Python Developers  
**Python Compatibility:** 3.6+
