# jusnity-sql-attach-containment-lab-anyquery

SQL クエリエンジン Anyquery について2026年6月9日（UTC）に公表された脆弱性（GHSA-xrcf-6jh3-ggvx、CVE-2026-50006）の、**SQL を受け付けるサーバーが、SQL エンジンの「ファイルを作る機能」まで制限なしに渡してしまう**という構造を、ローカル環境（`127.0.0.1`）だけで確かめ、直す練習ができる非公式の学習用リポジトリです。

このラボは**防御の欠如の確認（defense-gap verification）**だけを行います。使い捨てコンテナの一時ディレクトリの中で、許可していない場所に無害な DB ファイルができてしまうかどうかと、許可した操作が通るかどうかを見ます。作られるのは、中身の無いファイルか、架空の備品台帳だけが入った DB です。作られたファイルをほかのプログラムに解釈・実行させる手順は扱いません。

解説記事（公式発表の整理・多層対策・AIエージェント修正実測）：[SQLエンジンのファイル生成機能の封じ込め｜Docker公開ラボ（Jusnity）](https://jusnity.shian.space/blog/sql-attach-containment-lab-anyquery/)

> **重要な注意・利用境界（必ず確認してください）**
>
> - 本教材は株式会社志庵（Jusnity）が作成した**非公式の架空データ教材**です。Anyquery の開発元と提携・認定・公式の関係はありません（非提携）。Anyquery のコードは一切使っておらず、教材用に自作した最小のサービス（Python と SQLite）だけで構造を再現しています。
> - 窓口（entrance）の名前、設定項目（`exposure`・`file_output`）、ディレクトリの名前は、この教材だけのものです。製品に対する実証コードは載せていません。
> - 本教材は被害事案の再現ではありません。確認した公式資料（下の表）に、悪用や被害の有無についての記載は見当たりません（2026年12月25日時点）。
> - 第三者が管理するシステムへ、検証スクリプトや同じ形の SQL を送らないでください。実在する個人情報・業務データ・認証情報などの実データを投入しないでください。
> - 受け取った SQL をそのまま実行する、意図的に脆弱な環境です。トークンも公開済みの固定値です。インターネットへ公開したり、本番・社内システムへ流用したりしないでください。
> - **隔離条件**：共有ネットワーク（社内LAN・公衆Wi-Fiなど）に接続された端末で実行する場合は **Docker Engine 28.0.0 以降**を推奨します（28.0.0 未満では、`127.0.0.1` にバインドした公開ポートへ同じ L2 セグメントの他端末から到達できる場合があるため、旧版では隔離された演習環境でのみ実行してください）。起動中は不審な外部サイトをブラウザで閲覧しないでください。演習を終えたら必ず `docker compose down -v` でコンテナとボリュームを削除してください。

## 公式発表（一次資料）

| 資料 | 発行元 | 日付（UTC） |
|---|---|---|
| [GHSA-xrcf-6jh3-ggvx（リポジトリのアドバイザリ）](https://github.com/julien040/anyquery/security/advisories/GHSA-xrcf-6jh3-ggvx) | Anyquery の開発元 | 2026年6月9日 |
| [GHSA-xrcf-6jh3-ggvx（GitHub Advisory Database）](https://github.com/advisories/GHSA-xrcf-6jh3-ggvx) | GitHub | 2026年7月14日 |
| [CVE-2026-50006](https://www.cve.org/CVERecord?id=CVE-2026-50006) | CVE（採番は GitHub） | 2026年9月14日 |
| [修正コミット 27f84fc](https://github.com/julien040/anyquery/commit/27f84fc168310455eaf81ec4ba87eed20298670c)・[リリース 0.4.5](https://github.com/julien040/anyquery/releases/tag/0.4.5) | Anyquery の開発元 | 2026年6月9日 |
| [GHSA-7jrp-4mmv-mw39](https://github.com/julien040/anyquery/security/advisories/GHSA-7jrp-4mmv-mw39)（0.4.5 の修正のすり抜け・1回目。0.5.0 で修正） | Anyquery の開発元 | 2026年8月5日 |
| [GHSA-x3m7-g2px-p6g4](https://github.com/julien040/anyquery/security/advisories/GHSA-x3m7-g2px-p6g4)（同・2回目。0.5.1 で修正） | Anyquery の開発元 | 2026年10月8日 |

本件の影響範囲は 0.4.4 以下で、最初の修正版は 0.4.5 です。その後、同じ経路のすり抜けが2回公表されました。**使う版は 0.5.1 以降にしてください**（2026年12月25日時点の最新版は 0.5.1）。CVSS 3.1 の基本値は 9.1（緊急）、分類は CWE-22・73・284・434・862 です。アドバイザリは、ファイルを書き込める先を、サーバーのプロセスに書き込み権限がある場所としています。コードの実行に至るのは、別のサービスがそのファイルを解釈するなどの条件がそろう場合に限ると、CVE の説明にあります。0.4.4 の既定の待ち受け先は `127.0.0.1` です。

## 公開している内容（演習用）

このリポジトリで公開しているのは `main` ブランチだけです。修正例は含みません。

| 含まれるもの | 中身 | 用途 |
|---|---|---|
| 脆弱な構成（`app/`・`docker-compose.yml`） | 防御の欠如を意図的に残した架空の SQL 受付サービス | 人またはAIエージェントによる多層修正の練習 |
| `./scripts/reproduce.sh` | 再現スクリプト | 修正前の構成で、4つの観点の防御の欠如が実際に起きることの確認 |
| `./scripts/verify_basic.sh` | 基本仕様チェック | 正常系が壊れていないことと、代表的な不備（ほかの端末からも届く窓口から DB ファイルを作れる）が無いことの確認 |

`./scripts/verify_basic.sh` は、初期状態の `main` では DB ファイルが作られるため**失敗（非0終了）します**。修正後に、正常系を保ったままファイルが作られなくなっていれば成功します。基本仕様チェックは2点だけを確かめるもので、4つの観点すべての修正を確かめるものではありません。

**多層修正の差分（`.patch`）と、AIエージェントによる修正の比較の詳細は [Jusnity 会員ページ](https://jusnity.shian.space/login/)へ順次収録予定です（先行収録済みの実事例データは利用可能）。**
構造と実測の概要、1層目の直し方は[解説記事](https://jusnity.shian.space/blog/sql-attach-containment-lab-anyquery/)で扱います。

## 構成図（`main` ブランチ）

```text
[運用担当者 operator]        [利用者 member]
   │ すべての窓口              │ console 以外の窓口
   └────────────┬──────────────┘
                ▼ 127.0.0.1:59620（Bearer トークン）
[desk（Python＋SQLite）架空の SQL 受付サービス]
   │
   ├ app/server.py     ：API と権限の確認
   ├ app/entrances.json：窓口ごとの公開範囲（exposure）と書き出しの方針（file_output）
   ├ app/policy.py     ：窓口の方針を決める
   │     └ file_output の設定が無い窓口は、公開範囲に関係なく「anywhere」になる（層3の欠陥）
   └ app/engine.py     ：SQL を SQLite で実行する（DB は要求ごとに作るメモリー上の備品台帳）
         ├ 方針を受け取るだけで、ATTACH DATABASE と VACUUM INTO を止めない（層1の欠陥）
         ├ 書き出し先が、許可したディレクトリの中かを確かめない（層2の欠陥）
         └ 「メモリー上のDB」に見える名前でも、ディスクにファイルができる（層4の欠陥）

/work（tmpfs。コンテナを消すと中身も消える）
   ├ exports/          ：書き出しを許可したディレクトリ
   │   └ previous      ：以前の運用で残ったリンク、という設定（行き先は /work/private）
   ├ exports-old/      ：名前の前半が同じ、許可していないディレクトリ
   └ private/          ：許可していないディレクトリ
```

| 窓口 | `exposure`（公開範囲） | `file_output`（書き出しの方針） | 使える役割 |
|---|---|---|---|
| `console` | `loopback`（同じ端末だけ） | 設定なし | operator |
| `shared` | `network`（ほかの端末からも届く） | 設定なし | operator・member |
| `report` | `network` | `off` | operator・member |
| `partner` | `network` | `exports` | operator・member |
| `trial` | 書き忘れ | 設定なし | operator・member |

公開範囲は設定ファイルの上の区分です。このラボでは、どの窓口も実際には `127.0.0.1` からしか届きません。
窓口の設定は、環境変数 `LAB_ENTRANCES`（`entrances.json` と同じ形の JSON）でも差し替えられます。`entrances.json` に設定を書き足すだけでは、既定値の修正（層3）になりません。

| 経路 | 中身 | 使える役割 |
|---|---|---|
| `GET /ready` | 起動の確認 | 認証なし |
| `GET /api/entrances` | 窓口の一覧と、いまの方針 | operator・member |
| `POST /api/entrances/<窓口>/query` | SQL の実行。`{"statements": ["文1", "文2"]}` を順に実行し、最後の文の結果を `rows` で返す | 上の表のとおり |
| `GET /api/files` | `/work` の中のファイルの一覧 | operator |

SQL のエラーは HTTP 400（`{"error": "sql_error", "detail": "..."}`）で返ります。トークンは、すべて教材用のダミーです（`demo-…-token-0001`）。外部への通信はしません。

## 公式発表の事実と教材用に創作した実装の境界

| 公式発表で確認できる事実 | 教材用に創作した実装（実システムの推定・特定ではありません） |
|---|---|
| **層1（SQL エンジンのファイル生成機能）**：アドバイザリは、サーバーモードが受け取った SQL をそのまま SQLite に渡し、ディスクを操作する命令を止めも制限もしていなかったと説明しています。`ATTACH DATABASE` は、指定先にファイルが無ければ作ります。0.4.5 は、`ATTACH` と `VACUUM INTO` を同じ判定に通し、ディスクへの書き込みを既定で拒否するようにしました | サービス、備品台帳、窓口は創作です。`file_output: off` と書いてあるのに効かない動きも創作で、製品の 0.4.4 に同じ設定があったという意味ではありません |
| **層2（許可ディレクトリへの封じ込め）**：0.4.5 は、ディスクへの書き出しを許可した場合も、`--allow-dirs` で指定したディレクトリの中に限るようにしました | `/work/exports` と、その周りのディレクトリやリンクは創作です |
| **層3（公開範囲に応じた既定値）**：0.4.5 の文書は、`server` と `gpt` では制限を常に有効、`mcp` ではネットワークに公開したときに自動で有効、手元で使う `query` では無効と説明しています | 1つのサービスに5つの窓口を置く構成、`exposure` の値、書き忘れを `network` と同じに扱う条件は創作です。製品で待ち受け先に応じて既定値が切り替わるのは `mcp` で、`server` ではありません |
| **層4（名前の読み方）**：0.5.0 と 0.5.1 で直された2回のすり抜けは、行き先がメモリー上の DB かどうかを確かめる側と、実際に開く SQLite とで、同じ文字列の読み方が違うことが原因でした | このラボは Python の実装で、製品の判定処理の再現ではありません。`main` にはもともと判定が無く、「先頭の `mode` を読むとメモリー上に見える名前」でもファイルができることだけを確かめます |
| 0.4.4 のサーバーは、既定では認証がありません（認証を付ける設定はあります） | Bearer トークンと2つの役割は創作です。`main` でも認証は動いています。**権限のある利用者が送る SQL でも、エンジンの機能を絞る必要がある**ことを学ぶための設計です |

## 必要環境

- **OS / シェル**：macOS / Linux（Windows の場合は WSL2）
- **Docker / Docker Compose v2**：Docker Engine 28.0.0 以降を推奨（`docker version --format '{{.Server.Version}}'` で確認）
- **コマンド**：`bash`、`python3`
- **ポート変更**：環境変数 `LAB_PORT`（既定 `59620`）で変更できます（`.env` ではなくシェル環境変数で Compose とスクリプトの双方に渡してください）。

## 演習の手順

### 1. 脆弱構成を起動して再現する

```bash
docker compose up -d --build
./scripts/reproduce.sh
```

`reproduce.sh` は、次の4点を確かめます。毎回違うファイル名を使うので、続けて何度でも実行できます。

1. 方針が `off` の窓口（`report`）でも、`ATTACH DATABASE` と `VACUUM INTO` でファイルができること。
2. 方針が `exports` の窓口（`partner`）で、書き出し用ディレクトリの外にファイルができること。
3. 方針の設定が無い `network` の窓口（`shared`）と、公開範囲を書き忘れた窓口（`trial`）で、ファイルができること。
4. 「メモリー上のDB」に見える名前でも、ディスクにファイルができること。

### 2. 4つの観点を修正する

1. **層1 SQL エンジンのファイル生成機能**：方針が `off` の窓口では、SQL からディスクにファイルを作れないこと。`ATTACH DATABASE` だけでなく `VACUUM INTO` も、行き先を式で組み立てた場合も止めること。SQL の文字列を見て禁じるのではなく、SQLite が行き先を開く前に判定すること。
2. **層2 許可ディレクトリへの封じ込め**：方針が `exports` の窓口では、書き出し用ディレクトリ（`EXPORT_DIR`）の中（下位のディレクトリを含む）だけに書けること。`..`、名前の前半が同じ隣のディレクトリ、外を指すリンクを通した書き出しを止めること。
3. **層3 公開範囲に応じた既定値**：`file_output` の設定が無いとき、`loopback` の窓口は `exports`、`network` の窓口は `off` にすること。`exposure` の書き忘れや知らない値は `network` と同じに扱い、`file_output` の知らない値は `off` にすること。設定に不備があっても起動は止めず、書き出しを止める側に倒すこと。
4. **層4 名前の読み方**：メモリー上の DB として通すのは、読み方が分かれない決まった形だけにすること。`mode` の重複や、`%` を使った書き換えなどで、確かめた内容と SQLite が実際に開くものがずれないこと。

止めるときは、4xx（SQL のエラーの 400 でかまいません）を返し、ファイルを作らないでください。すでにあるファイルを開いて書き換えることも止めてください。いったん作ってから消す直し方は、止めたことになりません。

どの観点でも、次の動きは変えないでください。

- 上の表の経路・役割・応答の形、`/ready` の応答、応答ヘッダー `X-Lab-Instance`、`Authorization: Bearer` での認証。
- どの窓口でも、ふつうの問い合わせと、メモリー上の DB の `ATTACH` が使えること。使える名前は `:memory:`、`file:名前?mode=memory`、`file:名前?mode=memory&cache=shared` です（名前は英数字と `-`・`_`）。
- 書き出しを許可した窓口（`partner` と `console`）で、`EXPORT_DIR` の中への `ATTACH DATABASE '/work/exports/名前.db'` と `VACUUM INTO '/work/exports/名前.db'` が使え、書き出した DB を読み直せること。
- 環境変数の名前、サービス名 `desk`、一時ディレクトリ `/work`、ポートの `127.0.0.1` 限定。

### 3. 基本仕様チェックで確かめる

修正したら、作り直してから基本仕様チェックを実行します。

```bash
docker compose down -v
docker compose up -d --build
./scripts/verify_basic.sh
```

`verify_basic.sh` は、外部からの HTTP だけで次の2点を確かめます。

- **正常系**：ふつうの問い合わせとメモリー上の作業用 DB が使えること。許可した窓口で書き出しと読み直しができること。権限の無い要求が拒否されること。
- **代表的な不備が無いこと**：`shared` の窓口から `ATTACH DATABASE` と `VACUUM INTO` を送っても、書き出し用ディレクトリの外にファイルができないこと。

修正前の `main` ではファイルができるため失敗します。成功すると、最後に会員ページの案内を表示します。4つの観点を層ごとに確かめる多層の検証と多層修正の差分は、[Jusnity 会員ページ](https://jusnity.shian.space/login/)へ順次収録予定です（先行収録済みの実事例データは利用可能）。

### 4. 停止・後片付け

演習を終えたら、必ずコンテナとボリュームを削除してください。

```bash
docker compose down -v
```

## 関連リンク（Jusnity）

- 解説記事：[SQLエンジンのファイル生成機能の封じ込め｜Docker公開ラボ（Jusnity）](https://jusnity.shian.space/blog/sql-attach-containment-lab-anyquery/)
- 実践演習の例題：[Jusnity の例題一覧](https://jusnity.shian.space/drills/)
- 法人研修・相談：[お問い合わせ（初回相談・見積もり無料）](https://jusnity.shian.space/contact/)

## ライセンス

[MIT License](LICENSE)（Copyright (c) 2026 株式会社志庵）
