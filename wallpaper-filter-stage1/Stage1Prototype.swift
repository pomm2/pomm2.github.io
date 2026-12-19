//
//  Stage1Prototype.swift
//  배경화면 필터 — 1단계 기술 검증용 초경량 프로토타입 (macOS 26 Tahoe)
//
//  AppKit + QuartzCore + Darwin만 사용하며 외부 의존성은 없다.
//  Xcode 프로젝트 없이 터미널에서 swiftc 한 번으로 컴파일·실행한다.
//
//  실행:
//    swiftc -O -framework Cocoa -framework QuartzCore Stage1Prototype.swift -o /tmp/wf-stage1 && /tmp/wf-stage1
//
//  1단계 검증 범위만 구현한다 (2·3단계 계절/상시 모드는 넣지 않는다):
//    1) 배경화면 바로 위에 투명 오버레이 — 모든 NSScreen.screens 각각 1개
//    2) 윈도우 레벨 = CGWindowLevelForKey(.desktopIconWindow) - 1
//       (실제 배경화면 바로 위, 바탕화면 아이콘·독·메뉴바·앱 창 아래)
//    3) 클릭 통과 — ignoresMouseEvents = true
//    4) 스페이스 전환·전체화면·다중 모니터 대응
//       — collectionBehavior + NSApplication.didChangeScreenParametersNotification
//    5) 시각 확인용 최소 필터 — CAGradientLayer + CAEmitterLayer(은은한 물방울·빛 입자)
//       + 메뉴바 💧 아이콘 항목 3개: [오버레이 켜기/끄기] [낮/밤 틴트 전환] [종료]
//       + 5초마다 CPU/메모리 숫자 stdout 출력, 30초 경과 시 요약 1줄
//

import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import Darwin

// MARK: - 터미널 출력

/// 터미널 stdout으로 한 줄을 즉시 내보낸다(파이프로 받아도 바로 보이도록 flush).
func wfLog(_ message: String) {
    print(message)
    fflush(stdout)
}

// MARK: - 오버레이 뷰 (모니터 1대분)

/// 화면 한 대를 덮는 투명 NSView.
/// - CAGradientLayer 2장: 낮/밤 틴트(전체 색조)와 빛 번짐(방사형)
/// - CAEmitterLayer: 아주 은은한 반투명 물방울 + 빛 입자
final class OverlayView: NSView {

    // MARK: 레이어

    private let tintLayer = CAGradientLayer()
    private let glowLayer = CAGradientLayer()
    private let emitterLayer = CAEmitterLayer()

    // MARK: 입자 세포 (모니터마다 1벌씩 따로 가진다)

    private let dropletCell = CAEmitterCell()
    private let moteCell = CAEmitterCell()

    // MARK: 상태

    private var night = false
    private var emitting = true

    // 입자 방출량 — 낮은 아주 적게, 밤은 빛 입자가 조금 더 선명하게
    private static let dayDropletBirthRate: Float = 1.6
    private static let nightDropletBirthRate: Float = 2.2
    private static let dayMoteBirthRate: Float = 3.0
    private static let nightMoteBirthRate: Float = 5.0

    // MARK: 생성

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        autoresizingMask = [.width, .height]
        buildLayers()
        buildEmitter()
        applyPalette(night: false, animated: false)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isOpaque: Bool { false }

    override func makeBackingLayer() -> CALayer {
        let backing = CALayer()
        backing.isOpaque = false
        backing.masksToBounds = true
        return backing
    }

    override func layout() {
        super.layout()
        updateLayerGeometry()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateLayerGeometry()
    }

    // MARK: 레이어 구성

    private func buildLayers() {
        guard let root = layer else { return }
        root.backgroundColor = NSColor.clear.cgColor
        root.masksToBounds = true

        // 1) 낮/밤 틴트 — 화면 전체를 아주 옅게 물들인다.
        tintLayer.type = .axial
        tintLayer.startPoint = CGPoint(x: 0.12, y: 1.0)
        tintLayer.endPoint = CGPoint(x: 0.88, y: 0.0)
        tintLayer.zPosition = 1
        root.addSublayer(tintLayer)

        // 2) 빛 번짐 — 한쪽 모서리에 옅은 빛만 얹는다.
        glowLayer.type = .radial
        glowLayer.startPoint = CGPoint(x: 0.72, y: 0.82)
        glowLayer.endPoint = CGPoint(x: 1.14, y: 0.08)
        glowLayer.zPosition = 2
        root.addSublayer(glowLayer)

        // 3) 물방울·빛 입자 — 화면 전체 부피에서 아주 드물게 태어난다.
        emitterLayer.emitterShape = .rectangle
        emitterLayer.emitterMode = .volume
        emitterLayer.preservesDepth = false
        emitterLayer.zPosition = 3
        root.addSublayer(emitterLayer)

        updateLayerGeometry()
    }

    private func updateLayerGeometry() {
        let bounds = self.bounds
        guard bounds.width > 0, bounds.height > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        tintLayer.frame = bounds
        glowLayer.frame = bounds
        emitterLayer.frame = bounds
        emitterLayer.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
        emitterLayer.emitterSize = bounds.size
        CATransaction.commit()
    }

    // MARK: 입자 구성

    private func buildEmitter() {
        // ── 물방울: 아주 천천히 아래로 흘러내리는 반투명 방울 ──
        if let dropImage = OverlayView.makeDropletImage(diameter: 48) {
            dropletCell.contents = dropImage
        }
        dropletCell.birthRate = OverlayView.dayDropletBirthRate
        dropletCell.lifetime = 18.0
        dropletCell.lifetimeRange = 6.0
        dropletCell.velocity = 7.0
        dropletCell.velocityRange = 4.0
        dropletCell.emissionLongitude = -.pi / 2.0   // AppKit(y 위) 좌표계: 아래쪽
        dropletCell.emissionRange = .pi / 3.0
        dropletCell.xAcceleration = 0.8
        dropletCell.yAcceleration = -2.4
        dropletCell.scale = 0.55
        dropletCell.scaleRange = 0.30
        dropletCell.scaleSpeed = -0.008
        dropletCell.spin = 0.0
        dropletCell.spinRange = 0.4
        dropletCell.alphaSpeed = -0.055
        // CAEmitterCell의 필터 속성은 CALayerContentsFilter가 아니라 String이라 rawValue로 넣는다.
        dropletCell.magnificationFilter = CALayerContentsFilter.trilinear.rawValue
        dropletCell.minificationFilter = CALayerContentsFilter.trilinear.rawValue

        // ── 빛 입자: 화면 위를 아주 천천히 떠도는 작은 빛알 ──
        if let moteImage = OverlayView.makeMoteImage(diameter: 32) {
            moteCell.contents = moteImage
        }
        moteCell.birthRate = OverlayView.dayMoteBirthRate
        moteCell.lifetime = 10.0
        moteCell.lifetimeRange = 4.0
        moteCell.velocity = 5.0
        moteCell.velocityRange = 2.5
        moteCell.emissionLongitude = .pi / 2.0       // 위쪽
        moteCell.emissionRange = .pi / 2.0
        moteCell.xAcceleration = 0.4
        moteCell.yAcceleration = 0.5
        moteCell.scale = 0.26
        moteCell.scaleRange = 0.16
        moteCell.scaleSpeed = -0.012
        moteCell.alphaSpeed = -0.05
        moteCell.magnificationFilter = CALayerContentsFilter.trilinear.rawValue
        moteCell.minificationFilter = CALayerContentsFilter.trilinear.rawValue

        emitterLayer.emitterCells = [dropletCell, moteCell]
        emitterLayer.beginTime = CACurrentMediaTime()
    }

    // MARK: 팔레트 (낮/밤)

    /// 낮·밤 틴트와 입자 색을 바꾼다.
    /// 밤에는 화면 전체가 조금 어두워지고, 빛 입자는 더 선명해진다.
    func applyPalette(night: Bool, animated: Bool) {
        self.night = night

        let tintColors: [CGColor]
        let tintLocations: [NSNumber]
        let glowColors: [CGColor]

        if night {
            tintColors = [
                NSColor(calibratedRed: 0.05, green: 0.07, blue: 0.18, alpha: 0.42).cgColor,
                NSColor(calibratedRed: 0.03, green: 0.04, blue: 0.12, alpha: 0.32).cgColor,
                NSColor(calibratedRed: 0.01, green: 0.02, blue: 0.07, alpha: 0.46).cgColor
            ]
            tintLocations = [0.0, 0.52, 1.0]
            glowColors = [
                NSColor(calibratedRed: 0.62, green: 0.76, blue: 1.0, alpha: 0.20).cgColor,
                NSColor(calibratedRed: 0.62, green: 0.76, blue: 1.0, alpha: 0.0).cgColor
            ]
            dropletCell.color = NSColor(calibratedRed: 0.78, green: 0.88, blue: 1.0, alpha: 0.95).cgColor
            moteCell.color = NSColor(calibratedRed: 0.92, green: 0.96, blue: 1.0, alpha: 1.0).cgColor
            dropletCell.birthRate = OverlayView.nightDropletBirthRate
            moteCell.birthRate = OverlayView.nightMoteBirthRate
        } else {
            tintColors = [
                NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.88, alpha: 0.07).cgColor,
                NSColor(calibratedWhite: 1.0, alpha: 0.0).cgColor,
                NSColor(calibratedRed: 0.74, green: 0.87, blue: 1.0, alpha: 0.07).cgColor
            ]
            tintLocations = [0.0, 0.5, 1.0]
            glowColors = [
                NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.86, alpha: 0.12).cgColor,
                NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.86, alpha: 0.0).cgColor
            ]
            dropletCell.color = NSColor(calibratedRed: 0.90, green: 0.95, blue: 1.0, alpha: 0.55).cgColor
            moteCell.color = NSColor(calibratedRed: 1.0, green: 0.97, blue: 0.88, alpha: 0.65).cgColor
            dropletCell.birthRate = OverlayView.dayDropletBirthRate
            moteCell.birthRate = OverlayView.dayMoteBirthRate
        }

        if animated {
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.6)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeInEaseOut))
        }
        tintLayer.colors = tintColors
        tintLayer.locations = tintLocations
        glowLayer.colors = glowColors
        glowLayer.locations = [0.0, 1.0]
        if animated {
            CATransaction.commit()
        }

        // 꺼진 상태에서 팔레트만 바꾼 경우, 새 입자가 나오지 않게 다시 0으로 되돌린다.
        if !emitting {
            setEmitting(false)
        }
    }

    /// 오버레이 켜짐/꺼짐에 맞춰 새 입자 방출을 멈추거나 재개한다.
    func setEmitting(_ on: Bool) {
        emitting = on
        if on {
            dropletCell.birthRate = night ? OverlayView.nightDropletBirthRate : OverlayView.dayDropletBirthRate
            moteCell.birthRate = night ? OverlayView.nightMoteBirthRate : OverlayView.dayMoteBirthRate
        } else {
            dropletCell.birthRate = 0.0
            moteCell.birthRate = 0.0
        }
    }

    // MARK: 테스트용 입자 이미지 (외부 에셋 없이 코드로 그림)

    /// 유리 방울 느낌의 반투명 원 — 가운데는 거의 투명, 가장자리에 옅은 빛 테두리, 작은 하이라이트.
    private static func makeDropletImage(diameter: Int) -> CGImage? {
        let size = CGFloat(diameter)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: diameter,
            height: diameter,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

        let center = CGPoint(x: size / 2.0, y: size / 2.0)
        let radius = size / 2.0 - 1.0

        let colors = [
            NSColor(calibratedWhite: 1.0, alpha: 0.02).cgColor,
            NSColor(calibratedWhite: 1.0, alpha: 0.05).cgColor,
            NSColor(calibratedWhite: 1.0, alpha: 0.30).cgColor,
            NSColor(calibratedWhite: 1.0, alpha: 0.0).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.55, 0.86, 1.0]

        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else {
            return nil
        }
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0.0,
            endCenter: center,
            endRadius: radius,
            options: []
        )

        // 작은 하이라이트 — 유리 방울의 빛 맺힘
        let highlight = CGRect(
            x: center.x - radius * 0.40,
            y: center.y + radius * 0.18,
            width: radius * 0.42,
            height: radius * 0.28
        )
        ctx.setFillColor(NSColor(calibratedWhite: 1.0, alpha: 0.45).cgColor)
        ctx.fillEllipse(in: highlight)

        return ctx.makeImage()
    }

    /// 부드럽게 퍼지는 작은 빛알.
    private static func makeMoteImage(diameter: Int) -> CGImage? {
        let size = CGFloat(diameter)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: nil,
            width: diameter,
            height: diameter,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return nil }

        ctx.clear(CGRect(x: 0, y: 0, width: size, height: size))

        let center = CGPoint(x: size / 2.0, y: size / 2.0)
        let radius = size / 2.0 - 1.0

        let colors = [
            NSColor(calibratedWhite: 1.0, alpha: 0.95).cgColor,
            NSColor(calibratedWhite: 1.0, alpha: 0.32).cgColor,
            NSColor(calibratedWhite: 1.0, alpha: 0.0).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0.0, 0.32, 1.0]

        guard let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: locations) else {
            return nil
        }
        ctx.drawRadialGradient(
            gradient,
            startCenter: center,
            startRadius: 0.0,
            endCenter: center,
            endRadius: radius,
            options: []
        )

        return ctx.makeImage()
    }
}

// MARK: - 앱 델리게이트 (메뉴바 아이콘 + 오버레이 윈도우 + 측정)

@MainActor
final class Stage1AppDelegate: NSObject, NSApplicationDelegate {

    // 오버레이 상태
    private var overlayWindows: [NSWindow] = []
    private var overlayViews: [OverlayView] = []
    private var overlayEnabled = true
    private var nightMode = false

    // 메뉴바
    private var statusItem: NSStatusItem?
    private var overlayMenuItem: NSMenuItem?
    private var tintMenuItem: NSMenuItem?

    // 측정
    private var measurementTimer: Timer?
    private var startUptime: TimeInterval = 0
    private var lastSampleUptime: TimeInterval = 0
    private var lastCPUTime: Double = 0
    private var lastMemoryBytes: Double = 0
    private var summaryPrinted = false
    private var sampleCount = 0
    private var cpuSum = 0.0
    private var cpuMax = 0.0
    private var memoryMax = 0.0

    /// 실제 배경화면 바로 위, 바탕화면 아이콘·독·메뉴바·앱 창 아래.
    private var desktopIconWindowLevel: NSWindow.Level {
        NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
    }

    // MARK: NSApplicationDelegate

    func applicationDidFinishLaunching(_ notification: Notification) {
        let now = ProcessInfo.processInfo.systemUptime
        startUptime = now
        lastSampleUptime = now
        lastCPUTime = Stage1AppDelegate.currentCPUTimeSeconds() ?? 0.0
        lastMemoryBytes = Stage1AppDelegate.currentResidentMemoryBytes() ?? 0.0

        setupStatusItem()
        rebuildOverlayWindows()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        let timer = Timer(
            timeInterval: 5.0,
            target: self,
            selector: #selector(measurementTick(_:)),
            userInfo: nil,
            repeats: true
        )
        RunLoop.main.add(timer, forMode: .common)
        measurementTimer = timer

        wfLog("════════════════════════════════════════════════════════")
        wfLog(" 💧 배경화면 필터 — 1단계 기술 검증 프로토타입 (macOS 26)")
        wfLog("════════════════════════════════════════════════════════")
        wfLog("[시작] 오버레이 \(overlayWindows.count)대 · 윈도우 레벨 \(desktopIconWindowLevel.rawValue) (desktopIconWindow - 1)")
        wfLog("[안내] 메뉴바 💧 아이콘 → [오버레이 끄기/켜기] · [낮/밤 틴트 전환] · [종료]")
        wfLog("[안내] 5초마다 [측정] 줄을 출력하고, 30초 경과 시 [요약] 한 줄을 출력합니다.")
        wfLog("[안내] 종료: 메뉴바 💧 → 종료 (또는 이 터미널에서 Control+C)")
    }

    func applicationWillTerminate(_ notification: Notification) {
        measurementTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        wfLog("[종료] 프로토타입을 종료했습니다.")
    }

    // MARK: 메뉴바 (💧 아이콘 · 항목 3개)

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "💧"
        item.button?.toolTip = "배경화면 필터 (1단계 프로토타입)"

        let menu = NSMenu()

        let overlayItem = NSMenuItem(
            title: "오버레이 끄기",
            action: #selector(toggleOverlay),
            keyEquivalent: ""
        )
        overlayItem.target = self
        menu.addItem(overlayItem)
        overlayMenuItem = overlayItem

        let tintItem = NSMenuItem(
            title: "낮/밤 틴트 전환 (현재: 낮)",
            action: #selector(toggleTint),
            keyEquivalent: ""
        )
        tintItem.target = self
        menu.addItem(tintItem)
        tintMenuItem = tintItem

        let quitItem = NSMenuItem(
            title: "종료",
            action: #selector(quitPrototype),
            keyEquivalent: ""
        )
        quitItem.target = self
        menu.addItem(quitItem)

        item.menu = menu
        statusItem = item
        refreshMenuTitles()
    }

    private func refreshMenuTitles() {
        overlayMenuItem?.title = overlayEnabled ? "오버레이 끄기" : "오버레이 켜기"
        tintMenuItem?.title = nightMode ? "낮/밤 틴트 전환 (현재: 밤)" : "낮/밤 틴트 전환 (현재: 낮)"
    }

    // MARK: 메뉴 동작

    @objc private func toggleOverlay() {
        overlayEnabled.toggle()
        for window in overlayWindows {
            if overlayEnabled {
                window.orderFrontRegardless()
            } else {
                window.orderOut(nil)
            }
        }
        for view in overlayViews {
            view.setEmitting(overlayEnabled)
        }
        refreshMenuTitles()
        wfLog("[토글] 오버레이 \(overlayEnabled ? "켜짐" : "꺼짐") · 모니터 \(overlayWindows.count)대")
    }

    @objc private func toggleTint() {
        nightMode.toggle()
        for view in overlayViews {
            view.applyPalette(night: nightMode, animated: true)
        }
        refreshMenuTitles()
        wfLog("[토글] 낮/밤 틴트: \(nightMode ? "밤" : "낮")")
    }

    @objc private func quitPrototype() {
        NSApplication.shared.terminate(nil)
    }

    // MARK: 화면 구성 변경 (모니터 추가·제거·해상도/배치 변경)

    @objc private func screenParametersDidChange(_ notification: Notification) {
        rebuildOverlayWindows()
        wfLog("[화면 변경] 모니터 \(overlayWindows.count)대 · 오버레이 \(overlayEnabled ? "켜짐" : "꺼짐")")
    }

    // MARK: 오버레이 윈도우

    private func rebuildOverlayWindows() {
        destroyOverlayWindows()

        let level = desktopIconWindowLevel
        let screens = NSScreen.screens

        for screen in screens {
            let frame = screen.frame

            let window = NSWindow(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.level = level
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.title = "Wallpaper Filter Stage 1 Overlay"
            window.isMovable = false
            window.isMovableByWindowBackground = false
            window.animationBehavior = .none
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.isExcludedFromWindowsMenu = true
            window.isRestorable = false
            window.tabbingMode = .disallowed
            window.setFrame(frame, display: false)

            let view = OverlayView(frame: CGRect(origin: .zero, size: frame.size))
            view.applyPalette(night: nightMode, animated: false)
            view.setEmitting(overlayEnabled)
            window.contentView = view

            if overlayEnabled {
                window.orderFrontRegardless()
            }

            overlayWindows.append(window)
            overlayViews.append(view)
        }
    }

    private func destroyOverlayWindows() {
        for window in overlayWindows {
            window.orderOut(nil)
            window.contentView = nil
            window.close()
        }
        overlayWindows.removeAll()
        overlayViews.removeAll()
    }

    // MARK: CPU · 메모리 측정 (5초마다)

    @objc private func measurementTick(_ timer: Timer) {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - startUptime
        let wallDelta = now - lastSampleUptime

        let cpuTotal = Stage1AppDelegate.currentCPUTimeSeconds() ?? lastCPUTime
        let memoryBytes = Stage1AppDelegate.currentResidentMemoryBytes() ?? lastMemoryBytes

        let cpuDelta = max(0.0, cpuTotal - lastCPUTime)
        let cpuPercent = wallDelta > 0 ? (cpuDelta / wallDelta) * 100.0 : 0.0
        let memoryMB = memoryBytes / 1_048_576.0

        sampleCount += 1
        cpuSum += cpuPercent
        cpuMax = max(cpuMax, cpuPercent)
        memoryMax = max(memoryMax, memoryMB)

        let monitorCount = overlayWindows.count
        let line = "[측정] CPU: " + String(format: "%.1f", cpuPercent)
            + "% | 메모리: " + String(format: "%.1f", memoryMB)
            + " MB | 모니터: \(monitorCount)대"
        wfLog(line)

        if elapsed >= 29.0 && !summaryPrinted {
            summaryPrinted = true
            let averageCPU = sampleCount > 0 ? cpuSum / Double(sampleCount) : 0.0
            let summary = "[요약] 30초 경과 — 평균 CPU: " + String(format: "%.1f", averageCPU)
                + "% (최대 " + String(format: "%.1f", cpuMax) + "%)"
                + " | 메모리: " + String(format: "%.1f", memoryMB)
                + " MB (최대 " + String(format: "%.1f", memoryMax) + " MB)"
                + " | 모니터: \(monitorCount)대"
                + " | 오버레이: \(overlayEnabled ? "켜짐" : "꺼짐")"
                + " | 틴트: \(nightMode ? "밤" : "낮")"
            wfLog(summary)
        }

        lastSampleUptime = now
        lastCPUTime = cpuTotal
        lastMemoryBytes = memoryBytes
    }

    // MARK: Darwin 측정 도우미

    /// 프로세스 누적 CPU 시간(초) — getrusage(RUSAGE_SELF)의 사용자 + 시스템 시간.
    private static func currentCPUTimeSeconds() -> Double? {
        var usage = rusage()
        guard getrusage(RUSAGE_SELF, &usage) == 0 else { return nil }
        let user = Double(usage.ru_utime.tv_sec) + Double(usage.ru_utime.tv_usec) / 1_000_000.0
        let system = Double(usage.ru_stime.tv_sec) + Double(usage.ru_stime.tv_usec) / 1_000_000.0
        return user + system
    }

    /// 프로세스 상주 메모리(resident size, 바이트) — task_info(MACH_TASK_BASIC_INFO).
    private static func currentResidentMemoryBytes() -> Double? {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<mach_task_basic_info>.stride / MemoryLayout<natural_t>.stride
        )
        let result = withUnsafeMutablePointer(to: &info) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), rebound, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return Double(info.resident_size)
    }
}

// MARK: - 진입점 (단일 파일 top-level 코드)

// 단일 파일 top-level 코드는 synchronous nonisolated 컨텍스트로 취급되므로,
// 메인 스레드에서 실행된다는 점을 이용해 MainActor 격리 안에서 앱을 띄운다.
MainActor.assumeIsolated {
    let application = NSApplication.shared
    let appDelegate = Stage1AppDelegate()
    application.delegate = appDelegate
    _ = application.setActivationPolicy(.accessory)

    withExtendedLifetime(appDelegate) {
        application.run()
    }
}
