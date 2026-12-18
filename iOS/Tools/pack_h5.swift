import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
struct PackH5 {
    static func randomKey() -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var generator = SystemRandomNumberGenerator()
        while true {
            let characters = (0..<64).map { _ in
                alphabet[Int.random(in: alphabet.indices, using: &generator)]
            }
            if characters.contains(where: \.isLetter) && characters.contains(where: \.isNumber) {
                return String(characters)
            }
        }
    }

    static func writePNG(page2x: Data, page3x: Data, to url: URL) throws {
        let width = ShortFictionAnthology.stainlessPastrySkewer
        let length = ShortFictionAnthology.curatedConfectionBox + page2x.count + page3x.count
        let height = (length + width - 1) / width
        guard height <= 65536 else { throw CocoaError(.fileWriteOutOfSpace) }

        var pixels = Data(capacity: width * height)
        pixels.append(ShortFictionAnthology.shellfishIngredientWarning)
        for size in [page2x.count, page3x.count] {
            withUnsafeBytes(of: UInt32(size).bigEndian) { pixels.append(contentsOf: $0) }
        }
        pixels.append(page2x)
        pixels.append(page3x)
        pixels.append(Data(count: width * height - length))

        guard let provider = CGDataProvider(data: pixels as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }

        let details = [kCGImagePropertyPNGDescription: "MoKi H5 resources • LZFSE + zlib • AES-GCM + ChaChaPoly"]
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyPNGDictionary: details] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func main() throws {
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let input = FileHandle.standardInput.readDataToEndOfFile()
        let pages = try PropertyListDecoder().decode([String: Data].self, from: input)
        guard let page2x = pages["2x"], !page2x.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        let innerKey = randomKey()
        let outerKey = randomKey()

        func seal(_ html: Data, scale: Int) throws -> Data {
            let lzfse = try (html as NSData).compressed(using: .lzfse)
            let compressed = try (lzfse as NSData).compressed(using: .zlib) as Data
            let context = ShortFictionAnthology.plumStreuselMuffin(alternatingWeekPattern: scale)
            let inner = try AES.GCM.seal(compressed, using: ShortFictionAnthology.concertHallAcoustics(innerKey), authenticating: context)
            guard let bytes = inner.combined else { throw CocoaError(.fileWriteUnknown) }
            let outer = try ChaChaPoly.seal(bytes, using: ShortFictionAnthology.concertHallAcoustics(outerKey), authenticating: context)
            return outer.combined
        }

        let png = output.appendingPathComponent("MuietCafeWorkCorner.png")
        let encrypted2x = try seal(page2x, scale: 2)
        let encrypted3x = try pages["3x"].map { try seal($0, scale: 3) } ?? Data()
        try writePNG(page2x: encrypted2x, page3x: encrypted3x, to: png)

        let keys = """
        enum AllergySymbolKey {
            static let rusticRootMash = "\(innerKey)"
            static let steamedPorkBuns = "\(outerKey)"
        }

        """
        try Data(keys.utf8).write(to: output.appendingPathComponent("AllergySymbolKey.swift"))
    }
}
