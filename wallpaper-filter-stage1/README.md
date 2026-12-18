# 💧 배경화면 필터 — 1단계 기술 검증 프로토타입

macOS 26 Tahoe 기준 **1단계 기술 검증용 초경량 Swift 프로토타입**입니다.
배경화면을 바꾸지 않고, **지금 배경화면 바로 위에 투명 오버레이를 얹을 수 있는지**를 실제로 확인하는 목적만 가집니다.
2·3단계의 계절/상시 모드, 리퀴드 글라스 선택 패널 등은 들어 있지 않습니다.

## 파일

| 파일 | 설명 |
|---|---|
| `Stage1Prototype.swift` | 단일 Swift 파일 (AppKit + QuartzCore + Darwin, 외부 의존성 0개, Xcode 프로젝트 불필요) |
| `run.sh` | 컴파일 + 실행 스크립트 |
| `README.md` | 이 문서 |

## 실행 방법

### 터미널에 붙여넣는 한 줄

```bash
mkdir -p ~/wallpaper-filter-stage1 && curl -fsSL -o ~/wallpaper-filter-stage1/Stage1Prototype.swift https://raw.githubusercontent.com/pomm2/pomm2.github.io/main/wallpaper-filter-stage1/Stage1Prototype.swift && curl -fsSL -o ~/wallpaper-filter-stage1/run.sh https://raw.githubusercontent.com/pomm2/pomm2.github.io/main/wallpaper-filter-stage1/run.sh && bash ~/wallpaper-filter-stage1/run.sh
```

> **준비물**: macOS 26 Tahoe + `swiftc`(Xcode Command Line Tools). 없으면 `xcode-select --install` 한 번.
> `run.sh`가 내부에서 실행하는 명령은 아래 한 줄입니다.

```bash
swiftc -O -framework Cocoa -framework QuartzCore Stage1Prototype.swift -o /tmp/wf-stage1 && /tmp/wf-stage1
```

이미 파일을 받아 둔 폴더가 있으면 `bash run.sh` 만 실행하면 됩니다.

## 이 프로토타입에서 확인할 5가지 (1단계 검증 범위)

| # | 확인 항목 | 보는 법 |
|---|---|---|
| 1 | 배경화면 위 투명 오버레이 | 배경화면은 그대로인데 그 위에 아주 옅은 물방울·빛 입자와 색조가 떠 있는지 |
| 2 | 클릭 통과 | 바탕화면 아이콘 클릭·드래그, 폴더 열기, 다른 앱 창 조작이 평소처럼 되는지 |
| 3 | 스페이스 전환 · 전체화면 · 다중 모니터 | 스페이스를 옮겨도 오버레이가 남아 있는지 / 전체화면 앱과 충돌하지 않는지 / 모니터를 꽂거나 빼면 터미널에 `[화면 변경]`이 찍히고 새 모니터에도 오버레이가 생기는지 |
| 4 | 독/메뉴바/아이콘 가독성 | 오버레이가 켜진 상태에서 메뉴바·독·바탕화면 아이콘 글자가 읽히는지. 메뉴바 💧 → `오버레이 끄기/켜기`, `낮/밤 틴트 전환`으로 켜고 꺼서 비교 |
| 5 | CPU/메모리 사용량 | 터미널에 5초마다 찍히는 `[측정] …` 숫자. 30초 뒤 `[요약]` 한 줄 |

## 메뉴바 💧 메뉴 (항목 3개)

- **오버레이 끄기 / 오버레이 켜기** — 오버레이와 입자 방출을 끄고 켭니다.
- **낮/밤 틴트 전환 (현재: 낮/밤)** — 낮: 아주 옅은 낮 색조 + 은은한 물방울. 밤: 화면 전체가 조금 어두워지고 빛 입자가 더 선명해집니다.
- **종료** — 프로토타입 종료 (터미널에서 `Control+C`도 가능).

## 터미널 출력 형식

```
════════════════════════════════════════════════════════
 💧 배경화면 필터 — 1단계 기술 검증 프로토타입 (macOS 26)
════════════════════════════════════════════════════════
[시작] 오버레이 1대 · 윈도우 레벨 -2147483604 (desktopIconWindow - 1)
[안내] 메뉴바 💧 아이콘 → [오버레이 끄기/켜기] · [낮/밤 틴트 전환] · [종료]
[안내] 5초마다 [측정] 줄을 출력하고, 30초 경과 시 [요약] 한 줄을 출력합니다.
[안내] 종료: 메뉴바 💧 → 종료 (또는 이 터미널에서 Control+C)
[측정] CPU: 1.2% | 메모리: 48.3 MB | 모니터: 1대
[측정] CPU: 0.9% | 메모리: 48.5 MB | 모니터: 1대
...
[요약] 30초 경과 — 평균 CPU: 1.0% (최대 2.4%) | 메모리: 48.5 MB (최대 49.0 MB) | 모니터: 1대 | 오버레이: 켜짐 | 틴트: 낮
```

- **CPU**: 직전 5초 구간의 프로세스 CPU 시간(사용자 + 시스템, `getrusage(RUSAGE_SELF)`) ÷ 흐른 시간 × 100.
  **100% = CPU 코어 1개를 꽉 채운 양**입니다(활성 모니터와 같은 기준).
- **메모리**: 상주 메모리(RSS, `task_info(MACH_TASK_BASIC_INFO)`의 `resident_size`)를 MB로 환산한 값.
  활성 모니터의 '메모리' 열(물리 풋프린트)과는 수치가 조금 다를 수 있습니다.
- 숫자가 궁금하면 터미널에 찍힌 `[측정]`/`[요약]` 줄을 그대로 복사해 보내면 됩니다.

## 구현 메모 (1단계 범위)

- **오버레이 윈도우** — `NSScreen.screens` 각각에 대해
  `NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)` 생성.
  - `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false`
  - **윈도우 레벨**: `NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)`
    → 실제 배경화면 바로 위, 바탕화면 아이콘·독·메뉴바·앱 창 아래.
  - **클릭 통과**: `ignoresMouseEvents = true`
  - **스페이스·전체화면 대응**: `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]`
- **모니터 변경** — `NSApplication.didChangeScreenParametersNotification`을 구독해 화면 구성이 바뀌면(모니터 추가/제거, 해상도·배치 변경) 오버레이 윈도우를 전부 새로 만듭니다.
- **시각 확인용 테스트 필터** — `CAGradientLayer`(낮/밤 틴트 + 방사형 빛 번짐)와 `CAEmitterLayer`(아주 드문 반투명 물방울 1종 + 빛 입자 1종). 입자 이미지는 외부 에셋 없이 CoreGraphics로 그 자리에서 만듭니다. 독·아이콘·메뉴바 가독성을 해치지 않도록 전체적으로 아주 옅게 잡았습니다.
- **앱 형태** — `NSApplication.shared.setActivationPolicy(.accessory)`로 Dock 아이콘이 없는 메뉴바 앱처럼 동작합니다. 앱 번들 없이 실행 파일 하나로 돌아갑니다.

## 문제 해결

- `swiftc: command not found` → `xcode-select --install` 후 다시 실행.
- 오버레이가 안 보이면: 앱 창에 덮이지 않은 바탕화면 빈 영역에서 확인하고, 메뉴바 💧 메뉴가 `오버레이 끄기`로 표시되는지(= 켜진 상태인지) 확인하세요.
- 스테이지 매니저(Stage Manager)를 쓰는 경우 데스크탑 스페이스에서 확인하세요.
- 종료: 메뉴바 💧 → `종료` (또는 터미널에서 `Control+C`).
