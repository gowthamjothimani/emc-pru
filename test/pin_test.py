import Adafruit_BBIO.GPIO as GPIO
import time

OUTPUT_PIN = "P8_14"   
INPUT_PIN  = "P8_15"   # Digital input

GPIO.setup(OUTPUT_PIN, GPIO.OUT)
GPIO.setup(INPUT_PIN, GPIO.IN)

print("Starting GPIO test...")
print("P8_14 will toggle HIGH/LOW, P8_15 input value will be printed.")

try:
    while True:
        GPIO.output(OUTPUT_PIN, GPIO.HIGH)
        time.sleep(0.5)
        val_high = GPIO.input(INPUT_PIN)
        print(f"P8_15 state when P8_14 HIGH: {val_high}")
        GPIO.output(OUTPUT_PIN, GPIO.LOW)
        time.sleep(0.5)
        val_low = GPIO.input(INPUT_PIN)
        print(f"P8_15 state when P8_14 LOW: {val_low}")

except KeyboardInterrupt:
    print("Exiting…")

finally:
    GPIO.cleanup()
