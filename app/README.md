# NCP 기반 로컬 LLM·RAG 금융 뉴스 인사이트 생성 시스템: Moneyfy

## 프로젝트 개요

Moneyfy는 관심 종목의 금융 뉴스를 수집하고, 로컬 LLM과 RAG 파이프라인을 활용해 종목별 투자 참고 인사이트를 생성하는 시스템입니다. Flutter 앱은 사용자의 종목 조회와 인사이트 확인을 담당하고, 서버는 실시간 API 처리와 백그라운드 분석 작업을 분리해 운영합니다.

NCP 환경에서는 API 서버, Worker 서버, Cloud DB for PostgreSQL을 분리해 구성합니다. API 서버는 가벼운 HTTP 요청만 처리하고, Worker 서버는 뉴스 수집·요약·임베딩·수익률 계산·RAG 인사이트 생성을 주기적으로 수행합니다.

## 시스템 설명

시스템은 두 가지 흐름으로 동작합니다.

- 조회 흐름: `Flutter App -> FastAPI Server -> PostgreSQL`
- 분석 흐름: `Finnhub API -> Worker + LLM/RAG Server -> PostgreSQL`

FastAPI 서버는 클라이언트가 요청한 종목의 최신 인사이트와 뉴스 요약을 반환합니다. Worker 서버는 Finnhub에서 수집한 뉴스를 로컬 Ollama 모델로 요약하고, 임베딩 벡터와 과거 유사 뉴스를 활용해 RAG 기반 종목 인사이트를 생성합니다.

## 서버 역할

### API 서버

Flutter 클라이언트 요청을 받고 FastAPI 엔드포인트를 제공합니다.

- 공개 API: `http://101.79.8.35:8000`
- 내부 IP: `10.0.50.6`
- 런타임: FastAPI + Uvicorn
- 필요 파일: `main.py`, `database.py`

수동 실행:

```bash
cd /root/moneyfy-api
/root/venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000
```

### Worker 서버

뉴스 수집, 요약, 임베딩, 수익률 계산, RAG 기반 인사이트 생성을 백그라운드 작업으로 실행합니다.

- 내부 IP: `10.0.10.6`
- 런타임: Python cron jobs + Ollama
- Ollama 모델: `qwen2.5:3b`
- 필요 파일: `finnhub_service.py`, `llm_service.py`, `embedding_service.py`, `return_service.py`, `rag_service.py`, `database.py`

Worker 작업 목록:

- Finnhub 뉴스 수집 후 `raw_news`에 저장
- 원문 뉴스를 요약해 `news_summaries`에 저장
- 요약문 임베딩 생성
- 1D, 3D, 5D 수익률 계산
- RAG 기반 종목별 인사이트를 `stock_insights`에 저장

## 필수 환경변수

실제 비밀값은 커밋하지 않습니다. 로컬 값은 git에서 제외되는 `.env` 파일이나 서버 환경변수로 관리합니다.

```bash
export DB_HOST="10.0.40.6"
export DB_PORT="5432"
export DB_NAME="{데이터베이스 이름}"
export DB_USER="{데이터베이스 사용자}"
export DB_PASSWORD="{데이터베이스 비밀번호}"
export DB_SSLMODE="require"
export FINNHUB_API_KEY="{Finnhub API 키}"
export CLOVA_VOICE_CLIENT_ID="{NCP 애플리케이션 client id}"
export CLOVA_VOICE_CLIENT_SECRET="{NCP 애플리케이션 client secret}"
export CLOVA_VOICE_SPEAKER="nara"
```

## Git 업로드 주의사항

- `secrets/*.env` 파일은 git에서 제외됩니다.
- 실제 DB 비밀번호, API 키, 토큰, 로컬 캐시 파일은 커밋하지 않습니다.
- 내부 IP와 공개 API 주소는 배포 편의를 위해 문서화되어 있습니다. 공개 저장소에 올릴 경우 네트워크 구조 노출이 부담된다면 예시값으로 바꾸는 것이 안전합니다.
