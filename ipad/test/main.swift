import CoreGraphics
import Foundation
import ImageIO
import IOSurface

// Prove senza iPad: girano sul Mac di GitHub prima di compilare l'app.
// Uso: swiftc -swift-version 5 ipad/Protocol.swift ipad/Server.swift ipad/Screen.swift ipad/test/*.swift -o prove && ./prove protocollo/vettori.txt

func bytes(_ sample: PenSample) -> [UInt8] {
    var data: [UInt8] = []
    Wire.append(sample, to: &data)
    return data
}

func fails(_ data: [UInt8]) -> Bool {
    var data = data
    do { _ = try Wire.next(from: &data) } catch { return true }
    return false
}

// ---- protocollo

let text = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8)
var vectors: [String: [UInt8]] = [:]
for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
    let words = line.split(separator: " ")
    vectors[String(words[0])] = words.dropFirst().map { UInt8($0, radix: 16)! }
}
check(vectors.count == 8, "vettori: otto messaggi")
check(Wire.surface(CGSize(width: 1080, height: 810)) == vectors["superficie"], "vettori: superficie")
check(Wire.pong(0x0102030405060708) == vectors["pong"], "vettori: pong")
let pen = PenSample(phase: .move, x: 0.25, y: 0.75, pressure: 0.6, altitude: .pi / 6, azimuth: 1.5 * .pi, time: 1234567.890123)
check(bytes(pen) == vectors["penna"], "vettori: penna")
check(Wire.fingers(.move, CGPoint(x: 0.25, y: 0.75), CGPoint(x: 1, y: 0)) == vectors["dita"], "vettori: dita")
check(Wire.shortcut(.redo) == vectors["comando"], "vettori: comando")

var stream = vectors["ping"]! + vectors["area"]!
check(try Wire.next(from: &stream) == .ping(0x0102030405060708), "vettori: ping")
if case .area(let area)? = try Wire.next(from: &stream) {
    check(area.minX == 0 && abs(area.minY - 0.125) < 1e-4 && area.width == 1 && abs(area.height - 0.75) < 1e-4, "vettori: area")
} else {
    check(false, "vettori: area")
}
check(try stream.isEmpty && Wire.next(from: &stream) == nil, "flusso consumato per intero")

var early = Array(vectors["ping"]!.dropLast())
check(try Wire.next(from: &early) == nil && early.count == 11, "messaggio incompleto: si aspetta il resto")
check(fails([1, 3, 8, 0]) && fails([2, 3, 9, 0]) && fails([2, 2, 19, 0]) && fails([2, 0, 0, 0]), "messaggi non validi rifiutati")

// Azimut negativo (UIKit va da -180 a 180 gradi), valori fuori scala e non numerici.
var odd = pen
odd.azimuth = -.pi / 2
check(bytes(odd) == vectors["penna"], "azimut -90 gradi uguale a 270")
odd.x = -3; odd.y = 7; odd.pressure = .nan; odd.azimuth = .infinity
check(Array(bytes(odd)[5...10]) == [0, 0, 255, 255, 0, 0], "valori fuori scala limitati")

// ---- server, con un finto PC sulla stessa macchina

let port: UInt16 = 27901

func connect(to host: String = "127.0.0.1") -> Int32? { connect(to: host, port: port) }

func testServer() {
    let server = Server(port: port)
    var states: [Bool] = [], area = CGRect.zero
    onMain {
        server.onConnection = { states.append($0) }
        server.onArea = { area = $0 }
        server.surface = CGSize(width: 1080, height: 810)
        server.start()
    }

    guard let pc = connect() else { return check(false, "server: collegamento") }
    check(read(pc, 8) == vectors["superficie"], "server: si presenta con la superficie")
    write(pc, Array(vectors["ping"]!.prefix(5)))
    usleep(50_000)
    write(pc, Array(vectors["ping"]!.dropFirst(5)) + vectors["area"]!)
    check(read(pc, 12) == vectors["pong"], "server: risponde a un ping arrivato in due pezzi")
    usleep(50_000)
    check(onMain { area.width == 1 && states == [true] }, "server: area attiva e stato ricevuti")
    onMain { server.send(bytes(pen)) }
    check(read(pc, 23) == vectors["penna"], "server: campione della penna")
    onMain { server.surface = CGSize(width: 810, height: 1080) }
    check(read(pc, 8) == Wire.surface(CGSize(width: 810, height: 1080)), "server: nuova superficie")

    let other = connect()!
    check(read(other, 8).count == 8 && read(pc, 1).isEmpty, "server: il nuovo PC sostituisce il vecchio")
    write(other, [9, 9, 9, 9])
    check(read(other, 1).isEmpty, "server: chiude dopo un messaggio non valido")

    let last = connect()!
    _ = read(last, 8)
    onMain { server.stop() }        // app in secondo piano
    check(read(last, 1).isEmpty, "server: in secondo piano chiude il collegamento")
    usleep(50_000)
    check(connect() == nil, "server: in secondo piano non accetta")
    onMain { server.stop(); server.start() }
    let back = connect()
    check(back != nil && read(back!, 8).count == 8, "server: riattivato in primo piano")

    // Porta occupata: riprova da solo finché si libera.
    let second = Server(port: port)
    onMain { second.surface = CGSize(width: 1, height: 1); second.start() }
    onMain { server.stop() }
    sleep(1)
    let waited = connect()
    check(waited != nil && read(waited!, 8) == Wire.surface(CGSize(width: 1, height: 1)), "server: aspetta che la porta si liberi")

    if let address = Host.current().addresses.first(where: { $0.contains(".") && !$0.hasPrefix("127.") }) {
        check(connect(to: address) == nil, "server: irraggiungibile dalla rete")
    } else {
        print("--      server: nessun indirizzo di rete, prova saltata")
    }

    let times = (0 ..< 200).map { _ -> Double in
        let start = DispatchTime.now().uptimeNanoseconds
        write(waited!, vectors["ping"]!)
        _ = read(waited!, 12)
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
    }.sorted()
    print(String(format: "        ping dentro questo Mac: mediana %.3f ms, 95° percentile %.3f ms", times[99], times[189]))
}

// ---- schermo

/// JPEG con la metà alta di un colore e quella bassa di un altro: scopre anche le immagini capovolte.
func jpeg(_ width: Int, _ height: Int, top: [CGFloat], bottom: [CGFloat]) -> [UInt8] {
    let space = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    for (color, y) in [(bottom, 0), (top, height / 2)] {
        context.setFillColor(CGColor(colorSpace: space, components: color + [1])!)
        context.fill(CGRect(x: 0, y: y, width: width, height: height / 2))
    }
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    CGImageDestinationFinalize(destination)
    return [UInt8](data as Data)
}

func screenFrame(_ width: Int, _ height: Int, _ tiles: [(x: Int, y: Int, data: [UInt8])]) -> [UInt8] {
    func u16(_ value: Int) -> [UInt8] { [UInt8(value & 255), UInt8(value >> 8 & 255)] }
    return u16(1) + u16(width) + u16(height) + u16(tiles.count)
        + tiles.flatMap { u16($0.x) + u16($0.y) + u16($0.data.count & 0xFFFF) + u16($0.data.count >> 16) + $0.data }
}

/// Rosso, verde e blu di un punto, 0-255.
func pixel(_ surface: IOSurface, _ x: Int, _ y: Int) -> [Int] {
    surface.lock(options: .readOnly, seed: nil)
    defer { surface.unlock(options: .readOnly, seed: nil) }
    let point = (surface.baseAddress + y * surface.bytesPerRow + x * 4).assumingMemoryBound(to: UInt8.self)
    return [2, 1, 0].map { Int(point[$0]) }
}

func testScreen() {
    check(screenFrame(2560, 1440, []) == vectors["schermo"], "vettori: schermo")
    let port: UInt16 = 27903, server = ScreenServer(port: port)
    var images: [IOSurface?] = []
    onMain { server.onImage = { images.append($0) } }
    server.queue.sync { server.start() }
    guard let pc = connect(to: "127.0.0.1", port: port) else { return check(false, "schermo: collegamento") }
    func near(_ color: [Int], _ expected: [Int]) -> Bool { zip(color, expected).allSatisfy { abs($0 - $1) < 12 } }
    func last() -> IOSurface? { onMain { images.last ?? nil } }

    let red = jpeg(128, 128, top: [1, 0, 0], bottom: [0, 0, 1]), green = jpeg(72, 128, top: [0, 1, 0], bottom: [1, 1, 1])
    let first = screenFrame(200, 128, [(0, 0, red), (128, 0, green)])
    write(pc, Array(first.prefix(300)))
    usleep(50_000)
    write(pc, Array(first.dropFirst(300)))
    check(read(pc, 1) == [1], "schermo: fotogramma in due pezzi confermato")
    if let image = last() {
        check(image.width == 200 && image.height == 128, "schermo: dimensioni")
        check(near(pixel(image, 5, 5), [255, 0, 0]) && near(pixel(image, 5, 120), [0, 0, 255])
            && near(pixel(image, 190, 5), [0, 255, 0]) && near(pixel(image, 190, 120), [255, 255, 255]), "schermo: riquadri al loro posto e non capovolti")
    } else {
        check(false, "schermo: immagine")
    }
    // Ogni copia deve recuperare anche i cambiamenti arrivati mentre toccava alle altre.
    for step in 0 ..< 4 {
        let grey = CGFloat(step) / 4
        write(pc, screenFrame(200, 128, [(step * 16, 0, jpeg(16, 16, top: [grey, 1, 0], bottom: [grey, 1, 0]))]))
        _ = read(pc, 1)
    }
    if let image = last() {
        check((0 ..< 4).allSatisfy { near(pixel(image, $0 * 16 + 8, 8), [$0 * 64, 255, 0]) } && near(pixel(image, 5, 120), [0, 0, 255]),
              "schermo: i cambiamenti si sommano")
    }
    let before = onMain { images.count }
    write(pc, screenFrame(200, 128, []))
    check(read(pc, 1) == [1] && onMain { images.count } == before, "schermo: fotogramma vuoto confermato senza ridisegnare")

    var tiles: [(x: Int, y: Int, data: [UInt8])] = []
    for y in 0 ..< 11 { for x in 0 ..< 20 { tiles.append((x * 128, y * 128, red)) } }
    let big = screenFrame(2560, 1440, tiles), start = DispatchTime.now().uptimeNanoseconds
    for _ in 0 ..< 20 { write(pc, big); _ = read(pc, 1) }
    print(String(format: "        fotogramma intero 2560x1440 su questo Mac: %.1f ms", Double(DispatchTime.now().uptimeNanoseconds - start) / 2e7))

    write(pc, screenFrame(200, 128, [(100, 0, red)]))
    check(read(pc, 1).isEmpty, "schermo: riquadro fuori dall'immagine rifiutato")
    usleep(50_000)
    check(onMain { images.last! == nil }, "schermo: scollegato, l'immagine sparisce")
    for bad in [[UInt8(2), 0, 1, 0, 1, 0, 0, 0], screenFrame(0, 10, []), screenFrame(200, 128, [(0, 0, [1, 2, 3])])] {
        let other = connect(to: "127.0.0.1", port: port)!
        write(other, bad)
        check(read(other, 1).isEmpty, "schermo: fotogramma non valido rifiutato")
    }
    server.queue.sync { server.stop() }
}

Thread.detachNewThread {
    testServer()
    testScreen()
    finish()
}
dispatchMain()
