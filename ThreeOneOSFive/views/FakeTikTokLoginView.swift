import SwiftUI

struct FakeTikTokLoginView: View {
    var onUnlock: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button {
                        // Does nothing
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.1), in: Circle())
                    }
                    .padding(.trailing, 16)
                    .padding(.top, 8)
                }

                Spacer()

                Text("Criar conta no TikTok")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.bottom, 32)

                VStack(spacing: 12) {
                    loginButton(icon: "person.fill", text: "Usar telefone ou e-mail", color: Color(white: 0.18)) {
                        // Does nothing
                    }

                    loginButton(icon: "f.circle.fill", text: "Continuar com Facebook", color: Color(white: 0.18), iconColor: .blue) {
                        // Does nothing
                    }

                    loginButton(icon: "g.circle.fill", text: "Continuar com Google", color: Color(white: 0.18), iconColor: .red) {
                        onUnlock()
                    }
                }
                .padding(.horizontal, 24)

                Spacer()

                VStack(spacing: 8) {
                    Text("Ao continuar com uma conta do(a) Brasil, você aceita nossos")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.5))
                        .multilineTextAlignment(.center)
                    HStack(spacing: 4) {
                        Text("Termos de Serviço")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                        Text("e confirma que leu nossa")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.5))
                        Text("Política de")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.7))
                    }
                    Text("Privacidade.")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 16)

                Divider()
                    .background(Color.white.opacity(0.15))

                HStack(spacing: 4) {
                    Text("Já tem uma conta?")
                        .font(.system(size: 15))
                        .foregroundStyle(.white.opacity(0.6))
                    Button("Entrar") {
                        // Does nothing
                    }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.red)
                }
                .padding(.vertical, 16)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func loginButton(icon: String, text: String, color: Color, iconColor: Color = .white, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(iconColor)
                    .frame(width: 24)
                Text(text)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white)
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: 48)
            .background(color, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}
