# 받아 온 인물

- `Warrior.fbx`, `Cleric.fbx`, `Rogue.fbx`, `Ranger.fbx` 와 각자의 `*_Texture.png`: RPG Characters (Nov 2020). Quaternius 제작.
  - 받은 곳: https://opengameart.org/content/lowpoly-rpg-characters
  - 라이선스: CC0 1.0 (퍼블릭 도메인). https://creativecommons.org/publicdomain/zero/1.0/
  - 쓰는 것: 생김새와 뼈대. 들어 있는 녹화 동작과 무기는 쓰지 않는다. 자세는 `body.gd`가 매 프레임 풀고, 칼은 `sword.gd`의 것이다.
  - 바꾼 것: 머리가 크고 다리가 짧은 원래 비율을 불러올 때 어른 비율로 다시 잰다 (`body.gd`의 `_reshape`). 파일은 원본 그대로다.
  - 지금 나는 Rogue(후드), 상대는 Cleric(가면). Warrior와 Ranger는 갈아 끼울 수 있게 넣어만 두었다 (`main.gd`의 `look`).
  - 바꾼 것 더: 각진 면을 둥글리고, 손과 팔다리를 가늘게 하고, 빛깔을 어둡게 가라앉힌다. 장난감처럼 보이지 않게.
