# TodoBar

<img src="docs/character.png" width="88" align="right">

macOS 메뉴바 투두리스트. 작은 제임스 웹 우주망원경을 누르면 목록이 열리고, 옆 숫자는 남은 할 일 수.
터미널이나 Claude Code에서 `todo`로 추가·완료·삭제하면 바로 반영돼. 아이폰 미리알림과도 동기화돼.
패널에서 오늘 일정도 같이 볼 수 있어.
전부 끝내면 컨페티가 터지고, 남은 게 없는 동안 망원경은 불을 끄고 자 🎉💤

<p align="center"><img src="docs/celebrate.png" width="300"></p>

## 동작 원리
<img src="docs/sync-mechanism.gif" alt="TodoBar ↔ Reminders sync mechanism">

고화질 영상: [sync-mechanism.mp4](docs/sync-mechanism.mp4) (영어)

## 설치

### 릴리스
1. [Releases](../../releases)에서 `TodoBar-x.y.z.zip`을 풀어 `TodoBar.app`을 `~/Applications`로 옮겨.
2. 공증 안 된 앱이라 처음엔 우클릭 → **열기**. (또는 `xattr -dr com.apple.quarantine ~/Applications/TodoBar.app`)
3. CLI 연결 (`~/.local/bin`이 `PATH`에 있어야 해):
   ```bash
   mkdir -p ~/.local/bin && ln -sf ~/Applications/TodoBar.app/Contents/MacOS/todo ~/.local/bin/todo
   ```

### 소스 빌드
Xcode Command Line Tools(Swift 5.9+), macOS 13 이상.
```bash
git clone https://github.com/fl03er/todo-bar.git && cd todo-bar
./build.sh install     # 빌드 → ~/Applications, CLI 링크, 실행
./build.sh release     # 유니버설 zip → dist/
```
첫 실행 때 로그인 항목에 등록돼. 끄려면 패널 아래 「로그인 시 실행」.

## 메뉴바
- 시간표: 맨 위 칸에 메모장처럼 자유롭게 (`14:00-15:00 일정 정리`). 완료·지우기와 상관없이 남아 있어 (`~/.todo-bar/plan.txt`)
- 오늘 일정: 맥 캘린더의 일정을 보여줘. 오늘이 비어 있으면 1년 안에서 가장 가까운 날의 일정을 D-day와 함께. 공휴일 캘린더는 빼
- 추가: 입력칸에 쓰고 ⏎
- 완료: 동그라미나 글자 클릭. 10초쯤 뒤 목록에서 저절로 지워지고 (아이폰 미리알림에서도), 그 전에 다시 누르면 취소돼
- 삭제: 항목에 마우스 올리고 ✕

## `todo` CLI
```
todo [ls] [--json]          목록
todo add <할 일>             추가
todo done|undo|rm <번호|글자>...   완료 / 취소 / 삭제 (앱이 켜져 있으면 완료 후 10초쯤 뒤 지워짐)
todo edit <번호> <새 내용>    수정
todo clear [--all]          완료 항목(또는 전부) 지우기
todo path                   데이터 파일 경로
```
`<번호|글자>`는 `todo ls`의 번호이거나, 할 일에 들어 있는 글자(하나만 일치할 때).

Claude Code에서는 그냥 말하면 돼 ("장보기 추가해줘" → `todo add 장보기`). 매번 쓰게 하려면 `~/.claude/CLAUDE.md`에:
```markdown
- 할 일 목록은 `todo` CLI(TodoBar 메뉴바 앱)를 쓴다. 추가·완료·조회는 `todo ls / add / done / rm`.
```

## 캘린더
처음 실행할 때 캘린더 접근을 허용해 줘. 구글 캘린더는 시스템 설정 ▸ 인터넷 계정에서 구글 계정의 **캘린더**를 켜면 같이 보여.

## 아이폰 동기화
앱이 미리알림(EventKit)의 `TodoBar` 목록과 양방향으로 맞추고, iCloud가 그걸 아이폰에 전달해.
`~/.todo-bar/sync.json`에 마지막 동기화 상태를 기억해 두고, Mac·기준·미리알림을 비교해 바뀐 쪽을 반대편에 반영해. 둘 다 바뀌면 Mac 우선.
영상 소스는 [`promo/`](promo).

## 데이터 파일
- `~/.todo-bar/todos.json` (`TODO_BAR_DIR`로 폴더 변경). FSEvents로 감시해서 직접 고쳐도 바로 반영돼.
- `text`만 필수, 나머지는 자동으로 채워져:
  ```json
  [
    { "id": 1, "text": "보고서 초안 쓰기", "done": false, "createdAt": "2026-11-18T01:00:00Z" },
    { "text": "손으로 추가한 항목" }
  ]
  ```
- 앱과 CLI는 `.lock`을 걸고 원자적으로 저장해서 동시에 바꿔도 서로 안 덮어써. JSON이 깨져 있으면 아무도 덮어쓰지 않고 패널에 오류를 보여줘.

## 구조
```
Sources/Shared/TodoFile.swift   데이터 모델 + 파일 읽기/쓰기 (앱·CLI 공용)
Sources/App/                    메뉴바 앱 (AppKit + SwiftUI), ReminderSync.swift = 미리알림 동기화, Agenda.swift = 일정
Sources/CLI/main.swift          todo CLI
tools/bake-nebula.py            M27 사진 → 성운 그림(assets/nebula.png)과 앱 아이콘 그림
tools/bake-telescope.py         망원경 그림 → 메뉴바 아이콘(assets/telescope.png, @2x)
tools/make-icons.swift          assets/character.png로 앱 아이콘 생성
promo/                          동기화 영상 소스 (HTML + 병렬 렌더러)
```

## 라이선스
코드는 MIT. 성운 그림(`assets/nebula.png`, `assets/character.png`, `docs/`의 그림)은 [M27 사진](https://commons.wikimedia.org/wiki/File:M27_-_32-inch_Schulman_Telescope,_Mount_Lemmon.jpg)(Adam Block/Steward Observatory/University of Arizona)을 오려 내고 색을 조금 손본 거라, 원본과 같은 [CC BY-SA 3.0 US](https://creativecommons.org/licenses/by-sa/3.0/us/deed.en)야.
메뉴바 아이콘(`assets/telescope.png`, `@2x`)은 NASA의 [제임스 웹 우주망원경 그림](https://commons.wikimedia.org/wiki/File:James_Webb_Space_Telescope_2009_top.jpg)(퍼블릭 도메인)으로 만들었어.
