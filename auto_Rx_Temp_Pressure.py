import serial
import time
from serial.tools import list_ports

def find_arty7_port():
    ports = list_ports.comports()
    for port in ports:
        # Customize this based on your device description or manufacturer
        if 'Digilent' in port.description or 'Arty' in port.description:
            return port.device
    return None

BAUD_RATE = 921600
SERIAL_PORT = find_arty7_port()

def dps310_compensate(data):


    # ==== COEFFICIENTS ====
    c0  = 226
    c1  = -297
    c00 = 79746
    c10 = -52927
    c01 = -3291
    c11 = 1365
    c20 = -10371
    c21 = 114
    c30 = -1492
    kT  = 524288.0
    kP  = 524288.0

    Traw = (data[1] << 16) | (data[2] << 8) | data[3]

    if Traw & 0x800000:
        Traw = Traw - 0x1000000


    Praw = (data[4] << 16) | (data[5] << 8) | data[6]

    if Praw & 0x800000:
        Praw = Praw - 0x1000000


    # ==== SCALE RAW VALUES ====
    Traw_sc = Traw / kT
    Praw_sc = Praw / kP

    # ==== TEMPERATURE ====
    Tcomp = (c0 * 0.5) + (c1 * Traw_sc)

    # ==== PRESSURE ====
    Pcomp = (
        c00
        + Praw_sc * (c10 + Praw_sc * (c20 + Praw_sc * c30))
        + Traw_sc * c01
        + Traw_sc * Praw_sc * (c11 + Praw_sc * c21)
    )/100

    return float(f"{Tcomp:.2f}") , float(f"{Pcomp:.2f}") 

def send_data(data):
       ser.write(data.encode())  # Encode the string to bytes before sending
    #    print(f"Sent: {data}")

if SERIAL_PORT is None:
    print("No Arty7 FPGA serial device found.")
else:
    try:
        ser = serial.Serial(SERIAL_PORT, BAUD_RATE, timeout=1)
        print(f"Connected to {SERIAL_PORT} at {BAUD_RATE} baud.")

        while True:
            send_data("3")
            time.sleep(1)
            if ser.in_waiting > 0:
                data = ser.read(ser.in_waiting)
                print("DATA :" , dps310_compensate(data))
            else:
                time.sleep(0.01)

    except serial.SerialException as e:
        print(f"Serial error: {e}")
    except KeyboardInterrupt:
        print("Stopped by user.")


