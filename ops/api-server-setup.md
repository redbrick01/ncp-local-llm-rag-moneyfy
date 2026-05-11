# API 서버 설정

API 서버는 FastAPI 엔드포인트만 제공하며, 공용 PostgreSQL 데이터베이스에 연결합니다.

- 공개 API: `http://101.79.8.35:8000`
- 내부 IP: `10.0.50.6`
- 데이터베이스 호스트: `10.0.40.6:5432`

API 서버에는 Ollama, cron 작업, Finnhub Worker, 임베딩 모델 Worker, yfinance 수익률 Worker가 필요하지 않습니다.

## 필요 파일

API 서버의 `/root/moneyfy-api` 경로에 아래 파일을 배치합니다.

- `main.py`
- `database.py`

## Python 설정

```bash
apt update
apt install -y python3 python3-pip python3-venv

python3 -m venv /root/venv
source /root/venv/bin/activate

pip install fastapi uvicorn psycopg2-binary pydantic
```

## 환경변수

실제 값은 서버에만 설정합니다. 실제 비밀값은 커밋하지 않습니다.

```bash
export DB_HOST="10.0.40.6"
export DB_PORT="5432"
export DB_NAME="{데이터베이스 이름}"
export DB_USER="{데이터베이스 사용자}"
export DB_PASSWORD="{데이터베이스 비밀번호}"
export DB_SSLMODE="prefer"
export DB_POOL_MIN="1"
export DB_POOL_MAX="10"
export CLOVA_VOICE_CLIENT_ID="{NCP 애플리케이션 client id}"
export CLOVA_VOICE_CLIENT_SECRET="{NCP 애플리케이션 client secret}"
export CLOVA_VOICE_SPEAKER="nara"
```

`DB_SSLMODE`는 PostgreSQL 서버 설정에 맞춥니다. NCP 내부망 DB에서 `psql` 기본 접속과 같은 동작을 원하면 `prefer`를 사용합니다. `require`는 DB 서버가 SSL을 지원하지 않으면 API 서버 시작 시 실패하고, `disable`은 non-SSL 접속만 시도하므로 `pg_hba.conf` 정책에 따라 막힐 수 있습니다.

systemd로 실행하는 경우 `moneyfy-api` 서비스에도 동일한 값을 추가합니다.

```ini
[Service]
Environment="DB_HOST=10.0.40.6"
Environment="DB_PORT=5432"
Environment="DB_NAME={데이터베이스 이름}"
Environment="DB_USER={데이터베이스 사용자}"
Environment="DB_PASSWORD={데이터베이스 비밀번호}"
Environment="DB_SSLMODE=prefer"
Environment="DB_POOL_MIN=1"
Environment="DB_POOL_MAX=10"
Environment="CLOVA_VOICE_CLIENT_ID={NCP 애플리케이션 client id}"
Environment="CLOVA_VOICE_CLIENT_SECRET={NCP 애플리케이션 client secret}"
Environment="CLOVA_VOICE_SPEAKER=nara"
```

`systemctl edit moneyfy-api`를 사용할 때는 `### Edits below this comment will be discarded` 위쪽에만 내용을 입력합니다. 아래에 보이는 원본 서비스 파일은 참고용 주석이며 수정해도 저장되지 않습니다.

설정 후 서비스를 재시작합니다.

```bash
systemctl daemon-reload
systemctl reset-failed moneyfy-api
systemctl restart moneyfy-api
systemctl status moneyfy-api
```

적용된 환경변수는 아래 명령으로 확인합니다.

```bash
systemctl show moneyfy-api -p Environment
systemctl cat moneyfy-api
```

## DB 연결 테스트

```bash
cd /root/moneyfy-api
/root/venv/bin/python database.py
```

정상 출력:

```text
DB pool connected
```

서버 실행이 멈춘 것처럼 보이면 DB 네트워크 연결을 먼저 확인합니다.

```bash
nc -vz 10.0.40.6 5432
psql "host=10.0.40.6 port=5432 dbname={데이터베이스 이름} user={데이터베이스 사용자} sslmode=prefer"
```

API 서버 IP가 DB에서 허용되지 않으면 다음과 같은 에러가 발생합니다.

```text
no pg_hba.conf entry for host "10.0.50.6"
```

이 경우 DB 서버 또는 NCP DB 접속 정책에서 API 서버 내부 IP `10.0.50.6`을 허용해야 합니다.

## 로그 확인

서비스 로그:

```bash
journalctl -u moneyfy-api -n 100 --no-pager
journalctl -u moneyfy-api -f
```

500 응답이 발생하면 `Unhandled error while handling ...` 뒤에 traceback이 출력됩니다. `connection already closed`가 보이면 오래된 DB 연결을 재사용하던 문제이며, 현재 API 서버는 요청마다 커넥션 풀에서 연결을 빌려 쓰도록 구성되어 있습니다.

로컬 API 테스트:

```bash
curl -i -X POST http://127.0.0.1:8000/symbols \
  -H "Content-Type: application/json" \
  -d '{"symbol":"AAPL"}'
```

## API 수동 실행

```bash
cd /root/moneyfy-api
/root/venv/bin/uvicorn main:app --host 0.0.0.0 --port 8000
```

## 엔드포인트

- `POST /symbols`
- `GET /insights/{symbol}`
- `GET /summaries/{symbol}`
- `POST /voice/insight`
