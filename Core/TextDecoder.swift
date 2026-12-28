import Foundation
import CoreFoundation

enum TextCharset: Int, Codable, CaseIterable, Hashable {
    case automatic = 0, utf8 = 1, utf16LE = 2, utf16BE = 3, gb18030 = 4, gbk = 5, big5 = 6
    var label: String {
        switch self {
        case .automatic: return "charset_auto"
        case .utf8: return "UTF-8"
        case .utf16LE: return "UTF-16LE"
        case .utf16BE: return "UTF-16BE"
        case .gb18030: return "GB18030"
        case .gbk: return "GBK"
        case .big5: return "Big5"
        }
    }
    var encoding: String.Encoding? {
        switch self {
        case .automatic: return nil
        case .utf8: return .utf8
        case .utf16LE: return .utf16LittleEndian
        case .utf16BE: return .utf16BigEndian
        case .gb18030: return Self.cf(UInt32(CFStringEncodings.GB_18030_2000.rawValue))
        case .gbk: return Self.cf(UInt32(CFStringEncodings.GBK_95.rawValue))
        case .big5: return Self.cf(UInt32(CFStringEncodings.big5.rawValue))
        }
    }
    private static func cf(_ value: UInt32) -> String.Encoding? {
        guard CFStringIsEncodingAvailable(value) else { return nil }
        let encoding = CFStringConvertEncodingToNSStringEncoding(value)
        return encoding == UInt(kCFStringEncodingInvalidId) ? nil : String.Encoding(rawValue: encoding)
    }
}
enum TextDecoder {
    static let maxBytes = 64 * 1024 * 1024
    static func decode(_ data: Data, preferred: TextCharset = .automatic) throws -> (text: String, charset: TextCharset) {
        guard data.count <= maxBytes else { throw DocumentError.tooLarge }
        func decoded(_ charset: TextCharset) -> String? {
            guard let encoding = charset.encoding, let text = String(data: data, encoding: encoding) else { return nil }
            return ChapterParser.normalize(text)
        }
        if preferred != .automatic {
            guard let text = decoded(preferred) else { throw DocumentError.corrupt }
            return (text, preferred)
        }
        let head = Array(data.prefix(4))
        let bom: TextCharset? = head.starts(with: [0xEF, 0xBB, 0xBF]) ? .utf8 : head.starts(with: [0xFF, 0xFE]) ? .utf16LE : head.starts(with: [0xFE, 0xFF]) ? .utf16BE : nil
        if let bom = bom, let text = decoded(bom) { return (text, bom) }
        let sample = Data(data.prefix(64 * 1024))
        let utf8 = decoded(.utf8)
        // Sparse embedded NULs in otherwise valid UTF-8 are not sufficient
        // evidence. ASCII UTF-16 is also valid UTF-8, but has dense parity NULs.
        if sample.count >= 4, data.count % 2 == 0 {
            let bytes = Array(sample)
            let pairs = bytes.count / 2
            let even = stride(from: 0, to: pairs * 2, by: 2).filter { bytes[$0] == 0 }.count
            let odd = stride(from: 1, to: pairs * 2, by: 2).filter { bytes[$0] == 0 }.count
            let dominant = max(even, odd), minority = min(even, odd)
            let minimum = utf8 == nil ? max(1, pairs / 32) : max(1, (pairs + 2) / 3)
            if dominant >= minimum, dominant > minority, dominant >= minority * 2 {
                let charset: TextCharset = odd > even ? .utf16LE : .utf16BE
                if let text = decoded(charset), score(text) > -1 { return (text, charset) }
            }
        }
        if let text = utf8 { return (text, .utf8) }
        var best: (String, TextCharset, Double)?
        for charset in [TextCharset.gb18030, .gbk, .big5] {
            guard let encoding = charset.encoding else { continue }
            var quality: Double?
            // Trim only the detection sample, never bytes from the document.
            for trim in 0...3 where sample.count >= trim {
                if let text = String(data: sample.prefix(sample.count - trim), encoding: encoding) {
                    let measured = score(text) + byteLegality(sample, charset: charset)
                    quality = max(quality ?? -Double.infinity, measured)
                }
            }
            if let quality = quality, let text = decoded(charset), quality > (best?.2 ?? -Double.infinity) { best = (text, charset, quality) }
        }
        guard let best = best else { throw DocumentError.corrupt }
        return (best.0, best.1)
    }
    private static func score(_ text: String) -> Double {
        var score = 0.0
        let scalars = text.unicodeScalars
        for scalar in scalars {
            switch scalar.value {
            case 0x4E00...0x9FFF: score += 1
            case 0x3000...0x303F, 0xFF00...0xFFEF: score += 1.2
            case 0xE000...0xF8FF, 0xFFFD: score -= 10
            case 0...8, 14...31, 127...159: score -= 20
            default: break
            }
        }
        return score / Double(max(1, scalars.count))
    }
    private static func byteLegality(_ data: Data, charset: TextCharset) -> Double {
        let bytes = Array(data); var i = 0; var bad = 0
        while i < bytes.count {
            let b = bytes[i]
            if b < 0x80 { i += 1; continue }
            guard b >= 0x81, b <= 0xFE, i + 1 < bytes.count else { bad += 1; i += 1; continue }
            let c = bytes[i + 1]
            if charset == .gb18030, (0x30...0x39).contains(c), i + 3 < bytes.count,
               (0x81...0xFE).contains(bytes[i + 2]), (0x30...0x39).contains(bytes[i + 3]) { i += 4; continue }
            let valid = charset == .big5 ? ((0x40...0x7E).contains(c) || (0xA1...0xFE).contains(c)) : ((0x40...0xFE).contains(c) && c != 0x7F)
            if !valid { bad += 1 }; i += 2
        }
        return -Double(bad) / Double(max(1, bytes.count)) * 20
    }
}
