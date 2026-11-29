// Reading stored JSON forgivingly: a field of the wrong type costs that field, not the
// whole record, and an array keeps the elements it can read rather than failing on the
// one it cannot. The rules for what counts as absent are the prototype's, which is what
// lets the parity fixtures — written in the prototype's shapes — decode straight into
// these types. Whether saved data goes through here too is decided with storage.

extension KeyedDecodingContainer {
    func string(_ key: Key) -> String? {
        (try? decodeIfPresent(String.self, forKey: key)) ?? nil
    }

    /// A string where empty means absent — the web app tests these for truthiness, so
    /// "" and null behave the same in every rule.
    func nonEmptyString(_ key: Key) -> String? {
        guard let s = string(key), !s.isEmpty else { return nil }
        return s
    }

    /// A whole number, from a JSON integer or a float with nothing after the point.
    func int(_ key: Key) -> Int? {
        if let i = (try? decodeIfPresent(Int.self, forKey: key)) ?? nil { return i }
        if let d = (try? decodeIfPresent(Double.self, forKey: key)) ?? nil,
           d.isFinite, d == d.rounded(.towardZero), abs(d) < 9.0e15 {
            return Int(d)
        }
        return nil
    }

    /// JavaScript truthiness, for fields the web app reads as `if (x.field)`.
    func truthy(_ key: Key) -> Bool {
        ((try? decodeIfPresent(Truthy.self, forKey: key)) ?? nil)?.value ?? false
    }

    /// The elements that decode; the ones that do not are dropped, not fatal.
    func lossy<T: Decodable>(_ type: [T].Type, _ key: Key) -> [T]? {
        guard let wrapped = (try? decodeIfPresent([Lossy<T>].self, forKey: key)) ?? nil else { return nil }
        return wrapped.compactMap(\.value)
    }
}

/// One element of an array that may not be what it claims.
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

/// Any JSON value, read as JavaScript would read it in an `if`.
struct Truthy: Decodable {
    let value: Bool
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { value = false }
        else if let b = try? c.decode(Bool.self) { value = b }
        else if let d = try? c.decode(Double.self) { value = d != 0 && !d.isNaN }
        else if let s = try? c.decode(String.self) { value = !s.isEmpty }
        else { value = true } // an object or an array
    }
}

/// The keys a stored type does not know about are ignored rather than rejected.
struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init(_ s: String) { stringValue = s }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

extension Array {
    /// Sorted, keeping equal elements in the order they came — which JavaScript's sort
    /// guarantees and Swift's does not promise. Several rules lean on it: tasks that tie
    /// keep the order they were added in.
    public func stableSorted(by areInIncreasingOrder: (Element, Element) -> Bool) -> [Element] {
        enumerated()
            .sorted { a, b in
                if areInIncreasingOrder(a.element, b.element) { return true }
                if areInIncreasingOrder(b.element, a.element) { return false }
                return a.offset < b.offset
            }
            .map(\.element)
    }
}
