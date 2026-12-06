# kakaotalk-pc-uia

Windows용 카카오톡 PC를 PowerShell로 다루는 스크립트 모음이다. 방 열기, 메시지 보내기, 파일 보내기, 대화 내보내기를 Windows UI Automation(UIA)과 창 메시지로 처리한다. 화면 좌표를 누르거나 키보드를 흉내 내지 않아서 사람이 PC를 쓰는 중에 돌려도 다른 창에 글자가 들어가지 않는다.

PowerShell scripts that drive the KakaoTalk Windows desktop app through UI Automation and window messages, without mouse clicks or simulated keystrokes.

## 왜 만들었나

카톡 PC 자동화는 대개 좌표 클릭과 `Ctrl+V`·`Enter` 흉내로 한다. 그 방식은 창 자리가 조금만 바뀌어도 엉뚱한 곳을 누르고 사람이 다른 창에서 일하는 중이면 입력이 그 창으로 들어간다. 이 스크립트들은 카톡 창의 UIA 요소(입력칸, 전송 버튼, 채팅 목록 항목)를 이름과 클래스로 찾아서 바로 값을 넣거나 누른다.

매일 업무 알림을 보내고 업체 방 대화를 내보내는 데 몇 달째 쓰고 있다.

## 들어 있는 것

| 스크립트 | 하는 일 |
|---|---|
| `kakao-window.ps1` | 카톡 창 목록 보기, 옮기기, 앞으로 가져오기, 최소화, 닫기 |
| `kakao-main.ps1` | 트레이에 숨은 메인 창 되살리기(앞에 있던 창은 다시 앞으로) |
| `kakao-open.ps1` | 메인 창 채팅 목록에 보이는 방 열기 |
| `kakao-open-search.ps1` | 채팅방 검색 칸으로 방 찾아 열기 |
| `kakao-send.ps1` | 열린 방에 메시지 넣기·보내기, 보낸 뒤 대화 목록에서 확인 |
| `kakao-send-file.ps1` | 열린 방에 파일 보내기 |
| `kakao-export.ps1` | 방 대화를 txt로 내보내기(100% 끝날 때까지 기다림) |
| `save-dialog.ps1` | Windows 표준 저장·열기 창에 경로 넣고 누르기(카톡 밖에서도 씀) |

## 필요한 것

- Windows 10/11, Windows PowerShell 5.1
- 카카오톡 PC(창 이름은 한국어 UI 기준: `카카오톡`, `전송`, `채팅방, 참여자 검색`, `더보기`, `대화 내보내기`)
- 스크립트에 한글이 있어서 파일은 UTF-8 BOM으로 저장돼 있다. 고칠 때도 BOM을 유지해야 PowerShell 5.1이 한글을 제대로 읽는다.

## 쓰는 법

```powershell
# 카톡 창 목록
.\scripts\kakao-window.ps1 -Action list

# 방 열기(목록에 보이면 바로, 아니면 검색으로)
.\scripts\kakao-open.ps1 -Room "방 이름"
.\scripts\kakao-open-search.ps1 -Room "방 이름"

# 입력칸에 넣고 확인만(보내지 않음)
.\scripts\kakao-send.ps1 -Title "방 이름" -TextFile .\message.txt

# 보내기. 사람이 30초 안에 키보드·마우스를 썼으면 건너뜀(exit 2)
.\scripts\kakao-send.ps1 -Title "방 이름" -TextFile .\message.txt -Send -RequireIdleSec 30

# 파일 보내기
.\scripts\kakao-send-file.ps1 -Title "방 이름" -Path "C:\full\path\report.pdf"

# 대화 내보내기
.\scripts\kakao-export.ps1 -Room "방 이름" -Path "C:\full\path\room.txt"
```

메시지 파일은 UTF-8 텍스트다. 모든 스크립트는 결과를 한 줄 이상 출력하고 실패하면 exit 1을 돌려준다.

## 안전장치

- `kakao-send.ps1`은 방 창 제목과 방 안 머리글 이름이 다르면 멈춘다. 같은 제목 창이 둘 이상이어도 멈춘다.
- 입력칸에 이미 글이 있으면 덮어쓰지 않고 멈춘다. `-SendExisting`을 주면 그 글을 먼저 보낸다.
- 넣은 글을 다시 읽어 원문과 같을 때만 보낸다.
- 카톡은 입력칸 값이 바뀌거나 전송 버튼이 눌릴 때 창을 앞으로 끌어온다. 그래서 단계마다 원래 앞에 있던 창을 바로 되돌린다.
- `kakao-export.ps1`은 하위 메뉴에서 이름이 `대화 내보내기`로 시작하는 항목만 누른다. 같은 메뉴에 `대화 내용 모두 삭제`가 있다.
- `save-dialog.ps1`이 실패하면 좌표 클릭이나 키 입력으로 대신하지 않는다. 대신 누른 키가 다른 창에 들어갈 수 있어서다.

## 알려진 한계

- 카톡 업데이트로 UIA 이름·클래스(`ChatRoomItemDelegate`, `TextObjectTextArea`, `CommonChatItemDelegate` 등)가 바뀌면 다시 맞춰야 한다.
- `kakao-open.ps1`은 메인 창 목록에 지금 보이는 방만 연다.
- `kakao-export.ps1`은 하위 메뉴를 열려고 마우스 커서를 메뉴 위로 한 번 옮긴다(클릭은 안 함). 끝나면 커서를 제자리로 돌린다.
- 카카오가 제공하는 공식 API가 아니다. 쓰는 사람이 카카오톡 이용약관과 상대방 동의를 스스로 확인해야 한다.

## 라이선스

MIT
