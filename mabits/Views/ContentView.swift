import SwiftUI

/// Vista principal del chatbot de RRHH
/// Muestra una interfaz de chat simple para probar el sistema RAG
struct ContentView: View {
    @State private var engine = HRChatEngine()
    @State private var inputText = ""
    @State private var messages: [Message] = []
    @State private var currentSession = UserSession(
        isLoggedIn: false,
        employeeId: nil,
        country: nil,
        area: nil,
        biometricVerified: false
    )
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Estado de indexacion o error
                if !engine.isReady {
                    statusBanner
                }

                sessionControls

                // Lista de mensajes del chat
                messageList

                // Campo de entrada y boton de enviar
                inputBar
            }
            .navigationTitle("HRBot")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task {
            // Indexar el PDF al arrancar la app (una sola vez)
            await engine.initialize()
        }
    }

    private var sessionControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Sesión iniciada", isOn: loginBinding)
            Toggle("Biometría verificada", isOn: biometricBinding)
                .disabled(!currentSession.isLoggedIn)

            HStack(spacing: 8) {
                Label(
                    currentSession.employeeId ?? "Sin empleado autenticado",
                    systemImage: "person.text.rectangle"
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                if let country = currentSession.country, let area = currentSession.area {
                    Text("\(country) · \(area)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
    }

    /// Banner que muestra el estado de carga o errores
    private var statusBanner: some View {
        Group {
            if let error = engine.errorMessage {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.red.opacity(0.1))
            } else {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Indexando documentos...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(Color.yellow.opacity(0.1))
            }
        }
    }

    /// Lista scrollable de mensajes del chat
    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(messages) { message in
                        MessageBubble(message: message)
                            .id(message.id)
                    }

                    // Indicador de carga mientras el bot procesa
                    if engine.isProcessing {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Pensando...")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal)
                        .id("loading")
                    }
                }
                .padding()
            }
            .onChange(of: messages.count) {
                // Auto-scroll al ultimo mensaje
                if let lastMessage = messages.last {
                    withAnimation {
                        proxy.scrollTo(lastMessage.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    /// Barra de entrada con campo de texto y boton de enviar
    private var inputBar: some View {
        HStack(spacing: 12) {
            TextField("Escribe tu pregunta...", text: $inputText, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(1...4)
                .focused($isInputFocused)
                .onSubmit { sendMessage() }

            Button {
                sendMessage()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.title2)
            }
            .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty || engine.isProcessing || !engine.isReady)
        }
        .padding()
        .background(.bar)
    }

    /// Envia el mensaje del usuario y obtiene la respuesta del bot
    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }

        // Agregar mensaje del usuario
        messages.append(Message(text: text, isUser: true))
        inputText = ""
        isInputFocused = false

        // Obtener respuesta del bot en background
        Task {
            let response = await engine.ask(text, session: currentSession)
            messages.append(Message(
                text: response.text,
                isUser: false,
                confidence: response.confidence,
                shouldEscalate: response.shouldEscalate,
                source: response.source,
                intent: response.intent,
                authLevel: response.authLevel,
                reason: response.reason
            ))
        }
    }

    private var loginBinding: Binding<Bool> {
        Binding(
            get: { currentSession.isLoggedIn },
            set: { isLoggedIn in
                if isLoggedIn {
                    currentSession.isLoggedIn = true
                    currentSession.employeeId = "MX-10293"
                    currentSession.country = "Mexico"
                    currentSession.area = "Operations"
                } else {
                    currentSession = UserSession(
                        isLoggedIn: false,
                        employeeId: nil,
                        country: nil,
                        area: nil,
                        biometricVerified: false
                    )
                }
            }
        )
    }

    private var biometricBinding: Binding<Bool> {
        Binding(
            get: { currentSession.biometricVerified },
            set: { currentSession.biometricVerified = $0 && currentSession.isLoggedIn }
        )
    }
}

/// Burbuja individual de mensaje (azul para usuario, gris para bot)
struct MessageBubble: View {
    let message: Message

    var body: some View {
        HStack {
            if message.isUser { Spacer(minLength: 60) }

            VStack(alignment: message.isUser ? .trailing : .leading, spacing: 4) {
                // Texto del mensaje
                Text(message.text)
                    .padding(12)
                    .background(message.isUser ? Color.blue : Color(.systemGray5))
                    .foregroundStyle(message.isUser ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16))

                // Metadata del bot: confianza y badge de escalamiento
                if !message.isUser {
                    VStack(alignment: .leading, spacing: 4) {
                        if let confidence = message.confidence {
                            if let source = message.source {
                                Text("Confianza: \(Int(confidence * 100))% · \(source)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Confianza: \(Int(confidence * 100))%")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        HStack(spacing: 8) {
                            if let intent = message.intent {
                                Text(intent.rawValue)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            if let authLevel = message.authLevel {
                                Text(authLevel.rawValue)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }

                            if message.shouldEscalate {
                                Text("RRHH")
                                    .font(.caption2)
                                    .fontWeight(.bold)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.red)
                                    .clipShape(Capsule())
                            }
                        }

                        if let reason = message.reason, !reason.isEmpty {
                            Text(reason)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .lineLimit(2)
                        }
                    }
                }
            }

            if !message.isUser { Spacer(minLength: 60) }
        }
    }
}

#Preview {
    ContentView()
}
