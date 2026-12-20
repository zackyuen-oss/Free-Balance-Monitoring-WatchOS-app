import Foundation

/// Minimal dependency-free .xlsx writer (an .xlsx is a ZIP of XML files).
/// Opens in Excel, Numbers, Google Sheets and LibreOffice.
enum XLSXWriter {

    static func workbook(sheets: [Table]) -> Data {
        var zip = ZipBuilder()

        var contentTypes = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>"#
        for i in sheets.indices {
            contentTypes += #"<Override PartName="/xl/worksheets/sheet\#(i + 1).xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"#
        }
        contentTypes += "</Types>"
        zip.add("[Content_Types].xml", contentTypes)

        zip.add("_rels/.rels", #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"#)

        var wb = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>"#
        var rels = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">"#
        for (i, t) in sheets.enumerated() {
            wb += #"<sheet name="\#(esc(t.name))" sheetId="\#(i + 1)" r:id="rId\#(i + 1)"/>"#
            rels += #"<Relationship Id="rId\#(i + 1)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet\#(i + 1).xml"/>"#
            zip.add("xl/worksheets/sheet\(i + 1).xml", sheetXML(t))
        }
        wb += "</sheets></workbook>"
        rels += #"<Relationship Id="rId\#(sheets.count + 1)" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>"#
        zip.add("xl/workbook.xml", wb)
        zip.add("xl/_rels/workbook.xml.rels", rels)

        // Styles: 0 default, 1 date-time, 2 bold header, 3 date only
        zip.add("xl/styles.xml", #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><numFmts count="2"><numFmt numFmtId="164" formatCode="yyyy-mm-dd hh:mm"/><numFmt numFmtId="165" formatCode="yyyy-mm-dd"/></numFmts><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="4"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="164" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/><xf numFmtId="165" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs></styleSheet>"#)

        return zip.finish()
    }

    // MARK: - Sheet XML

    private static func sheetXML(_ t: Table) -> String {
        var x = #"<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><cols><col min="1" max="\#(max(t.header.count, 1))" width="24" customWidth="1"/></cols><sheetData>"#

        x += #"<row r="1">"#
        for (c, h) in t.header.enumerated() {
            x += #"<c r="\#(col(c))1" t="inlineStr" s="2"><is><t xml:space="preserve">\#(esc(h))</t></is></c>"#
        }
        x += "</row>"

        for (r, row) in t.rows.enumerated() {
            let rn = r + 2
            x += #"<row r="\#(rn)">"#
            for (c, cell) in row.enumerated() {
                let ref = "\(col(c))\(rn)"
                switch cell {
                case .text(let s):
                    x += #"<c r="\#(ref)" t="inlineStr"><is><t xml:space="preserve">\#(esc(s))</t></is></c>"#
                case .number(let v):
                    if v.isFinite { x += #"<c r="\#(ref)"><v>\#(v)</v></c>"# }
                case .date(let d):
                    x += #"<c r="\#(ref)" s="1"><v>\#(serial(d))</v></c>"#
                case .day(let d):
                    x += #"<c r="\#(ref)" s="3"><v>\#(serial(d))</v></c>"#
                case .empty:
                    break
                }
            }
            x += "</row>"
        }
        x += "</sheetData></worksheet>"
        return x
    }

    private static func col(_ i: Int) -> String {
        String(Character(UnicodeScalar(UInt8(65 + min(i, 25)))))
    }

    /// Excel serial date in the viewer's local time.
    private static func serial(_ d: Date) -> Double {
        (d.timeIntervalSince1970 + Double(TimeZone.current.secondsFromGMT(for: d))) / 86400 + 25569
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
         .replacingOccurrences(of: "<", with: "&lt;")
         .replacingOccurrences(of: ">", with: "&gt;")
         .replacingOccurrences(of: "\"", with: "&quot;")
    }
}

// MARK: - Tiny ZIP writer (stored, no compression)

struct ZipBuilder {
    private struct Entry { let name: String; let crc: UInt32; let size: UInt32; let offset: UInt32 }
    private var body = Data()
    private var entries: [Entry] = []

    private static let crcTable: [UInt32] = (0..<256).map { i in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? (0xEDB88320 ^ (c >> 1)) : (c >> 1) }
        return c
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in data { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }

    private static var dosStamp: (time: UInt16, date: UInt16) {
        let p = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date())
        let time = UInt16((p.hour ?? 0) << 11 | (p.minute ?? 0) << 5 | ((p.second ?? 0) / 2))
        let date = UInt16(((p.year ?? 1980) - 1980) << 9 | (p.month ?? 1) << 5 | (p.day ?? 1))
        return (time, date)
    }

    mutating func add(_ name: String, _ text: String) {
        let data = Data(text.utf8)
        let nameData = Data(name.utf8)
        let crc = Self.crc32(data)
        let (time, date) = Self.dosStamp
        let offset = UInt32(body.count)

        body.le32(0x04034b50)
        body.le16(20); body.le16(0); body.le16(0)           // version, flags, method = stored
        body.le16(time); body.le16(date)
        body.le32(crc)
        body.le32(UInt32(data.count)); body.le32(UInt32(data.count))
        body.le16(UInt16(nameData.count)); body.le16(0)
        body.append(nameData)
        body.append(data)

        entries.append(Entry(name: name, crc: crc, size: UInt32(data.count), offset: offset))
    }

    func finish() -> Data {
        var out = body
        let (time, date) = Self.dosStamp
        let cdStart = UInt32(out.count)
        for e in entries {
            let nameData = Data(e.name.utf8)
            out.le32(0x02014b50)
            out.le16(20); out.le16(20); out.le16(0); out.le16(0)
            out.le16(time); out.le16(date)
            out.le32(e.crc); out.le32(e.size); out.le32(e.size)
            out.le16(UInt16(nameData.count))
            out.le16(0); out.le16(0); out.le16(0); out.le16(0)
            out.le32(0)
            out.le32(e.offset)
            out.append(nameData)
        }
        let cdSize = UInt32(out.count) - cdStart
        out.le32(0x06054b50)
        out.le16(0); out.le16(0)
        out.le16(UInt16(entries.count)); out.le16(UInt16(entries.count))
        out.le32(cdSize); out.le32(cdStart)
        out.le16(0)
        return out
    }
}

private extension Data {
    mutating func le16(_ v: UInt16) {
        append(UInt8(v & 0xFF)); append(UInt8(v >> 8))
    }
    mutating func le32(_ v: UInt32) {
        for shift in stride(from: 0, to: 32, by: 8) { append(UInt8((v >> UInt32(shift)) & 0xFF)) }
    }
}
