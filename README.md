# SeoulSpace_obj_Exporter

SketchUp 모델의 `BB`, 구조물 층, RM 구역을 규칙에 맞는 OBJ 파일로 일괄 내보내는 Extension입니다.

## 실행

SketchUp의 **Extensions > SeoulSpace_obj_Exporter** 메뉴 또는 **SeoulSpace OBJ Exporter** 툴바 버튼을 누릅니다.

1. 자동 인식된 Bounding Box, 구조물, RM 층 그룹을 확인합니다.
2. 제외할 후보의 체크를 해제합니다.
3. **Export**를 누르고 저장 폴더를 선택합니다.
4. 항목 단위 진행 화면에서 결과를 확인합니다.

## 인식 규칙

- Bounding Box 루트: `BB`, `BoundingBox`
- 구조물 루트: `모델링`, `Modeling`
- RM 루트: `RM`
- 지상층: `1F`, `01F`, `F01`, `지상 1층`, `지상1층`
- 지하층: `1B`, `01B`, `B01`, `지하 1층`, `지하1층`
- RM 층 이름은 위 이름 뒤의 `RM` 접미사와 공백·밑줄·하이픈을 허용합니다.

루트 그룹의 직속 하위 그룹/컴포넌트를 층 후보로 인식합니다. RM 층의 직속 하위 그룹/컴포넌트를 개별 구역으로 정렬해 `R1`, `R2` 순으로 내보냅니다. 직속 하위 그룹이 없는 RM 층은 해당 층 그룹 전체를 단일 `R1` 구역으로 처리합니다.

## 출력 파일

- Bounding Box: `BB.obj`
- 구조물: `1F.obj`, `2F.obj`, `B1.obj`, `B2.obj`
- RM: `1F_R1.obj`, `1F_R2.obj`, `B1_R1.obj`

같은 층으로 인식된 구조물 후보가 여러 개면 하나의 층 OBJ로 합칩니다. 내보내기에는 SketchUp 내장 OBJ Exporter를 사용하며, 면 삼각분할과 텍스처 출력을 활성화합니다.
