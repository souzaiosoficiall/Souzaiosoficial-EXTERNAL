import SwiftUI

struct FakeCalculatorView: View {
    var onUnlock: () -> Void

    @State private var display = "0"
    @State private var current = "0"
    @State private var previous: Double?
    @State private var operation: String?
    @State private var shouldResetDisplay = false

    private let buttons: [[String]] = [
        ["AC", "+/−", "%", "÷"],
        ["7", "8", "9", "×"],
        ["4", "5", "6", "−"],
        ["1", "2", "3", "+"],
        ["0", ".", "="]
    ]

    var body: some View {
        GeometryReader { geo in
            let buttonSize = (geo.size.width - 48) / 4

            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 12) {
                    Spacer()

                    // Display
                    HStack {
                        Spacer()
                        Text(display)
                            .font(.system(size: 80, weight: .thin))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.3)
                            .padding(.horizontal, 24)
                    }
                    .frame(height: 120)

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
                    .padding(.horizontal, 12)
                    .padding(.bottom, 32)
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
        case "+/−":
            if current.hasPrefix("-") {
                current = String(current.dropFirst())
            } else if current != "0" {
                current = "-" + current
            }
            display = current
        case "%":
            if let value = Double(current) {
                current = String(value / 100)
                display = current
            }
        case "÷", "×", "−", "+":
            if let value = Double(current) {
                previous = value
            }
            operation = label
            shouldResetDisplay = true
        case "=":
            calculate()
            if display == "4" || current == "4" || current == "4.0" {
                onUnlock()
            }
        case ".":
            if !current.contains(".") {
                current += "."
                display = current
            }
        default:
            if shouldResetDisplay || current == "0" {
                current = label
                shouldResetDisplay = false
            } else {
                current += label
            }
            display = current
        }
    }

    private func calculate() {
        guard let prev = previous, let op = operation, let curr = Double(current) else { return }
        var result: Double = 0
        switch op {
        case "+": result = prev + curr
        case "−": result = prev - curr
        case "×": result = prev * curr
        case "÷": result = curr == 0 ? 0 : prev / curr
        default: break
        }
        current = result.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(result)) : String(result)
        display = current
        previous = nil
        operation = nil
        shouldResetDisplay = true
    }
}

struct CalculatorButton: View {
    let label: String
    let size: CGFloat
    let isWide: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(buttonTextColor)
                .frame(width: isWide ? size * 2 + 12 : size, height: size)
                .background(buttonColor)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var buttonColor: Color {
        switch label {
        case "AC", "+/−", "%": return Color(white: 0.65)
        case "÷", "×", "−", "+", "=": return .orange
        default: return Color(white: 0.2)
        }
    }

    private var buttonTextColor: Color {
        switch label {
        case "AC", "+/−", "%": return .black
        default: return .white
        }
    }
}
