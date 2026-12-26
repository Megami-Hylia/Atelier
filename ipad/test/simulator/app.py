"""Prova l'app vera nel simulatore iPad: avvio, server, secondo piano e ritorno. Uso: python3 app.py UDID"""
import socket, struct, subprocess, sys, time

APP = "app.tavoletta.ipad"
udid = sys.argv[1]


def simctl(*arguments):
    subprocess.run(["xcrun", "simctl", *arguments], check=True)


def connect(seconds=30, port=27900):
    end = time.time() + seconds
    while True:
        try:
            pc = socket.create_connection(("127.0.0.1", port), 2)
            pc.settimeout(3)
            return pc
        except OSError:
            if time.time() > end:
                raise
            time.sleep(0.3)


def read(pc, count):
    data = b""
    while len(data) < count:
        part = pc.recv(count - len(data))
        assert part, "l'app ha chiuso il collegamento"
        data += part
    return data


def closes(pc, name):
    """L'app deve chiudere il collegamento; il tempo dipende anche da quanto è lento il simulatore."""
    pc.settimeout(40)
    start = time.time()
    try:
        assert pc.recv(1) == b"", name + ": dati inattesi invece della chiusura"
    except TimeoutError:
        subprocess.run(["sample", "Tavoletta", "2", "-file", "blocco.txt"])
        print(open("blocco.txt").read()[:6000])
        simctl("io", udid, "screenshot", "non-chiusa.png")
        raise
    print("ok      in secondo piano chiude il collegamento: %s, dopo %.1f s" % (name, time.time() - start))


def surface(pc):
    version, kind, length, width, height = struct.unpack("<BBHHH", read(pc, 8))
    assert (version, kind, length) == (2, 1, 4) and width > height > 0, (version, kind, length, width, height)
    return width, height


simctl("launch", udid, APP)
pc = connect()
print("ok      l'app si apre e si presenta: %d x %d punti" % surface(pc))

pc.sendall(struct.pack("<BBH4H", 2, 5, 8, 0, 8192, 65535, 49151))   # area attiva di un monitor 16:9
times = []
for token in range(100):
    start = time.perf_counter()
    pc.sendall(struct.pack("<BBHQ", 2, 3, 8, token))
    assert read(pc, 12) == struct.pack("<BBHQ", 2, 4, 8, token)
    times.append((time.perf_counter() - start) * 1000)
times.sort()
print("ok      100 ping su 100 (nel simulatore, non sul cavo: mediana %.2f ms, 95° percentile %.2f ms)" % (times[49], times[94]))
time.sleep(1)
simctl("io", udid, "screenshot", "collegata.png")

# Come immagine del monitor va bene una qualunque: la schermata appena fatta, ridotta a 16:9.
subprocess.run(["sips", "-s", "format", "jpeg", "-z", "720", "1280", "collegata.png", "--out", "monitor.jpg"], check=True, stdout=subprocess.DEVNULL)
picture = open("monitor.jpg", "rb").read()
monitor = connect(port=27910)
monitor.sendall(struct.pack("<4H", 1, 1280, 720, 1) + struct.pack("<HHI", 0, 0, len(picture)) + picture)
assert read(monitor, 1) == b"\1"
time.sleep(1)
simctl("io", udid, "screenshot", "schermo.png")
print("ok      l'immagine del monitor è arrivata (vedi schermo.png)")

for turn in range(3):
    simctl("launch", udid, "com.apple.Preferences")
    closes(pc, "penna")
    closes(monitor, "schermo")
    time.sleep(2)
    simctl("launch", udid, APP)
    pc = connect()
    surface(pc)
    monitor = connect(port=27910)
    monitor.sendall(struct.pack("<4H", 1, 1280, 720, 0))
    assert read(monitor, 1) == b"\1"
    print("ok      tornata in primo piano riattiva penna e schermo")

pc.close()
monitor.close()
time.sleep(1)
simctl("io", udid, "screenshot", "in-attesa.png")
for name in (APP, "com.apple.Preferences"):
    simctl("terminate", udid, name)
time.sleep(3)
simctl("io", udid, "screenshot", "icona.png")
