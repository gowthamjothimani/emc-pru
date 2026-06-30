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
    # word0: bit_count, word1: bit_buffer low32, word2: data_ready,
    # word3: reader_id, word4: bit_buffer high32
    data = struct.unpack('<IIIII', mem.read(20))
    bit_buffer = (data[4] << 32) | data[1]
    return {
        "bit_count": data[0],
        "bit_buffer": bit_buffer,
        "data_ready": data[2],
        "reader_id": data[3],
    }


def write_ready(mem, value):
    mem.seek(8)
    mem.write(struct.pack('<I', value))


def extract_facility_and_card(bits: str):
    """
    Extracts the facility code and card number based on the bitstream length.

    Parameters:
    - bits (str): The bitstream (e.g., "110010101010110110101010").

    Returns:
    - list: A list of dictionaries with extracted details for each possible format.
      Each dictionary contains:
        - "facility_code" (str or None): Extracted facility code or None if not applicable.
        - "card_number" (str): Extracted card number.
        - "facility_code_bits" (int): Number of bits used for the facility code.
        - "card_number_bits" (int): Number of bits used for the card number.
    """
    total_bits = len(bits)

    # Format: {total_bits: [(facility_code_bits, card_number_bits)]}
    formats = {
        26: [(8, 16)],    # HID H10301 (26-bit)
        34: [(16, 16)],   # HID H10306 (34-bit)
        35: [(12, 20)],   # HID Corporate 1000 (35-bit)
        48: [(22, 23)],   # HID Corporate 1000 (48-bit)
        32: [(0, 32)],
        37: [(16, 20)],   # 37-bit format with no facility code
    }

    if total_bits not in formats:
        raise ValueError(
            f"Unknown bit length: {total_bits}. Supported lengths: {', '.join(map(str, formats.keys()))}"
        )

    results = []
    for facility_code_bits, card_number_bits in formats[total_bits]:
        if total_bits in [26, 32, 37, 34]:
            facility_code = (
                int(bits[1 : 1 + facility_code_bits], 2)
                if facility_code_bits > 0
                else None
            )
            card_number_start = 1 + facility_code_bits if facility_code_bits > 0 else 0
            card_number = int(
                bits[card_number_start : card_number_start + card_number_bits], 2
            )
        elif total_bits in [48, 35]:
            facility_code = (
                int(bits[2 : 2 + facility_code_bits], 2)
                if facility_code_bits > 0
                else None
            )
            card_number_start = 2 + facility_code_bits if facility_code_bits > 0 else 0
            card_number = int(
                bits[card_number_start : card_number_start + card_number_bits], 2
            )
        results.append(
            {
                "facility_code": str(facility_code) if facility_code is not None else None,
                "card_number": str(card_number),
                "facility_code_bits": facility_code_bits,
                "card_number_bits": card_number_bits,
            }
        )

    return results


def decode_wiegand(bits: str):
    """
    Decode a Wiegand bit string (24-48 bits) into facility code and card number.

    :param bits: A string of bits representing the Wiegand data.
    :return: (bits_length, facility_code, card_number, bits)
    """
    bits_length = len(bits)
    card_number = None
    facility_code = None

    try:
        decoded_list = extract_facility_and_card(bits)
        if decoded_list:
            facility_code = decoded_list[0].get("facility_code")
            card_number = decoded_list[0].get("card_number")
    except Exception as e:
        print(f"Error decoding Wiegand data: {e}")

    return bits_length, facility_code, card_number, bits


def main():
    global total_count, success_count, failure_count
    fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    mem = mmap.mmap(fd, SHARED_MEM_SIZE, mmap.MAP_SHARED,
                     mmap.PROT_READ | mmap.PROT_WRITE,
                     offset=SHARED_MEM_ADDR)

    print("Listening for IN/OUT Wiegand reader data...\n")

    try:
        while True:
            data = read_shared(mem)
            if data["data_ready"] == 1:
                total_count += 1
                timestamp = datetime.now().isoformat()
                reader = "IN" if data["reader_id"] == 1 else "OUT"
                bit_count = data["bit_count"]
                bit_buffer = data["bit_buffer"]

                # Reconstruct the zero-padded bit string, exactly bit_count long
                bits_str = format(bit_buffer, f"0{bit_count}b")

                bits_length, facility, card, raw_bits = decode_wiegand(bits_str)

                if card is not None:
                    success_count += 1
                    print(f"[{reader}] Facility: {facility}, Card: {card} ({bit_count}-bit)")
                else:
                    failure_count += 1
                    facility = None
                    card = None
                    print(f"[{reader}] Raw Bits ({bit_count}): {raw_bits}")

                payload = {
                    "total_count": total_count,
                    "reader": reader,
                    "bit_count": bit_count,
                    "facility_code": facility,
                    "card_number": card,
                    "raw_bits": raw_bits,
                    "success_count": success_count,
                    "failure_count": failure_count,
                    "timestamp": timestamp,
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