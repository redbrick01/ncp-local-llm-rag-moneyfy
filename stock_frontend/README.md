# NCP 기반 로컬 LLM·RAG 금융 뉴스 인사이트 생성 시스템: Moneyfy

## 프로젝트 개요

Moneyfy Flutter 앱은 사용자가 관심 종목을 입력하고, 서버에서 생성한 금융 뉴스 요약과 RAG 기반 종목 인사이트를 확인하는 클라이언트 애플리케이션입니다. 서버는 NCP 기반 FastAPI API 서버와 Worker 서버로 구성되며, 로컬 LLM과 PostgreSQL/pgvector를 활용해 인사이트를 생성합니다.

## 앱 기능

- 종목 코드 및 회사명 등록
- 종목별 최신 인사이트 조회
- 관련 뉴스 요약 목록 조회
- 인사이트와 뉴스 요약 기반 음성 재생
- 최근 조회 종목 빠른 선택

## 서버 연동

앱은 기본적으로 아래 API 서버에 연결합니다.

```text
http://101.79.8.35:8000
```

빌드 시 `API_BASE_URL` 값을 주입하면 다른 서버 주소로 변경할 수 있습니다.

```bash
flutter run --dart-define=API_BASE_URL=http://{server-host}:8000
```

## 주요 API

- `POST /symbols`
- `GET /insights/{symbol}`
- `GET /summaries/{symbol}`
- `POST /voice/insight`

## 개발 참고

```bash
flutter pub get
flutter run
```

실제 서버 주소, 내부 IP, 인증 정보는 공개 저장소에 올리기 전에 노출 범위를 확인해야 합니다.
