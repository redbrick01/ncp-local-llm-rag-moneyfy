# NCP 기반 로컬 LLM·RAG 금융 뉴스 인사이트 생성 시스템: Moneyfy

## 프로젝트 개요

Moneyfy는 사용자가 관심 종목을 입력하면 관련 금융 뉴스를 수집하고, 로컬 LLM과 RAG 파이프라인을 활용해 종목별 인사이트를 생성하는 금융 뉴스 분석 시스템입니다. Flutter 앱은 사용자의 종목 조회와 인사이트 확인을 담당하고, FastAPI 서버는 클라이언트 요청을 처리하며, Worker 서버는 뉴스 수집·요약·임베딩·수익률 계산·RAG 인사이트 생성을 주기적으로 수행합니다.

본 프로젝트는 NCP 인프라 위에서 API 서버, Worker 서버, Cloud DB for PostgreSQL을 분리해 구성합니다. LLM 추론은 외부 LLM API에 전적으로 의존하지 않고 Worker 서버의 로컬 Ollama 모델을 사용하며, PostgreSQL의 pgvector 기반 임베딩 검색을 통해 유사 과거 뉴스와 최신 뉴스를 함께 분석합니다.

## 시스템 설명

Moneyfy의 핵심 흐름은 `Flutter App -> FastAPI Server -> PostgreSQL`로 이어지는 실시간 조회 흐름과, `Finnhub API -> Worker + LLM/RAG Server -> PostgreSQL`로 이어지는 백그라운드 분석 흐름으로 나뉩니다.

- Flutter 앱은 종목 등록, 인사이트 조회, 뉴스 요약 조회, 음성 인사이트 재생 기능을 제공합니다.
- FastAPI 서버는 클라이언트 요청을 받아 PostgreSQL에 저장된 최신 인사이트와 뉴스 요약을 반환합니다.
- Worker 서버는 Finnhub 뉴스 수집, LLM 뉴스 요약, 임베딩 생성, 수익률 계산, RAG 기반 인사이트 생성을 cron 작업으로 수행합니다.
- Cloud DB for PostgreSQL은 원본 뉴스, 요약 뉴스, 임베딩 벡터, 종목별 최종 인사이트를 저장합니다.
- Clova Voice는 생성된 인사이트와 뉴스 요약을 음성으로 변환하는 데 사용됩니다.

## 주요 기술

- Frontend: Flutter
- Backend API: FastAPI, Uvicorn
- Background Worker: Python cron jobs
- LLM: Ollama `qwen2.5:3b`
- Embedding: `intfloat/multilingual-e5-small`
- Database: NCP Cloud DB for PostgreSQL + pgvector
- External APIs: Finnhub, yfinance, NAVER Cloud CLOVA Voice

## 문서

- 서버 구성: [app/README.md](app/README.md)
- API 서버 설정: [ops/api-server-setup.md](ops/api-server-setup.md)
- Worker cron 설정: [ops/api-server-cron.md](ops/api-server-cron.md)
- PostgreSQL 스키마: [secrets/ncp-postgres.md](secrets/ncp-postgres.md)
- 아키텍처 이미지: [docs/architecture.png](docs/architecture.png)

## Git 업로드 주의사항

실제 DB 비밀번호, API 키, 토큰, 외부 서비스 인증 정보는 커밋하지 않습니다. 로컬 비밀값은 `secrets/*.env`에 저장하며, 해당 파일은 `.gitignore`로 제외됩니다.
