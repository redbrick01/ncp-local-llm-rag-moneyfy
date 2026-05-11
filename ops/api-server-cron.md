# Worker 서버 Cron 설정

Worker 서버는 뉴스 수집, 요약, 임베딩, 수익률 계산, RAG 인사이트 생성 작업을 백그라운드로 실행합니다.

- 내부 IP: `10.0.10.6`
- 프로젝트 경로: `/root/moneyfy-api`
- Python 인터프리터: `/root/venv/bin/python`

## 환경변수

실제 값은 Worker 서버에만 설정합니다. 실제 비밀값은 커밋하지 않습니다.

```bash
export DB_HOST="10.0.40.6"
export DB_PORT="5432"
export DB_NAME="{데이터베이스 이름}"
export DB_USER="{데이터베이스 사용자}"
export DB_PASSWORD="{데이터베이스 비밀번호}"
export DB_SSLMODE="require"
export FINNHUB_API_KEY="{Finnhub API 키}"
```

## Cron 작업

```cron
*/30 * * * * cd /root/moneyfy-api && flock -n /tmp/finnhub_service.lock /root/venv/bin/python finnhub_service.py >> logs/finnhub.log 2>&1

*/5 * * * * cd /root/moneyfy-api && flock -n /tmp/llm_service.lock /root/venv/bin/python llm_service.py >> logs/llm.log 2>&1

*/15 * * * * cd /root/moneyfy-api && flock -n /tmp/embedding_service.lock /root/venv/bin/python embedding_service.py >> logs/embedding.log 2>&1

0 7 * * * cd /root/moneyfy-api && flock -n /tmp/return_service.lock /root/venv/bin/python return_service.py >> logs/returns.log 2>&1

0 * * * * cd /root/moneyfy-api && flock -n /tmp/rag_service.lock /root/venv/bin/python rag_service.py >> logs/rag.log 2>&1
```

## 작업 설명

- `finnhub_service.py`: 30분마다 실행하며 `logs/finnhub.log`에 로그를 남깁니다.
- `llm_service.py`: 5분마다 실행하며 `logs/llm.log`에 로그를 남깁니다.
- `embedding_service.py`: 15분마다 실행하며 `logs/embedding.log`에 로그를 남깁니다.
- `return_service.py`: 매일 07:00에 실행하며 `logs/returns.log`에 로그를 남깁니다.
- `rag_service.py`: 매시간 실행하며 `logs/rag.log`에 로그를 남깁니다.

## Lock 파일

각 작업은 `flock -n`을 사용해 이전 실행이 끝나지 않았으면 새 실행을 건너뜁니다.

- `/tmp/finnhub_service.lock`
- `/tmp/llm_service.lock`
- `/tmp/embedding_service.lock`
- `/tmp/return_service.lock`
- `/tmp/rag_service.lock`
