import Foundation
import SQLite3

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

enum SQLiteError: Error, LocalizedError {
    case openFailed(String)
    case executeFailed(String)
    case prepareFailed(String)
    case stepFailed(String)

    var errorDescription: String? {
        switch self {
        case .openFailed(let msg): return "SQLite open failed: \(msg)"
        case .executeFailed(let msg): return "SQLite execute failed: \(msg)"
        case .prepareFailed(let msg): return "SQLite prepare failed: \(msg)"
        case .stepFailed(let msg): return "SQLite step failed: \(msg)"
        }
    }
}

enum SQLiteValue {
    case integer(Int64)
    case real(Double)
    case text(String)
    case null

    static func optionalText(_ value: String?) -> SQLiteValue {
        guard let value else { return .null }
        return .text(value)
    }

    static func optionalInt(_ value: Int?) -> SQLiteValue {
        guard let value else { return .null }
        return .integer(Int64(value))
    }

    static func optionalDouble(_ value: Double?) -> SQLiteValue {
        guard let value else { return .null }
        return .real(value)
    }

    static func bool(_ value: Bool) -> SQLiteValue {
        .integer(value ? 1 : 0)
    }

    static func date(_ value: Date?) -> SQLiteValue {
        guard let value else { return .null }
        return .real(value.timeIntervalSince1970)
    }
}

final class SQLiteRow {
    private let stmt: OpaquePointer

    init(stmt: OpaquePointer) {
        self.stmt = stmt
    }

    func int64(_ index: Int32) -> Int64 {
        sqlite3_column_int64(stmt, index)
    }

    func optionalInt(_ index: Int32) -> Int? {
        sqlite3_column_type(stmt, index) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(stmt, index))
    }

    func int(_ index: Int32) -> Int {
        Int(sqlite3_column_int64(stmt, index))
    }

    func double(_ index: Int32) -> Double {
        sqlite3_column_double(stmt, index)
    }

    func optionalDouble(_ index: Int32) -> Double? {
        sqlite3_column_type(stmt, index) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, index)
    }

    func bool(_ index: Int32) -> Bool {
        sqlite3_column_int64(stmt, index) != 0
    }

    func string(_ index: Int32) -> String {
        guard let cString = sqlite3_column_text(stmt, index) else { return "" }
        return String(cString: cString)
    }

    func optionalString(_ index: Int32) -> String? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL,
              let cString = sqlite3_column_text(stmt, index) else {
            return nil
        }
        return String(cString: cString)
    }

    func optionalDate(_ index: Int32) -> Date? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return Date(timeIntervalSince1970: sqlite3_column_double(stmt, index))
    }

    func date(_ index: Int32) -> Date {
        Date(timeIntervalSince1970: sqlite3_column_double(stmt, index))
    }
}

/// Lightweight, zero-dependency SQLite3 wrapper with WAL mode and transactions.
final class SQLiteDatabase {
    private var db: OpaquePointer?

    init(path: String) throws {
        var pointer: OpaquePointer?
        if sqlite3_open_v2(
            path,
            &pointer,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
            nil
        ) != SQLITE_OK {
            let msg = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            sqlite3_close(pointer)
            throw SQLiteError.openFailed(msg)
        }
        self.db = pointer
        try execute("PRAGMA foreign_keys = ON;")
        try execute("PRAGMA journal_mode = WAL;")
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    func execute(_ sql: String) throws {
        var errMsg: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &errMsg) != SQLITE_OK {
            let message = errMsg.map { String(cString: $0) } ?? currentError()
            sqlite3_free(errMsg)
            throw SQLiteError.executeFailed(message)
        }
    }

    @discardableResult
    func run(_ sql: String, bindings: [SQLiteValue] = []) throws -> Int64 {
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(bindings, to: stmt)
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else {
            throw SQLiteError.stepFailed(currentError())
        }
        return sqlite3_last_insert_rowid(db)
    }

    func query<T>(_ sql: String, bindings: [SQLiteValue] = [], map: (SQLiteRow) -> T) throws -> [T] {
        let stmt = try prepare(sql)
        defer { sqlite3_finalize(stmt) }
        try bind(bindings, to: stmt)

        var results: [T] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW {
                results.append(map(SQLiteRow(stmt: stmt)))
            } else if rc == SQLITE_DONE {
                break
            } else {
                throw SQLiteError.stepFailed(currentError())
            }
        }
        return results
    }

    func transaction(_ body: () throws -> Void) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION;")
        do {
            try body()
            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) != SQLITE_OK {
            throw SQLiteError.prepareFailed(currentError())
        }
        guard let stmt else {
            throw SQLiteError.prepareFailed("Statement was nil")
        }
        return stmt
    }

    private func bind(_ values: [SQLiteValue], to stmt: OpaquePointer) throws {
        for (idx, value) in values.enumerated() {
            let paramIndex = Int32(idx + 1)
            let rc: Int32
            switch value {
            case .integer(let v):
                rc = sqlite3_bind_int64(stmt, paramIndex, v)
            case .real(let v):
                rc = sqlite3_bind_double(stmt, paramIndex, v)
            case .text(let v):
                rc = sqlite3_bind_text(stmt, paramIndex, v, -1, sqliteTransient)
            case .null:
                rc = sqlite3_bind_null(stmt, paramIndex)
            }
            if rc != SQLITE_OK {
                throw SQLiteError.prepareFailed(currentError())
            }
        }
    }

    private func currentError() -> String {
        guard let db else { return "Database closed" }
        return String(cString: sqlite3_errmsg(db))
    }
}
