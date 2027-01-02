# public-toy

작은 프로그램을 폴더마다 하나씩 모은 레포. 서로 코드를 나눠 쓰지 않는다.

| 폴더 | 이름 | 무엇 | 기술 | 주소 |
|---|---|---|---|---|
| `roychess` | 로이체스 | AI와 1대1로 계속 두면서 배우는 체스판 | JavaScript, Three.js, Stockfish, Vite | `chess.kimseongmo.com` |
| `bloodborne` | 종 (가제) | 종탑 위의 3인칭 결투 게임 | Godot 4.7, GDScript | 없음 (내려받아 실행) |

실행 방법과 구조는 폴더마다 있는 `README.md`에 적었다.

## 배포

웹으로 여는 것은 Vercel에 있다. 프로젝트 하나가 폴더 하나를 맡고, `main`에 푸시하면 자기 폴더가 바뀐 프로젝트만 다시 배포된다.

| 주소 | 폴더 | Vercel 프로젝트 | 빌드 |
|---|---|---|---|
| `chess.kimseongmo.com` | `roychess` | `roychess` | `vite build` → `dist` |
