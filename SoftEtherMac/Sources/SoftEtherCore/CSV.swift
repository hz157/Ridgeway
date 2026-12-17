import Foundation

/// Minimal RFC 4180-style CSV reader used to parse `vpncmd /CSV` output.
public enum CSVParser {
    public static func parse(_ input: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = input.makeIterator()
        var pending: Character?

        func endField() {
            row.append(field)
            field = ""
        }

        func endRow() {
            endField()
            if row.count > 1 || (row.count == 1 && !row[0].isEmpty) {
                rows.append(row)
            }
            row = []
        }

        while let char = pending ?? iterator.next() {
            pending = nil
            if inQuotes {
                if char == "\"" {
                    if let next = iterator.next() {
                        if next == "\"" {
                            field.append("\"")
                        } else {
                            inQuotes = false
                            pending = next
                        }
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(char)
                }
            } else {
                switch char {
                case "\"":
                    inQuotes = true
                case ",":
                    endField()
                case "\n":
                    endRow()
                case "\r":
                    // Ignore; \r\n is handled by the following \n.
                    break
                default:
                    field.append(char)
                }
            }
        }

        if inQuotes || !field.isEmpty || !row.isEmpty {
            endRow()
        }

        // Strip a UTF-8 BOM from the first cell if present.
        if var first = rows.first, var cell = first.first {
            if cell.hasPrefix("\u{FEFF}") {
                cell.removeFirst()
                first[0] = cell
                rows[0] = first
            }
        }
        return rows
    }

    /// Converts two-column output into a dictionary. Header rows are ignored when
    /// they match the usual "Item"/"Value" shape.
    public static func twoColumnDictionary(_ input: String) -> [String: String] {
        var result: [String: String] = [:]
        let rows = parse(input)
        for row in rows where row.count >= 2 {
            let key = row[0].trimmingCharacters(in: .whitespaces)
            let value = row[1].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            if key == "Item" || key == "项目" || key == "項目" { continue }
            result[key] = value
        }
        return result
    }
}
