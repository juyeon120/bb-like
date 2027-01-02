# 로이체스

AI와 1대1로 계속 두면서 배우는 체스판. 막히면 힌트를 눌러 추천수를 본다.

상대 AI도 힌트도 브라우저 안에서 계산한다. 서버가 없다.

주소: `https://chess.kimseongmo.com`

## 로컬 실행

```bash
npm install
npm run dev
```

`http://localhost:5199`를 연다.

같은 와이파이의 핸드폰으로 열 때는 `npm run phone`을 실행하고, 화면에 나오는 Network 주소를 핸드폰에 입력한다.

## 조작

| 동작 | 결과 |
| --- | --- |
| 내 말 클릭 | 말을 고르고 갈 수 있는 칸을 본다 |
| 칸 클릭 | 그 칸을 고르기만 한다 |
| 칸 더블클릭 | 그 칸으로 둔다 |
| 판 바깥을 끌기 (핸드폰은 두 손가락) | 시점을 돌린다 |

## 결말 미리보기

`npm run dev`로 띄운 상태에서 주소 뒤에 붙인다. 두던 판은 그대로 남는다.

`?ending=victory`, `?ending=defeat`, `?ending=draw`

## 구조

| 파일 | 하는 일 |
| --- | --- |
| `src/main.js` | 대국 진행, 클릭, 버튼, 저장 |
| `src/scene.js` | 3D 판과 말, 시작 화면, 애니메이션, 시점 |
| `src/levels.js` | 상대 실력 1~8단계, 힌트 후보 고르기 |
| `src/engine.js` | 체스 엔진과 주고받기 |
| `public/engine` | Stockfish 19 (GPL-3.0, `Copying.txt`) |

말 모양과 나무 재질은 CC0이다.
