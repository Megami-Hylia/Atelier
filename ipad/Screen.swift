import CoreGraphics
import Foundation
import ImageIO
import IOSurface

/// Un fotogramma del monitor del PC: solo i riquadri cambiati, in JPEG. Formato in protocollo/PROTOCOLLO.md.
struct ScreenFrame {
    static let port: UInt16 = 27910
    private static let version = 1, headerSize = 8, maxSide = 16384, maxTiles = 1 << 14, maxTileBytes = 1 << 22

    var width = 0, height = 0
    var tiles: [(x: Int, y: Int, data: Data)] = []

    /// Toglie da `data` il primo fotogramma completo. Nil se non è ancora arrivato tutto.
    static func next(from data: inout [UInt8]) throws -> ScreenFrame? {
        func u16(_ at: Int) -> Int { Int(data[at]) | Int(data[at + 1]) << 8 }
        guard data.count >= headerSize else { return nil }
        var frame = ScreenFrame(width: u16(2), height: u16(4))
        let count = u16(6)
        guard u16(0) == version, 1...maxSide ~= frame.width, 1...maxSide ~= frame.height, count <= maxTiles else { throw ProtocolError() }

        var ranges: [(Int, Int, Range<Int>)] = [], position = headerSize
        for _ in 0 ..< count {
            guard data.count >= position + headerSize else { return nil }
            let length = u16(position + 4) | u16(position + 6) << 16
            guard 1...maxTileBytes ~= length else { throw ProtocolError() }
            let start = position + headerSize
            ranges.append((u16(position), u16(position + 2), start ..< start + length))
            position = start + length
        }
        guard data.count >= position else { return nil }
        frame.tiles = ranges.map { ($0.0, $0.1, Data(data[$0.2])) }
        data.removeFirst(position)
        return frame
    }
}

/// Riceve il monitor del PC su una coda sua, così il thread principale resta libero per la Pencil.
final class ScreenServer: LocalServer {
    /// Chiamata sul thread principale; nil quando l'immagine non c'è più.
    var onImage: ((IOSurface?) -> Void)?

    private var canvas: ScreenCanvas?

    init(port: UInt16 = ScreenFrame.port) {
        super.init(port: port, queue: DispatchQueue(label: "schermo", qos: .userInteractive))
    }

    override func process() throws {
        while let frame = try ScreenFrame.next(from: &incoming) {
            if canvas?.width != frame.width || canvas?.height != frame.height {
                canvas = ScreenCanvas(width: frame.width, height: frame.height)
            }
            guard let canvas = canvas else { throw ProtocolError() }
            if !frame.tiles.isEmpty { publish(try canvas.draw(frame)) }
            send([1])   // solo ora il PC manda il fotogramma successivo
        }
    }

    override func disconnected() {
        canvas = nil
        publish(nil)
    }

    private func publish(_ image: IOSurface?) {
        DispatchQueue.main.async { [weak self] in self?.onImage?(image) }
    }
}

/// L'immagine completa del monitor, aggiornata un riquadro alla volta.
final class ScreenCanvas {
    let width, height: Int
    private let pixels: UnsafeMutableRawPointer
    private let stride: Int
    // Tre copie a rotazione: una sullo schermo, una in attesa, una da scrivere. Ognuna ricorda che cosa le manca.
    private var surfaces: [(surface: IOSurface, missing: [CGRect])] = []
    private var turn = 0

    init?(width: Int, height: Int) {
        self.width = width
        self.height = height
        stride = width * 4
        pixels = .allocate(byteCount: stride * height, alignment: 64)
        pixels.initializeMemory(as: UInt8.self, repeating: 0, count: stride * height)
        for _ in 0 ..< 3 {
            guard let surface = IOSurface(properties: [.width: width, .height: height, .bytesPerElement: 4,
                                                       .pixelFormat: 0x42475241]) else { return nil }     // 'BGRA'
            surfaces.append((surface, [CGRect(x: 0, y: 0, width: width, height: height)]))
        }
    }

    deinit { pixels.deallocate() }

    func draw(_ frame: ScreenFrame) throws -> IOSurface {
        var areas = [CGRect?](repeating: nil, count: frame.tiles.count)
        areas.withUnsafeMutableBufferPointer { areas in
            let areas = areas
            DispatchQueue.concurrentPerform(iterations: areas.count) { areas[$0] = decode(frame.tiles[$0]) }
        }
        let drawn = areas.compactMap { $0 }
        guard drawn.count == areas.count else { throw ProtocolError() }

        for index in surfaces.indices { surfaces[index].missing += drawn }
        turn = (turn + 1) % surfaces.count
        let surface = surfaces[turn].surface
        surface.lock(options: [], seed: nil)
        for area in surfaces[turn].missing {
            let x = Int(area.minX) * 4, length = Int(area.width) * 4
            for y in Int(area.minY) ..< Int(area.maxY) {
                memcpy(surface.baseAddress + y * surface.bytesPerRow + x, pixels + y * stride + x, length)
            }
        }
        surface.unlock(options: [], seed: nil)
        surfaces[turn].missing = []
        return surface
    }

    /// Scrive un riquadro al suo posto. Nil se il JPEG è rovinato o esce dall'immagine.
    private func decode(_ tile: (x: Int, y: Int, data: Data)) -> CGRect? {
        guard let source = CGImageSourceCreateWithData(tile.data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              tile.x + image.width <= width, tile.y + image.height <= height,
              let context = CGContext(data: pixels + tile.y * stride + tile.x * 4, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        context.draw(image, in: CGRect(origin: .zero, size: size))
        return CGRect(origin: CGPoint(x: tile.x, y: tile.y), size: size)
    }
}
