import mmap
import struct
import time
import os
import json
from datetime import datetime

SHARED_MEM_ADDR = 0x4A310000  
SHARED_MEM_SIZE = 0x2000     

total_count = 0
success_count = 0
failure_count = 0


def read_shared(mem):
    mem.seek(0)
    data = struct.unpack('<IIII', mem.read(16))
    return {
        "bit_count": data[0],
        "bit_buffer": data[1],
        "data_ready": data[2],
        "reader_id": data[3]
    }


def write_ready(mem, value):
    mem.seek(8)  
    mem.write(struct.pack('<I', value))


def decode_wiegand(bits, bit_count):
    """Decode 26-bit Wiegand binary into facility code and card number."""
    if bit_count != 26:
        return None
    bits_str = f"{bits:026b}"
    try:
        facility_code = str(int(bits_str[1:9], 2)).zfill(3)
        card_number = str(int(bits_str[9:25], 2)).zfill(5)
        return facility_code, card_number
    except Exception:
        return None


def main():
    global total_count, success_count, failure_count

    fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    mem = mmap.mmap(fd, SHARED_MEM_SIZE, mmap.MAP_SHARED,
                    mmap.PROT_READ | mmap.PROT_WRITE,
                    offset=SHARED_MEM_ADDR)

    print("🔍 Listening for IN/OUT Wiegand reader data...\n")

    try:
        while True:
            data = read_shared(mem)
            if data["data_ready"] == 1:
                total_count += 1
                timestamp = datetime.now().isoformat()
                reader = "IN" if data["reader_id"] == 1 else "OUT"
                bit_count = data["bit_count"]
                bit_buffer = data["bit_buffer"]

                decoded = decode_wiegand(bit_buffer, bit_count)

                if decoded:
                    success_count += 1
                    facility, card = decoded
                    print(f"[{reader}] Facility: {facility}, Card: {card} (26-bit)")
                else:
                    failure_count += 1
                    facility = None
                    card = None
                    print(f"[{reader}] Raw Bits ({bit_count}): {bit_buffer:0{bit_count}b}")

                payload = {
                    "total_count": total_count,
                    "reader": reader,
                    "facility_code": facility,
                    "card_number": card,
                    "success_count": success_count,
                    "failure_count": failure_count,
                    "timestamp": timestamp
                }

                print("Payload ->", json.dumps(payload))

                # Reset ready flag
                write_ready(mem, 0)

            time.sleep(0.05)

    except KeyboardInterrupt:
        print("\nExiting...")

    finally:
        mem.close()
        os.close(fd)


if __name__ == "__main__":
    main()
