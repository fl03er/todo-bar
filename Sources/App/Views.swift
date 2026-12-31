import SwiftUI

enum Theme { // light text on a black sky; accents taken from the nebula
    static let accent = Color(red: 0x8F / 255, green: 0xCB / 255, blue: 0xFF / 255) // #8FCBFF
    static let pink = Color(red: 0xFF / 255, green: 0x6F / 255, blue: 0x8E / 255)   // #FF6F8E
    static let ink = Color.white.opacity(0.94)
    static let faded = Color.white.opacity(0.72)
    static let line = Color.white.opacity(0.17)
    static let hover = Color.white.opacity(0.10)
}

extension View {
    /// One section of the panel: a clear black pane with a thin edge; it only dims the stars behind the text.
    func section() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line))
            .padding(.horizontal, 12).padding(.bottom, 10)
    }
}

struct SectionTitle: View {
    let text: String
    var note = ""
    var body: some View {
        HStack {
            Text(text).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(Theme.accent)
            Spacer()
            Text(note).font(.system(size: 10, weight: .medium, design: .rounded)).foregroundStyle(Theme.faded)
        }
    }
}

// MARK: - Character

/// Whether the popover is on screen. SwiftUI keeps its views alive after it closes, so animations pause themselves.
final class PanelState: ObservableObject {
    static let shared = PanelState()
    @Published var open = false
}

/// The little nebula (see NebulaArt). At rest it sways while particles drift through it; `excited`: spins and pulses.
/// `asleep`: dim and still (nothing left to do).
struct Buddy: View {
    var excited: Bool
    var asleep = false
    @ObservedObject private var panel = PanelState.shared
    @Environment(\.displayScale) private var scale
    var body: some View {
        // At rest it moves so slowly that 15 fps is plenty; the spin (excited) also runs in the cheer card, with the popover closed.
        TimelineView(.animation(minimumInterval: excited ? 1 / 30 : 1 / 15, paused: !excited && !panel.open)) { tl in
            Canvas { ctx, size in
                if let img = NebulaArt.image(Int(size.width * scale), Int(size.height * scale),
                                             t: tl.date.timeIntervalSinceReferenceDate, excited: excited, asleep: asleep) {
                    ctx.draw(Image(decorative: img, scale: scale), in: CGRect(origin: .zero, size: size))
                }
            }
        }
        .aspectRatio(NebulaArt.aspect, contentMode: .fit)
    }
}

// MARK: - Confetti

struct Confetti: View {
    struct Piece { var x, vx, vy, spin, size: Double; var color: Color; var round: Bool }
    let start = Date()
    let pieces: [Piece] = (0..<70).map { _ in
        Piece(x: .random(in: 0.3...0.7), vx: .random(in: -170...170), vy: .random(in: -430 ... -200),
              spin: .random(in: -9...9), size: .random(in: 5...9),
              color: [Theme.accent, Theme.pink, .white, Color(red: 1, green: 0.83, blue: 0.29),
                      Color(red: 0.36, green: 0.86, blue: 0.7)].randomElement()!,
              round: .random())
    }
    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSince(start)
                let fade = max(0, min(1, (3.0 - t) / 0.8))
                for p in pieces {
                    let x = p.x * size.width + p.vx * t
                    let y = size.height * 0.42 + p.vy * t + 0.5 * 520 * t * t
                    var c = ctx
                    c.opacity = fade
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .radians(p.spin * t))
                    let r = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.round ? p.size : p.size / 2)
                    c.fill(p.round ? Path(ellipseIn: r) : Path(r), with: .color(p.color))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Popover content

struct ContentView: View {
    @ObservedObject var store: TodoStore
    @State private var draft = ""
    @State private var confetti: UUID?
    @State private var bounce = false
    @State private var excited = false
    @FocusState private var inputFocused: Bool
    @State private var launchAtLogin = LoginItem.isOn

    var body: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                header
                PlanBox()
                AgendaBox()
                if let e = store.error {
                    Text(e).font(.caption).foregroundStyle(Theme.pink).padding(12).section()
                }
                if store.allDone { cheer }
                sections
                footer
            }
            if let id = confetti { Confetti().id(id) }
        }
        .frame(width: 320)
        .background { StarrySky().ignoresSafeArea() } // under the arrow too
        .onAppear { DispatchQueue.main.async { inputFocused = true } }
        .onReceive(store.$celebration.dropFirst()) { _ in celebrate() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Buddy(excited: excited, asleep: store.remaining == 0 && !excited)
                .frame(width: 60, height: 51).padding(-5) // the particles may fly over the edge
                .help(NebulaArt.credit)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                .scaleEffect(bounce ? 1.18 : 1)
                .rotationEffect(.degrees(bounce ? -8 : 0))
            VStack(alignment: .leading, spacing: 2) {
                Text("할 일").font(.system(size: 17, weight: .bold, design: .rounded))
                Text(subtitle).font(.system(size: 12, weight: .medium, design: .rounded)).opacity(0.9)
            }
            Spacer()
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 14)
    }

    private var subtitle: String {
        if store.todos.isEmpty { return "비어 있어요" }
        if store.allDone { return "전부 끝! 수고했어요" }
        return "\(store.remaining)개 남았어요"
    }

    private var input: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.accent)
            TextField("할 일 추가", text: $draft, prompt: Text("할 일 추가").foregroundColor(Theme.faded))
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($inputFocused)
                .onSubmit { store.add(draft); draft = "" }
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(.black.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.white.opacity(0.2)))
        .padding(.horizontal, 10).padding(.bottom, 6)
    }

    private var cheer: some View {
        HStack(spacing: 8) {
            Text("🎉").font(.system(size: 18))
            Text("오늘 할 일을 전부 끝냈어요!").font(.system(size: 13, weight: .semibold, design: .rounded)).foregroundStyle(Theme.ink)
            Spacer()
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .section()
        .transition(.scale.combined(with: .opacity))
    }

    /// What is left to do and what was just done, each in its own pane.
    @ViewBuilder private var sections: some View {
        let open = store.todos.filter { !$0.done }, done = store.todos.filter(\.done)
        VStack(spacing: 0) {
            SectionTitle(text: "남은 일").padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 7)
            input
            if open.isEmpty {
                Text("위에 적거나, 터미널에서 todo add …").font(.system(size: 11)).foregroundStyle(Theme.faded)
                    .frame(maxWidth: .infinity).padding(.top, 8).padding(.bottom, 16)
            } else if open.count > 8 {
                ScrollView { rows(open) }.frame(height: 340)
            } else {
                rows(open)
            }
        }
        .section()
        if !done.isEmpty {
            VStack(spacing: 0) {
                SectionTitle(text: "완료", note: "잠시 뒤 지워져요 · 누르면 취소").padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 3)
                rows(done)
            }
            .section()
        }
    }

    private func rows(_ todos: [Todo]) -> some View {
        VStack(spacing: 0) {
            ForEach(todos) { t in
                if t.id != todos.first?.id { Rectangle().fill(Theme.line).frame(height: 1).padding(.leading, 40) }
                TodoRow(todo: t, toggle: { withAnimation(.easeOut(duration: 0.2)) { store.toggle(t.id) } },
                        remove: { withAnimation { store.remove(t.id) } })
            }
        }
        .padding(.bottom, 4)
    }

    private var footer: some View {
        HStack {
            Spacer()
            Button(launchAtLogin ? "☑ 로그인 시 실행" : "☐ 로그인 시 실행") {
                if LoginItem.set(!launchAtLogin) { launchAtLogin.toggle() }
            }
            .help("로그인하면 TodoBar를 자동으로 켭니다")
            Button("종료") { NSApp.terminate(nil) }.padding(.leading, 10)
        }
        .buttonStyle(.plain)
        .font(.system(size: 11, weight: .medium))
        .foregroundStyle(Theme.faded)
        .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 12)
    }

    private func celebrate() {
        confetti = UUID()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.35)) { bounce = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.5)) { bounce = false }
        }
        excited = true
        let id = confetti
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) {
            if confetti == id { confetti = nil; excited = false }
        }
    }
}

/// A free-text day plan above the list ("14:00-15:00 일정 정리"). Plain memo: nothing here gets checked off or cleared.
struct PlanBox: View {
    private static var url: URL { TodoFile.dir.appendingPathComponent("plan.txt") }
    @State private var text = (try? String(contentsOf: PlanBox.url, encoding: .utf8)) ?? ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionTitle(text: "시간표").padding(.horizontal, 5)
            // The hidden Text sets the height, so the box grows with its lines and scrolls past the maximum.
            Text(text + " ")
                .padding(.horizontal, 5)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: 150, alignment: .top)
                .hidden()
                .overlay(TextEditor(text: $text).scrollContentBackground(.hidden).foregroundStyle(Theme.ink))
                .font(.system(size: 13).monospacedDigit())
        }
        .padding(.horizontal, 7).padding(.vertical, 8)
        .section()
        .onChange(of: text) { new in
            try? FileManager.default.createDirectory(at: TodoFile.dir, withIntermediateDirectories: true)
            try? new.write(to: Self.url, atomically: true, encoding: .utf8)
        }
    }
}

/// The card that pops under the menu bar icon when everything gets done from outside the panel.
struct CheerCard: View {
    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                Buddy(excited: true).frame(width: 82, height: 70).padding(-6)
                Text("전부 끝! 🎉").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text("할 일을 모두 완료했어요").font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.9))
            }
            Confetti()
        }
        .frame(width: 230, height: 150)
        .background(StarrySky())
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct TodoRow: View {
    let todo: Todo
    let toggle: () -> Void
    let remove: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button(action: toggle) {
                ZStack {
                    Circle().strokeBorder(todo.done ? Color.clear : Theme.accent, lineWidth: 1.6)
                    if todo.done {
                        Circle().fill(Theme.accent)
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.black)
                    }
                }
                .frame(width: 18, height: 18)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 4 }
            }
            .buttonStyle(.plain)

            Text(todo.text)
                .font(.system(size: 13))
                .strikethrough(todo.done, color: Theme.faded)
                .foregroundStyle(todo.done ? Theme.faded : Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture(perform: toggle)

            if hover {
                Button(action: remove) {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.faded)
                }
                .buttonStyle(.plain).help("삭제")
            } else {
                Text("#\(todo.id)").font(.system(size: 10, design: .rounded).monospacedDigit())
                    .foregroundStyle(Theme.faded)
                    .help("CLI 번호: todo done \(todo.id)")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(hover ? Theme.hover : .clear)
        .onHover { hover = $0 }
    }
}
