// language: Swift, file: ContentView.swift, target: iOS 16+, SwiftUI
// *The floating pill tab bar is not a system TabView — it is a custom HStack pinned via
//  safeAreaInset(edge: .bottom). System TabView will not reproduce the inset white pill.*
import SwiftUI

// MARK: - Palette
private enum FP {
    static let bgTop = Color(red: 0.945, green: 0.925, blue: 0.985)
    static let bgMid = Color(red: 0.925, green: 0.900, blue: 0.975)
    static let bgBot = Color(red: 0.900, green: 0.880, blue: 0.965)
    static let ink = Color(red: 0.09, green: 0.07, blue: 0.16)
    static let inkSoft = Color(red: 0.36, green: 0.34, blue: 0.44)
    static let heroTop = Color(red: 0.10, green: 0.06, blue: 0.17)
    static let heroBot = Color(red: 0.20, green: 0.11, blue: 0.30)
    static let violet = Color(red: 0.48, green: 0.24, blue: 0.86)
    static let violetDeep = Color(red: 0.30, green: 0.12, blue: 0.55)
    static let violetSoft = Color(red: 0.66, green: 0.46, blue: 0.98)
    static let safe = Color(red: 0.16, green: 0.74, blue: 0.44)
    static let danger = Color(red: 0.90, green: 0.22, blue: 0.24)
    static let card = Color.white
    static let cardStroke = Color(red: 0.86, green: 0.84, blue: 0.94)
}

// MARK: - Root
struct ContentView: View {
    @State private var selectedTab: Tab = .aim
    @State private var toggles: [String: Bool] = [:]
    @State private var expandedMenu: MenuRoute? = nil

    enum Tab: String, CaseIterable {
        case aim = "Aim", antenna = "Antenna", skins = "Skins", menu = "Menu", tweak = "Tweak"
        var icon: String {
            switch self {
            case .aim: return "scope"
            case .antenna: return "dot.radiowaves.left.and.right"
            case .skins: return "square.stack.3d.up.fill"
            case .menu: return "sparkles"
            case .tweak: return "slider.horizontal.3"
            }
        }
    }

    var body: some View {
        ZStack {
            // Background
            LinearGradient(colors: [FP.bgTop, FP.bgMid, FP.bgBot],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            FloatingCrystals()
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .opacity(0.55)

            if let route = expandedMenu {
                ModuleScreen(route: route, toggles: $toggles) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                        expandedMenu = nil
                    }
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .trailing).combined(with: .opacity)
                ))
            } else {
                PickGameScreen(toggles: $toggles, selectedTab: $selectedTab) { route in
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                        expandedMenu = route
                    }
                }
                .transition(.opacity)
            }
        }
        .preferredColorScheme(.light)
    }
}

enum MenuRoute: String, Identifiable {
    case aim = "Aim Modules"
    case antenna = "Antenna Modules"
    case skins = "Skins Modules"
    case menu = "Menu Modules"
    case tweak = "Tweak Modules"
    var id: String { rawValue }

    var rows: [ModuleRow] {
        switch self {
        case .aim:
            return [
                .init(id: "aim.head", title: "Aim Head", sub: "Tap to inject Module", icon: "scope", glyph: .target),
                .init(id: "aim.neck", title: "Aim Neck", sub: "Tap to inject Module", icon: "scope", glyph: .corner),
                .init(id: "aim.drag", title: "Aim Drag", sub: "Tap to inject Module", icon: "smallcircle.filled.circle", glyph: .chevron),
                .init(id: "aim.body", title: "Aim Body", sub: "Tap to inject Module", icon: "viewfinder", glyph: .bracket),
                .init(id: "aim.hsbrazil", title: "Aim Hs Brazil", sub: "Tap to inject Module", icon: "diamond.fill", glyph: .none),
                .init(id: "aim.psbrazil", title: "Aim ps Brazil", sub: "Tap to inject Module", icon: "scope", glyph: .none),
                .init(id: "aim.lock", title: "Aim lock", sub: "Tap to inject Module", icon: "diamond.fill", glyph: .none),
                .init(id: "aim.vxbrazil", title: "Aim VX Brazil", sub: "Tap to inject Module", icon: "dot.radiowaves.left.and.right", glyph: .none),
            ]
        case .antenna:
            return [
                .init(id: "ant.hs", title: "Aim Head Antenna", sub: "Tap to inject Module", icon: "antenna.radiowaves.left.and.right", glyph: .wave),
                .init(id: "ant.neck", title: "Aim Neck Antenna", sub: "Tap to inject Module", icon: "antenna.radiowaves.left.and.right", glyph: .wave),
                .init(id: "ant.drag", title: "Aim Drag Antenna", sub: "Tap to inject Module", icon: "dot.radiowaves.left.and.right", glyph: .wave),
                .init(id: "ant.body", title: "Aim Body Antenna", sub: "Tap to inject Module", icon: "smallcircle.filled.circle", glyph: .wave),
                .init(id: "ant.bodyv1", title: "Aim body V1 antenna", sub: "Tap to inject Module", icon: "scope", glyph: .wave),
                .init(id: "ant.hs2", title: "Aim HS antenna", sub: "Tap to inject Module", icon: "antenna.radiowaves.left.and.right", glyph: .wave),
                .init(id: "ant.xbrazil", title: "Aim X Brazil antenna", sub: "Tap to inject Module", icon: "target", glyph: .wave),
                .init(id: "ant.v1", title: "Aim V1 antenna", sub: "Tap to inject Module", icon: "dot.radiowaves.left.and.right", glyph: .wave),
                .init(id: "ant.nackv7", title: "Aim nack V7 antenna", sub: "Tap to inject Module", icon: "dot.radiowaves.left.and.right", glyph: .wave),
                .init(id: "ant.side", title: "Aim side antenna", sub: "Tap to inject Module", icon: "dot.radiowaves.left.and.right", glyph: .wave),
            ]
        case .skins:
            return [
                .init(id: "skin.1", title: "Skin 1", sub: "Use Awakened Alok", icon: "tshirt", glyph: .cube),
                .init(id: "skin.2", title: "Skin 2", sub: "Use Awakened Alok", icon: "jacket", glyph: .cube),
                .init(id: "skin.3", title: "Skin 3", sub: "Use Awakened Alok", icon: "jacket", glyph: .cube),
                .init(id: "skin.4", title: "Skin 4", sub: "Use Awakened Alok", icon: "tshirt", glyph: .cube),
                .init(id: "skin.5", title: "Skin 5", sub: "Use Awakened Alok", icon: "jacket", glyph: .cube),
                .init(id: "skin.mickey", title: "Mickey", sub: "Use Awakened Alok", icon: "diamond.fill", glyph: .cube),
                .init(id: "skin.golden", title: "Golden s1", sub: "Use Awakened Alok", icon: "tshirt", glyph: .cube),
            ]
        case .menu:
            return [
                .init(id: "menu.root", title: "Menu", sub: "Require Patch From Townis ( BAN R )", icon: "crown.fill", glyph: .ban, danger: true),
            ]
        case .tweak:
            return [
                .init(id: "tweak.local", title: "Local Config", sub: "Locked", icon: "lock.fill", glyph: .locked, locked: true),
            ]
        }
    }
}

struct ModuleRow: Identifiable {
    let id: String
    let title: String
    let sub: String
    let icon: String
    let glyph: RowGlyph
    var locked: Bool = false
    var danger: Bool = false
}

enum RowGlyph {
    case target, corner, chevron, bracket, wave, cube, ban, locked, none
}

// MARK: - Pick Game
struct PickGameScreen: View {
    @Binding var toggles: [String: Bool]
    @Binding var selectedTab: ContentView.Tab
    let onOpen: (MenuRoute) -> Void

    var body: some View {
        ZStack {
            VStack(alignment: .leading, spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // Header
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Pick Your Game")
                                .font(.system(size: 34, weight: .heavy, design: .rounded))
                                .foregroundStyle(FP.ink)
                            Text("Select the target application to begin\nyour session.")
                                .font(.system(size: 15, weight: .medium, design: .rounded))
                                .foregroundStyle(FP.inkSoft)
                                .lineSpacing(2)
                        }
                        .padding(.top, 18)

                        // Notice pill
                        HStack(spacing: 10) {
                            Image(systemName: "megaphone.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(FP.violet)
                            Text("Fluorite External Is Best")
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(FP.ink)
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(Color.white.opacity(0.55))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(Color(red: 0.72, green: 0.66, blue: 0.92).opacity(0.55), lineWidth: 1.2)
                        )

                        // Game cards
                        gameCard(title: "Free Fire", sub: "Unsafe · 27 Modules", icon: "ff") {
                            onOpen(.aim)
                        }
                        gameCard(title: "Free Fire Max", sub: "Unsafe · 3 Modules", icon: "ffmax") {
                            onOpen(.aim)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 120)
                }

                Spacer(minLength: 0)
            }

            // Floating tab bar
            VStack {
                Spacer()
                PillTabBar(selected: $selectedTab, onTweak: { onOpen(.tweak) })
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
        }
    }

    private func gameCard(title: String, sub: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.92, green: 0.80, blue: 0.35), Color(red: 0.85, green: 0.40, blue: 0.30)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 62, height: 62)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundStyle(FP.ink)
                    Text(sub)
                        .font(.system(size: 13.5, weight: .medium, design: .rounded))
                        .foregroundStyle(FP.inkSoft)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(FP.inkSoft)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.06), radius: 14, x: 0, y: 6)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Module Screen
struct ModuleScreen: View {
    let route: MenuRoute
    @Binding var toggles: [String: Bool]
    let onBack: () -> Void
    @State private var activeTab: Int = 0

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        topBar
                        HeroCard(title: route.rawValue)
                        ForEach(route.rows) { row in
                            ModuleRowView(row: row, isOn: Binding(
                                get: { toggles[row.id] ?? false },
                                set: { toggles[row.id] = $0 }
                            ))
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 130)
                }

                Spacer(minLength: 0)
            }

            VStack {
                Spacer()
                ModulePillTabBar(selected: $activeTab)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .heavy))
                    .foregroundStyle(FP.ink)
                    .frame(width: 42, height: 42)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.92, green: 0.80, blue: 0.35), Color(red: 0.85, green: 0.40, blue: 0.30)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 44, height: 44)
                    Image(systemName: "flame.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                }
                Text("Free Fire")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .foregroundStyle(FP.ink)
            }
            Spacer()
            Button(action: {}) {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(FP.danger)
                    .frame(width: 42, height: 42)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
    }
}

// MARK: - Hero Card
struct HeroCard: View {
    let title: String

    var body: some View {
        ZStack(alignment: .leading) {
            // Crystal art on the right
            CrystalArt()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("Active Profile: Free Fire")
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.72))

                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        Circle().fill(FP.safe).frame(width: 8, height: 8)
                        Text("FLUORITE")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))

                    HStack(spacing: 6) {
                        Text("0 / 27 ACTIVE")
                            .font(.system(size: 11, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8))
                }
                .padding(.top, 4)
            }
            .padding(18)
        }
        .frame(height: 132)
        .background(
            LinearGradient(colors: [FP.heroTop, FP.heroBot], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: FP.violetDeep.opacity(0.28), radius: 16, x: 0, y: 8)
    }
}

struct CrystalArt: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            // Cluster of faceted crystals
            let shapes: [(CGRect, CGFloat, [Color])] = [
                (CGRect(x: w * 0.62, y: h * 0.22, width: w * 0.18, height: h * 0.72), -10, [FP.violetSoft, FP.violet]),
                (CGRect(x: w * 0.48, y: h * 0.30, width: w * 0.16, height: h * 0.62), 8, [FP.violet, FP.violetDeep]),
                (CGRect(x: w * 0.78, y: h * 0.34, width: w * 0.14, height: h * 0.58), -22, [FP.violetSoft, FP.violetDeep]),
                (CGRect(x: w * 0.38, y: h * 0.42, width: w * 0.12, height: h * 0.50), 14, [FP.violet, FP.violetDeep]),
            ]
            for (rect, rot, cols) in shapes {
                var path = Path()
                path.move(to: CGPoint(x: rect.midX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
                path.closeSubpath()
                var t = CGAffineTransform.identity
                t = t.translatedBy(x: rect.midX, y: rect.midY)
                t = t.rotated(by: rot * .pi / 180)
                t = t.translatedBy(x: -rect.midX, y: -rect.midY)
                let rotated = path.applying(t)
                ctx.fill(rotated, with: .linearGradient(
                    Gradient(colors: cols),
                    startPoint: CGPoint(x: rect.minX, y: rect.minY),
                    endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
                ))
                ctx.stroke(rotated, with: .color(Color.white.opacity(0.16)), lineWidth: 0.8)
            }
        }
    }
}

// MARK: - Module Row
struct ModuleRowView: View {
    let row: ModuleRow
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 14) {
            // Icon chip
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 0.945, green: 0.935, blue: 0.975))
                    .frame(width: 54, height: 54)
                Image(systemName: row.icon)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(row.danger ? FP.danger : FP.violetDeep.opacity(0.75))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(row.title)
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundStyle(FP.ink)
                    .lineLimit(1)
                Text(row.sub)
                    .font(.system(size: 13.5, weight: .medium, design: .rounded))
                    .foregroundStyle(row.danger ? FP.danger.opacity(0.85) : FP.inkSoft)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            // Glyph + badge
            HStack(spacing: -8) {
                RowGlyphView(glyph: row.glyph, danger: row.danger, locked: row.locked)
                    .frame(width: 44, height: 44)
                BadgeView(danger: row.danger, locked: row.locked)
                    .offset(y: 14)
            }

            // Toggle
            Toggle("", isOn: $isOn)
                .labelsHidden()
                .tint(FP.violet)
                .scaleEffect(0.92)
                .disabled(row.locked)
                .opacity(row.locked ? 0.45 : 1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(FP.cardStroke.opacity(0.6), lineWidth: 0.8)
        )
    }
}

struct BadgeView: View {
    let danger: Bool
    let locked: Bool
    var body: some View {
        Text(locked ? "LOCKED" : (danger ? "BAN" : "SAFE"))
            .font(.system(size: 9.5, weight: .heavy, design: .rounded))
            .foregroundStyle(locked ? FP.violetDeep : (danger ? FP.danger : FP.safe))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill((locked ? FP.violetDeep : (danger ? FP.danger : FP.safe)).opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder((locked ? FP.violetDeep : (danger ? FP.danger : FP.safe)).opacity(0.55), lineWidth: 1)
            )
    }
}

struct RowGlyphView: View {
    let glyph: RowGlyph
    let danger: Bool
    let locked: Bool

    var body: some View {
        ZStack {
            switch glyph {
            case .cube:
                CubeOutline()
            case .wave:
                WaveArcs()
            case .target:
                TargetGlyph()
            case .corner:
                CornerBrackets()
            case .chevron:
                ChevronStack()
            case .bracket:
                BracketGlyph()
            case .ban:
                Circle().strokeBorder(FP.danger.opacity(0.6), lineWidth: 1.6).frame(width: 30, height: 30)
                    .overlay(Rectangle().fill(FP.danger.opacity(0.6)).frame(width: 30, height: 1.6).rotationEffect(.degrees(-45)))
            case .locked:
                Image(systemName: "lock.fill").font(.system(size: 16, weight: .bold)).foregroundStyle(FP.violetDeep.opacity(0.6))
            case .none:
                Color.clear
            }
        }
    }
}

struct CubeOutline: View {
    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) * 0.72
            let cx = size.width / 2, cy = size.height / 2
            let r = s / 2
            var p = Path()
            // hexagon
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3 - .pi / 2
                let pt = CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            // inner Y
            p.move(to: CGPoint(x: cx, y: cy - r))
            p.addLine(to: CGPoint(x: cx, y: cy))
            p.move(to: CGPoint(x: cx, y: cy))
            p.addLine(to: CGPoint(x: cx + cos(.pi / 6) * r, y: cy + sin(.pi / 6) * r))
            p.move(to: CGPoint(x: cx, y: cy))
            p.addLine(to: CGPoint(x: cx - cos(.pi / 6) * r, y: cy + sin(.pi / 6) * r))
            ctx.stroke(p, with: .color(FP.violet), lineWidth: 1.6)
        }
    }
}

struct WaveArcs: View {
    var body: some View {
        Canvas { ctx, size in
            let cx = size.width * 0.30, cy = size.height / 2
            for i in 0..<4 {
                let r = CGFloat(10 + i * 9)
                let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                ctx.stroke(Path(ellipseIn: rect), with: .color(FP.violet.opacity(0.75 - CGFloat(i) * 0.14)), lineWidth: 1.4)
            }
            let dot = Path(ellipseIn: CGRect(x: cx - 3, y: cy - 3, width: 6, height: 6))
            ctx.fill(dot, with: .color(FP.violet))
        }
    }
}

struct TargetGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2, cy = size.height / 2
            for r in [CGFloat(18), 11, 4] {
                ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)),
                           with: .color(FP.violet), lineWidth: 1.5)
            }
            var cross = Path()
            cross.move(to: CGPoint(x: cx - 22, y: cy)); cross.addLine(to: CGPoint(x: cx - 14, y: cy))
            cross.move(to: CGPoint(x: cx + 14, y: cy)); cross.addLine(to: CGPoint(x: cx + 22, y: cy))
            cross.move(to: CGPoint(x: cx, y: cy - 22)); cross.addLine(to: CGPoint(x: cx, y: cy - 14))
            cross.move(to: CGPoint(x: cx, y: cy + 14)); cross.addLine(to: CGPoint(x: cx, y: cy + 22))
            ctx.stroke(cross, with: .color(FP.violet), lineWidth: 1.5)
        }
    }
}

struct CornerBrackets: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let inset: CGFloat = 10, len: CGFloat = 9
            var p = Path()
            p.move(to: CGPoint(x: inset, y: inset + len)); p.addLine(to: CGPoint(x: inset, y: inset)); p.addLine(to: CGPoint(x: inset + len, y: inset))
            p.move(to: CGPoint(x: w - inset - len, y: inset)); p.addLine(to: CGPoint(x: w - inset, y: inset)); p.addLine(to: CGPoint(x: w - inset, y: inset + len))
            p.move(to: CGPoint(x: inset, y: h - inset - len)); p.addLine(to: CGPoint(x: inset, y: h - inset)); p.addLine(to: CGPoint(x: inset + len, y: h - inset))
            p.move(to: CGPoint(x: w - inset - len, y: h - inset)); p.addLine(to: CGPoint(x: w - inset, y: h - inset)); p.addLine(to: CGPoint(x: w - inset, y: h - inset - len))
            ctx.stroke(p, with: .color(FP.violet), lineWidth: 1.6)
            ctx.fill(Path(ellipseIn: CGRect(x: size.width/2 - 3, y: size.height/2 - 3, width: 6, height: 6)), with: .color(FP.violet))
        }
    }
}

struct ChevronStack: View {
    var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2, cy = size.height / 2
            for i in 0..<3 {
                let y = cy - 8 + CGFloat(i) * 8
                var p = Path()
                p.move(to: CGPoint(x: cx - 9, y: y + 5))
                p.addLine(to: CGPoint(x: cx, y: y - 3))
                p.addLine(to: CGPoint(x: cx + 9, y: y + 5))
                ctx.stroke(p, with: .color(FP.violet.opacity(0.85 - CGFloat(i) * 0.2)), lineWidth: 1.6)
            }
        }
    }
}

struct BracketGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let inset: CGFloat = 12
            var p = Path()
            p.move(to: CGPoint(x: inset, y: inset + 10)); p.addLine(to: CGPoint(x: inset, y: inset)); p.addLine(to: CGPoint(x: inset + 10, y: inset))
            p.move(to: CGPoint(x: w - inset - 10, y: inset)); p.addLine(to: CGPoint(x: w - inset, y: inset)); p.addLine(to: CGPoint(x: w - inset, y: inset + 10))
            p.move(to: CGPoint(x: inset, y: h - inset - 10)); p.addLine(to: CGPoint(x: inset, y: h - inset)); p.addLine(to: CGPoint(x: inset + 10, y: h - inset))
            p.move(to: CGPoint(x: w - inset - 10, y: h - inset)); p.addLine(to: CGPoint(x: w - inset, y: h - inset)); p.addLine(to: CGPoint(x: w - inset, y: h - inset - 10))
            ctx.stroke(p, with: .color(FP.violet), lineWidth: 1.6)
        }
    }
}

// MARK: - Floating Crystals Background
struct FloatingCrystals: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                let seed: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
                    (0.12, 0.08, 14, 0.0), (0.78, 0.05, 10, 1.2), (0.62, 0.22, 12, 2.1),
                    (0.88, 0.34, 9, 0.7), (0.15, 0.42, 11, 1.8), (0.34, 0.55, 8, 2.9),
                    (0.55, 0.48, 13, 0.4), (0.80, 0.62, 10, 1.5), (0.20, 0.72, 12, 2.4),
                    (0.48, 0.78, 9, 0.9), (0.70, 0.86, 11, 2.0), (0.90, 0.92, 8, 1.1),
                    (0.08, 0.90, 10, 2.6), (0.36, 0.30, 7, 0.3),
                ]
                for (fx, fy, s, phase) in seed {
                    let drift = sin(t * 0.7 + phase) * 10
                    let cx = size.width * fx + drift
                    let cy = size.height * fy + cos(t * 0.5 + phase) * 8
                    let angle = t * 0.25 + phase
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: -s))
                    p.addLine(to: CGPoint(x: s * 0.8, y: 0))
                    p.addLine(to: CGPoint(x: 0, y: s))
                    p.addLine(to: CGPoint(x: -s * 0.8, y: 0))
                    p.closeSubpath()
                    var tr = CGAffineTransform.identity
                    tr = tr.translatedBy(x: cx, y: cy)
                    tr = tr.rotated(by: angle)
                    let final = p.applying(tr)
                    ctx.fill(final, with: .color(FP.violetSoft.opacity(0.30)))
                }
            }
        }
    }
}

// MARK: - Pill Tab Bars
struct PillTabBar: View {
    @Binding var selected: ContentView.Tab
    let onTweak: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            pillButton(icon: "gamecontroller.fill", title: "Games", active: false, action: {})
            pillButton(icon: "doc.text.fill", title: "Logs", active: false, action: {})
            pillButton(icon: "slider.horizontal.3", title: "Settings", active: false, action: {})
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.10), radius: 18, x: 0, y: 8)
        )
    }

    private func pillButton(icon: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(active ? FP.violet : FP.inkSoft)
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(active ? FP.violet : FP.inkSoft)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }
}

struct ModulePillTabBar: View {
    @Binding var selected: Int
    private let items: [(String, String)] = [
        ("scope", "Aim"),
        ("dot.radiowaves.left.and.right", "Antenna"),
        ("square.stack.3d.up.fill", "Skins"),
        ("sparkles", "Menu"),
        ("slider.horizontal.3", "Tweak"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                let active = idx == selected
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) { selected = idx }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.0)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(active ? FP.violetDeep : FP.inkSoft)
                        Text(item.1)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(active ? FP.violetDeep : FP.inkSoft)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        Group {
                            if active {
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color(red: 0.93, green: 0.89, blue: 1.0))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(FP.violet.opacity(0.35), lineWidth: 1)
                                    )
                            }
                        }
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            Capsule(style: .continuous)
                .fill(Color.white)
                .shadow(color: Color.black.opacity(0.10), radius: 18, x: 0, y: 8)
        )
    }
}

// MARK: - Preview
#Preview {
    ContentView()
}
