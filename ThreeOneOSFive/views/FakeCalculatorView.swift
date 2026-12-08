import SwiftUI

struct FakeCalculatorView: View {
    var onUnlock: () -> Void

    @State private var display = "0"
    @State private var current = "0"
    @State private var previous: Double?
    @State private var operation: String?
    @State private var shouldResetDisplay = false
    @State private var expressionHistory: [String] = []

    private let buttons: [[String]] = [
        ["AC", "±", "%", "÷"],
        ["7", "8", "9", "×"],
        ["4", "5", "6", "−"],
        ["1", "2", "3", "+"],
        ["0", ".", "="]
    ]

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            let buttonSize = min(
                (geo.size.width - 40 - 12 * 3) / 4,
                (geo.size.height - (isLandscape ? 80 : 140) - 12 * 4) / 5
            )

            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 12) {
                    Spacer(minLength: isLandscape ? 12 : 40)

                    // Display
                    HStack {
                        Spacer()
                        Text(display)
                            .font(.system(size: min(72, buttonSize * 1.6), weight: .thin, design: .rounded))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                            .padding(.horizontal, 24)
                    }
                    .frame(height: isLandscape ? 60 : 100)

                    // Buttons
                    VStack(spacing: 12) {
                        ForEach(0..<buttons.count, id: \.self) { row in
                            HStack(spacing: 12) {
                                ForEach(buttons[row], id: \.self) { label in
                                    CalculatorButton(
                                        label: label,
                                        size: buttonSize,
                                        isWide: label == "0"
                                    ) {
                                        handleTap(label)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, isLandscape ? 12 : 28)
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden(true)
    }

    private func handleTap(_ label: String) {
        switch label {
        case "AC":
            display = "0"
            current = "0"
            previous = nil
            operation = nil
            shouldResetDisplay = false
            expressionHistory = []
        case "±":
            if let value = Double(current) {
                current = String(-value)
                display = format(current)
            }
        case "%":
            if let value = Double(current) {
                current = String(value / 100)
                display = format(current)
            }
        case "÷", "×", "−", "+":
            if let value = Double(current) {
                if let prev = previous, let op = operation {
                    let result = apply(op, prev, value)
                    previous = result
                    display = format(String(result))
                    current = String(result)
                } else {
                    previous = value
                }
            }
            operation = label
            shouldResetDisplay = true
            expressionHistory.append(label)
        case "=":
            guard let op = operation, let prev = previous, let value = Double(current) else { return }
            let result = apply(op, prev, value)
            display = format(String(result))
            current = String(result)

            // Detect 2 + 2 = 4 (or any path that yields the classic unlock)
            let isUnlock = abs(result - 4.0) < 0.0001 &&
                expressionHistory.contains("+") &&
                (abs(prev - 2.0) < 0.0001 || abs(value - 2.0) < 0.0001)

            // More reliable: user typed something that evaluates to 4 after pressing =
            // We accept any calculation that ends in exactly 4 as unlock for simplicity,
            // but prefer the classic 2+2.
            if abs(result - 4.0) < 0.0001 {
                // Small delay so the user sees "4"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    onUnlock()
                }
            }

            previous = nil
            operation = nil
            shouldResetDisplay = true
            expressionHistory = []
        case ".":
            if shouldResetDisplay {
                current = "0."
                shouldResetDisplay = false
            } else if !current.contains(".") {
                current += "."
            }
            display = current
        default: // digits
            if shouldResetDisplay || current == "0" {
                current = label
                shouldResetDisplay = false
            } else {
                current += label
            }
            display = current
            expressionHistory.append(label)
        }
    }

    private func apply(_ op: String, _ a: Double, _ b: Double) -> Double {
        switch op {
        case "÷": return b == 0 ? 0 : a / b
        case "×": return a * b
        case "−": return a - b
        case "+": return a + b
        default: return b
        }
    }

    private func format(_ value: String) -> String {
        if let d = Double(value) {
            if d == floor(d) && abs(d) < 1e15 {
                return String(format: "%.0f", d)
            }
            return String(format: "%g", d)
        }
        return value
    }
}

private struct CalculatorButton: View {
    let label: String
    let size: CGFloat
    var isWide: Bool = false
    let action: () -> Void

    private var background: Color {
        switch label {
        case "AC", "±", "%":
            return Color(white: 0.65)
        case "÷", "×", "−", "+", "=":
            return Color(red: 1.0, green: 0.58, blue: 0.0)
        default:
            return Color(white: 0.20)
        }
    }

    private var foreground: Color {
        switch label {
        case "AC", "±", "%":
            return .black
        default:
            return .white
        }
    }

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: size * 0.38, weight: .medium, design: .rounded))
                .foregroundStyle(foreground)
                .frame(
                    width: isWide ? size * 2 + 12 : size,
                    height: size
                )
                .background(background, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
