import Foundation

public enum DatabaseFormulaValue: Equatable, Sendable {
    case empty
    case number(Double)
    case text(String)
    case bool(Bool)
    case error(String)

    public var displayString: String {
        switch self {
        case .empty:
            return ""
        case .number(let value):
            if value.rounded() == value, value >= Double(Int.min), value <= Double(Int.max) {
                return String(Int(value))
            }
            return String(value)
        case .text(let value):
            return value
        case .bool(let value):
            return value ? "true" : "false"
        case .error(let message):
            return "⚠️ \(message)"
        }
    }

    public var isTruthy: Bool {
        switch self {
        case .empty, .error:
            return false
        case .bool(let value):
            return value
        case .number(let value):
            return value != 0
        case .text(let value):
            return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}

/// Minimal formula evaluator: `prop("Name")`, literals, `+-*/`, parentheses, `if(c, a, b)`.
public enum DatabaseFormula {
    public static func evaluate(
        expression: String,
        row: DatabaseRow,
        properties: [DatabaseProperty]
    ) -> DatabaseFormulaValue {
        let trimmed = expression.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }
        do {
            var parser = try Parser(trimmed)
            let value = try parser.parseExpression()
            try parser.expectEnd()
            return try value.eval(row: row, properties: properties)
        } catch let error as FormulaError {
            return .error(error.message)
        } catch {
            return .error("无效公式")
        }
    }

    public static func display(
        for property: DatabaseProperty,
        row: DatabaseRow,
        in document: DatabaseDocument
    ) -> String {
        guard property.type == .formula else { return "" }
        return evaluate(
            expression: property.formulaExpression ?? "",
            row: row,
            properties: document.properties
        ).displayString
    }
}

private enum FormulaError: Error {
    case message(String)
    var message: String {
        switch self {
        case .message(let text): return text
        }
    }
}

private enum Token: Equatable {
    case number(Double)
    case string(String)
    case ident(String)
    case plus, minus, star, slash
    case lParen, rParen, comma
    case eof
}

private struct Lexer {
    let chars: [Character]
    var index = 0

    init(_ source: String) {
        chars = Array(source)
    }

    mutating func next() throws -> Token {
        skipWhitespace()
        guard index < chars.count else { return .eof }
        let ch = chars[index]
        switch ch {
        case "+":
            index += 1
            return .plus
        case "-":
            index += 1
            return .minus
        case "*":
            index += 1
            return .star
        case "/":
            index += 1
            return .slash
        case "(":
            index += 1
            return .lParen
        case ")":
            index += 1
            return .rParen
        case ",":
            index += 1
            return .comma
        case "\"":
            return try readString()
        default:
            if ch.isNumber || ch == "." {
                return try readNumber()
            }
            if ch.isLetter || ch == "_" {
                return readIdent()
            }
            throw FormulaError.message("意外字符 \(ch)")
        }
    }

    private mutating func skipWhitespace() {
        while index < chars.count, chars[index].isWhitespace {
            index += 1
        }
    }

    private mutating func readString() throws -> Token {
        index += 1
        var result = ""
        while index < chars.count {
            let ch = chars[index]
            if ch == "\"" {
                index += 1
                return .string(result)
            }
            if ch == "\\" {
                index += 1
                guard index < chars.count else { throw FormulaError.message("未结束的字符串") }
                result.append(chars[index])
                index += 1
                continue
            }
            result.append(ch)
            index += 1
        }
        throw FormulaError.message("未结束的字符串")
    }

    private mutating func readNumber() throws -> Token {
        let start = index
        while index < chars.count, chars[index].isNumber || chars[index] == "." {
            index += 1
        }
        let slice = String(chars[start..<index])
        guard let value = Double(slice) else {
            throw FormulaError.message("无效数字")
        }
        return .number(value)
    }

    private mutating func readIdent() -> Token {
        let start = index
        while index < chars.count {
            let ch = chars[index]
            if ch.isLetter || ch.isNumber || ch == "_" {
                index += 1
            } else {
                break
            }
        }
        return .ident(String(chars[start..<index]))
    }
}

private indirect enum AST {
    case number(Double)
    case text(String)
    case prop(String)
    case unaryMinus(AST)
    case binary(AST, op: Token, AST)
    case ifCall(AST, AST, AST)

    func eval(row: DatabaseRow, properties: [DatabaseProperty]) throws -> DatabaseFormulaValue {
        switch self {
        case .number(let value):
            return .number(value)
        case .text(let value):
            return .text(value)
        case .prop(let name):
            return try resolveProp(name: name, row: row, properties: properties)
        case .unaryMinus(let expr):
            let value = try expr.eval(row: row, properties: properties)
            guard case .number(let number) = value else {
                throw FormulaError.message("一元减号需要数字")
            }
            return .number(-number)
        case .binary(let lhsAST, let op, let rhsAST):
            let lhs = try lhsAST.eval(row: row, properties: properties)
            let rhs = try rhsAST.eval(row: row, properties: properties)
            return try applyBinary(lhs: lhs, op: op, rhs: rhs)
        case .ifCall(let condAST, let thenAST, let elseAST):
            let cond = try condAST.eval(row: row, properties: properties)
            if cond.isTruthy {
                return try thenAST.eval(row: row, properties: properties)
            }
            return try elseAST.eval(row: row, properties: properties)
        }
    }

    private func resolveProp(
        name: String,
        row: DatabaseRow,
        properties: [DatabaseProperty]
    ) throws -> DatabaseFormulaValue {
        guard let property = properties.first(where: {
            $0.name == name && $0.type != .formula
        }) else {
            throw FormulaError.message("未知属性 \(name)")
        }
        let cell = row.cell(for: property.id)
        switch property.type {
        case .title, .text:
            return .text(cell.text ?? "")
        case .number:
            guard let number = cell.number else { return .empty }
            return .number(number)
        case .checkbox:
            return .bool(cell.checkbox == true)
        case .select:
            guard let optionID = cell.selectOptionID,
                  let option = property.options.first(where: { $0.id == optionID })
            else {
                return .empty
            }
            return .text(option.name)
        case .date:
            guard let date = cell.date else { return .empty }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            return .text(formatter.string(from: date))
        case .relation:
            return .number(Double(cell.relatedRowIDs.count))
        case .formula:
            throw FormulaError.message("公式不能引用公式")
        case .rollup:
            throw FormulaError.message("公式不能引用汇总")
        }
    }

    private func applyBinary(
        lhs: DatabaseFormulaValue,
        op: Token,
        rhs: DatabaseFormulaValue
    ) throws -> DatabaseFormulaValue {
        if op == .plus, case .text(let left) = lhs, case .text(let right) = rhs {
            return .text(left + right)
        }
        if op == .plus, case .text(let left) = lhs {
            return .text(left + rhs.displayString)
        }
        if op == .plus, case .text(let right) = rhs {
            return .text(lhs.displayString + right)
        }

        guard case .number(let left) = lhs, case .number(let right) = rhs else {
            throw FormulaError.message("算术运算需要数字")
        }
        switch op {
        case .plus: return .number(left + right)
        case .minus: return .number(left - right)
        case .star: return .number(left * right)
        case .slash:
            guard right != 0 else { throw FormulaError.message("除以零") }
            return .number(left / right)
        default:
            throw FormulaError.message("无效运算符")
        }
    }
}

private struct Parser {
    var lexer: Lexer
    var current: Token

    init(_ source: String) throws {
        lexer = Lexer(source)
        current = try lexer.next()
    }

    mutating func parseExpression() throws -> AST {
        try parseAdd()
    }

    mutating func expectEnd() throws {
        guard current == .eof else {
            throw FormulaError.message("公式末尾有多余内容")
        }
    }

    private mutating func parseAdd() throws -> AST {
        var node = try parseMul()
        while current == .plus || current == .minus {
            let op = current
            try advance()
            let rhs = try parseMul()
            node = .binary(node, op: op, rhs)
        }
        return node
    }

    private mutating func parseMul() throws -> AST {
        var node = try parseUnary()
        while current == .star || current == .slash {
            let op = current
            try advance()
            let rhs = try parseUnary()
            node = .binary(node, op: op, rhs)
        }
        return node
    }

    private mutating func parseUnary() throws -> AST {
        if current == .minus {
            try advance()
            return .unaryMinus(try parseUnary())
        }
        return try parsePrimary()
    }

    private mutating func parsePrimary() throws -> AST {
        switch current {
        case .number(let value):
            try advance()
            return .number(value)
        case .string(let value):
            try advance()
            return .text(value)
        case .ident(let name):
            try advance()
            if name == "prop" {
                try expect(.lParen)
                guard case .string(let propName) = current else {
                    throw FormulaError.message("prop() 需要字符串列名")
                }
                try advance()
                try expect(.rParen)
                return .prop(propName)
            }
            if name == "if" {
                try expect(.lParen)
                let cond = try parseExpression()
                try expect(.comma)
                let thenExpr = try parseExpression()
                try expect(.comma)
                let elseExpr = try parseExpression()
                try expect(.rParen)
                return .ifCall(cond, thenExpr, elseExpr)
            }
            throw FormulaError.message("未知函数 \(name)")
        case .lParen:
            try advance()
            let expr = try parseExpression()
            try expect(.rParen)
            return expr
        default:
            throw FormulaError.message("无效表达式")
        }
    }

    private mutating func advance() throws {
        current = try lexer.next()
    }

    private mutating func expect(_ token: Token) throws {
        guard current == token else {
            throw FormulaError.message("期望 \(token)")
        }
        try advance()
    }
}
