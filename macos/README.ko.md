# Menu Bar Dice (메뉴바 주사위)

**vividii kim** 제작, 레트로 흑백 macOS 메뉴바 게임. 아이콘을 클릭하면 굴러가고, 빠르게 연타하면 3단계까지 가속됩니다. 결과는 롤 시작 순간에 확정되며, 클릭은 연출에만 영향을 주고 확률에는 영향을 주지 않습니다. 정지한 뒤에는 결과 이미지가 정사각형 메뉴바 테두리 안에 다음 롤까지 그대로 고정됩니다(주사위는 테두리 안의 큰 점으로만 표시).

## 모드
- 주사위
- O / X
- Y / N
- 위 / 아래
- 좌 / 우
- Number

## 플레이
- 메뉴바 타일을 좌클릭하면 굴러갑니다. 한 번만 눌러도 알아서 멈춥니다.
- 빠르게 계속 클릭하면 단계가 오르고, 반전과 흔들림 효과가 나옵니다.
- 멈춘 뒤 리액션 펄스로 신호가 얼마나 강한지 알 수 있습니다. 강한 예스가 나올 때까지, 강한 6이 나올 때까지 굴려보세요.
- 우클릭하면 설정, 로그인 시 자동 실행, 정보, 나가기 메뉴가 나옵니다.

## 설치
**설치 파일 (가장 쉬움):** https://github.com/vividiikim/menu-bar-dice/releases/latest 에서 `MenuBarDice_v1.0_macOS.pkg`를 받아 더블클릭하세요. 설치 창 안내대로 계속 → 설치를 누르면(맥 비밀번호를 물어볼 수 있습니다) **Menu Bar Dice.app**이 **응용 프로그램** 폴더에 설치됩니다. 응용 프로그램에서 실행하면 메뉴바에 주사위 타일이 나타납니다(Dock 아이콘은 없습니다). 빌드 도구 필요 없습니다. macOS 13+ 필요.

**첫 실행 경고:** 애플 공증을 받지 않은 설치 파일과 앱이라 처음 열 때 개발자를 확인할 수 없다는 경고로 막힐 수 있습니다. 정상입니다. 한 번 열기를 시도한 뒤 **시스템 설정 → 개인정보 보호 및 보안**으로 가서 아래쪽의 **그래도 열기**를 누르세요(처음 한 번만). 구버전 macOS에서는 파일을 우클릭 → **열기**도 됩니다.

**완성 앱 zip (대안):** 같은 릴리즈 페이지에서 `MenuBarDice_v1.0_macOS.zip`을 받아 압축을 풀고, **Menu Bar Dice.app**을 **응용 프로그램** 폴더에 끌어다 넣으세요.

**소스 빌드:** 같은 릴리즈 페이지에서 소스 zip을 받아 압축을 풀고 `build.command`를 더블클릭하세요. macOS 13+와 Xcode Command Line Tools(`xcode-select --install`)가 필요합니다. 빌드해서 `/Applications`에 넣고 실행합니다.

**배포용 설치 파일 만들기(개발자용):** 맥에서 `package-pkg.command`를 더블클릭하면 유니버설 바이너리(Apple Silicon + Intel, 가능할 때)로 빌드해 `Menu Bar Dice.app`을 만들고 임시 서명한 뒤, GitHub 릴리즈에 올릴 서명 없는 `MenuBarDice_v1.0_macOS.pkg` 설치 파일(응용 프로그램 폴더에 설치)을 생성합니다. `package.command`는 같은 방식으로 대안인 완성 앱 zip(`MenuBarDice_v1.0_macOS.zip`, 앱 + `INSTALL.txt`)을 만듭니다. 둘 다 공증이 아니므로 위 첫 실행 경고는 그대로 뜹니다.

## 설정
- 모드를 선택할 수 있습니다.
- Number 모드에서는 Min과 Max 값을 정할 수 있습니다.
- 자동 롤을 켜거나 끄고, 대기 중 얼마나 자주 굴릴지 정할 수 있습니다.
- 아이콘 색상은 시스템 화면 모드를 따릅니다.

후원: https://buymeacoffee.com/vividiikim
홈페이지: https://muse.ai/s/menu-bar-dice-homepage-xkxl75xzb6a0ru/IWsRB3wJfkdWXF5NwM3vKJR2_5CSVC6t_af0dlikl4A

© 2026 vividii kim. All rights reserved.
