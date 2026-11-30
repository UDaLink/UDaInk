import Foundation

/// 仅写入 Store 模式的 ZIP。DOCX 只需要打包少量 XML，不需要压缩；
/// 这样避免依赖系统 `zip` 命令，也能被单元测试直接检查。
struct UDaZipWriter {
    private struct Entry {
        var name: String
        var data: Data
        var crc: UInt32
        var localHeaderOffset: UInt32
        var dosTime: UInt16
        var dosDate: UInt16
    }

    private var entries: [Entry] = []
    private var date: Date

    init(date: Date = Date()) {
        self.date = date
    }

    mutating func addFile(name: String, data: Data) {
        let (dosTime, dosDate) = Self.dosTimestamp(for: date)
        entries.append(
            Entry(
                name: name,
                data: data,
                crc: Self.crc32(data),
                localHeaderOffset: 0,
                dosTime: dosTime,
                dosDate: dosDate
            )
        )
    }

    mutating func makeData() -> Data {
        var output = Data()
        for index in entries.indices {
            entries[index].localHeaderOffset = UInt32(output.count)
            let entry = entries[index]
            output.appendUInt32(0x0403_4B50)
            output.appendUInt16(20)                       // version needed
            output.appendUInt16(0x0800)                   // UTF-8 names
            output.appendUInt16(0)                        // store
            output.appendUInt16(entry.dosTime)
            output.appendUInt16(entry.dosDate)
            output.appendUInt32(entry.crc)
            output.appendUInt32(UInt32(entry.data.count))
            output.appendUInt32(UInt32(entry.data.count))
            output.appendUInt16(UInt16(entry.name.utf8.count))
            output.appendUInt16(0)                        // extra
            output.append(contentsOf: entry.name.utf8)
            output.append(entry.data)
        }

        let centralDirectoryOffset = UInt32(output.count)
        for entry in entries {
            output.appendUInt32(0x0201_4B50)
            output.appendUInt16(20)                       // version made by
            output.appendUInt16(20)                       // version needed
            output.appendUInt16(0x0800)
            output.appendUInt16(0)
            output.appendUInt16(entry.dosTime)
            output.appendUInt16(entry.dosDate)
            output.appendUInt32(entry.crc)
            output.appendUInt32(UInt32(entry.data.count))
            output.appendUInt32(UInt32(entry.data.count))
            output.appendUInt16(UInt16(entry.name.utf8.count))
            output.appendUInt16(0)                        // extra
            output.appendUInt16(0)                        // comment
            output.appendUInt16(0)                        // disk
            output.appendUInt16(0)                        // internal attributes
            output.appendUInt32(0)                        // external attributes
            output.appendUInt32(entry.localHeaderOffset)
            output.append(contentsOf: entry.name.utf8)
        }

        let centralDirectorySize = UInt32(output.count) - centralDirectoryOffset
        output.appendUInt32(0x0605_4B50)
        output.appendUInt16(0)
        output.appendUInt16(0)
        output.appendUInt16(UInt16(entries.count))
        output.appendUInt16(UInt16(entries.count))
        output.appendUInt32(centralDirectorySize)
        output.appendUInt32(centralDirectoryOffset)
        output.appendUInt16(0)
        return output
    }

    private static func dosTimestamp(for date: Date) -> (UInt16, UInt16) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = max(1980, min(2107, components.year ?? 1980))
        let month = max(1, min(12, components.month ?? 1))
        let day = max(1, min(31, components.day ?? 1))
        let hour = max(0, min(23, components.hour ?? 0))
        let minute = max(0, min(59, components.minute ?? 0))
        let second = max(0, min(59, components.second ?? 0))
        let dosTime = UInt16((hour << 11) | (minute << 5) | (second / 2))
        let dosDate = UInt16(((year - 1980) << 9) | (month << 5) | day)
        return (dosTime, dosDate)
    }

    private static let crcTable: [UInt32] = {
        (0..<256).map { value in
            var crc = UInt32(value)
            for _ in 0..<8 {
                crc = (crc & 1) == 1 ? (0xEDB8_8320 ^ (crc >> 1)) : (crc >> 1)
            }
            return crc
        }
    }()

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            let index = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = crcTable[index] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendUInt32(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}
