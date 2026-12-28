# claude-token-monitor

Claude Codeのセッショントランスクリプト（`~/.claude/projects/<project>/<session-id>.jsonl`）から、ターン（assistantメッセージ）毎の入力/出力/キャッシュ作成/キャッシュ読み取りトークン数を読み取り、計測・可視化するCLIツール。パッケージ管理・実行は [uv](https://docs.astral.sh/uv/) を前提とする。

## セットアップ

`uv` が未導入の場合は公式インストーラーで導入する。

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh
```

Pythonランタイムはdistroのパッケージではなく `uv` に導入・管理させる。

```bash
uv python install 3.12
```

タスクランナーとして [just](https://just.systems/) を使う（`just --version` で確認。未導入ならGitHub ReleasesのtarballとSHA256SUMSで導入する）。

## 実行方法

対象セッションのJSONLファイルは、既定では `~/.claude/projects/<カレントディレクトリをエンコードした名前>/` 配下で最終更新時刻が最も新しいものを自動選択する（`--file <パス>` で直接パスを指定できる）。カレントディレクトリ以外のプロジェクトを対象にしたい場合は `--project-dir <対象プロジェクトの実ディレクトリパス>` を指定する（`~/.claude/projects/<encoded>/` へのエンコードは自動で行われるので、エンコード後のディレクトリ名を自分で組み立てる必要はない）。

`--session <セッションID>` は `--project-dir` と併用すればそのディレクトリ内から該当ファイルを探すが、**`--project-dir` を省略した場合は `~/.claude/projects/` 配下を横断検索する**。セッションのトランスクリプトファイル自体は開始時のディレクトリに固定されたまま動かないが（`EnterWorktree`等でカレントディレクトリが変わっても同じファイルに追記され続ける）、後から`watch`/`report`コマンドを実行する時点のカレントディレクトリだけで場所を特定しようとすると、worktree作成などで移動した後では元のディレクトリが分からなくなる。`--session`単独指定はこれを避けるための経路で、セッションIDさえ分かればカレントディレクトリに関係なく対象ファイルを見つけられる（同名のセッションIDが複数のプロジェクトディレクトリに存在する場合はエラーになるため、その場合のみ`--project-dir`で絞り込む）。

Claude Codeは1回のAPIレスポンス（thinking/text/tool_useなど複数のcontentブロック）を複数のJSONL行に分けて書き出すことがある。各行は同一の`message.usage`スナップショットを持つことが多いが、`output_tokens`等はcontentブロックが確定するまで値が変わり続け、最後に出現した行で初めて最終値になる場合がある。このツールは`message.id`が同じ行のうち、最初に出現した位置を保ったまま**最後に出現した行**のusageを採用する（[ccusage](https://github.com/ryoppippi/ccusage)も同様にmessage単位で重複除去して集計している）。このため、対象範囲が同じ（同一セッション・同一日など）であればccusageの集計値と一致するはずだが、対象範囲が異なる（このツールは既定で「直近1セッション」のみ、ccusageは「日/月/セッション横断」など集計単位が違う）場合は一致しない点に注意する。

対象セッション中に `Agent` ツールで起動したサブエージェント（`template-verifier`・`workspace-auditor`等）がいる場合、その実行結果は完了後に `<セッションID>/subagents/agent-<hash>.jsonl` として永続化される。このツールは `watch`/`report` どちらもこれを自動的に検出して本体のトークン使用量に合算する（`watch`は起動時に既存分を取り込み、以後もポーリングで新規に完了したサブエージェント分を追いかける）。テーブル・HTMLレポートには「エージェント」列として `main` か、サブエージェントの `agentType`（`meta.json`から読み取る。取得できない場合は `subagent`）が表示される。ccusageも `~/.claude/projects/` 配下を再帰的に走査するため、このサブエージェント分もその集計対象に含まれている。

### セッション一覧表示（sessions）

```bash
just sessions
```

内部では `uv run main.py sessions` を実行し、[ccusage](https://github.com/ryoppippi/ccusage)の`ccusage session`と同様に既定で`~/.claude/projects/`配下を横断して全プロジェクトのセッションを集計し、セッションID・プロジェクト・タイトル・開始/最終更新時刻・ターン数・合計トークン・コストの一覧を表示する（最終更新の新しい順）。`watch --session`/`report --session`に渡す`--session <セッションID>`を、JSONLファイル名から手動で探す代わりにこのコマンドで調べられる。特定のプロジェクトだけに絞りたい場合は`--project-dir <対象プロジェクトの実ディレクトリパス>`を指定する（この場合は全行で同じ値になる「プロジェクト」列は表示されない）。

`--json`（JSON配列）/`--csv`（ヘッダー行付きCSV）のどちらかを付けると、richテーブルの代わりにその形式で標準出力に出す（両者は同時指定不可）。どちらも各行の`session_id`をそのまま`--session`に渡せ、開始/最終更新時刻はテーブル表示のみローカルタイムゾーンに変換し、JSON/CSV出力は機械可読性のためトランスクリプトと同じUTC ISO8601のまま保つ。

### リアルタイム監視（watch）

```bash
just watch
```

内部では `uv run main.py watch` を実行し、対象セッションのJSONLを末尾から監視して、新しいターン（1回のassistant応答）が追記されるたびに直近ターンの一覧と累計をライブテーブルで表示する。Ctrl+Cで終了する。オプション付きで実行したい場合は直接 `uv run main.py watch --help` を参照する（`just`の可変長引数はクォーティングが崩れやすいため、`watch`/`report`レシピはオプションなし実行専用にしている）。

### HTMLレポート生成（report）

```bash
just report
```

内部では `uv run main.py report` を実行し、対象セッションの全ターンから外部ネットワーク接続なしで開けるスタンドアロンHTMLレポート（積み上げ棒グラフ・累計折れ線グラフ・テーブルビュー・ダーク/ライト切替込み）を生成する。出力ファイル名は`--output`省略時、`<日付タイムスタンプ>_<セッションID>[_<セッションタイトル>]_token-usage-report.html`の形式で自動生成される（日付タイムスタンプはセッション内最初のターンの日時、セッションタイトルはJSONL中の`type: ai-title`行の`aiTitle`〈無ければ`type: summary`行の`summary`〉から取得できた場合のみ付与）。オプション付きで実行したい場合は直接 `uv run main.py report --help` を参照する。

`just` を引数なしで実行するとレシピ一覧が確認できる。

## bash-completion

サブコマンド（`watch`/`report`/`sessions`）とオプション（`--file`/`--session`等）を [argcomplete](https://github.com/kislyuk/argcomplete) でTab補完できる。ただし`uv run main.py`のように「`uv run`」を先頭に付ける呼び方は、bashの補完登録がコマンド名の1単語目（この場合`uv`）にしか紐付かないため補完対象にできない。そのため補完を使うには、まず本ツールをコンソールスクリプトとして単体で呼べる形にする必要がある（初回のみ実行）。

```bash
just install-completion
```

内部では `uv tool install --exclude-newer "7 days" --editable .`（`~/.local/bin/claude-token-monitor` を作成。`--editable`なので`main.py`編集後に再インストール不要）と、生成された`claude-token-monitor`コマンド向け補完の`~/.bashrc`への登録（`eval "$(<uv toolのvenv>/bin/register-python-argcomplete claude-token-monitor)"`の追記。既に追記済みなら重複させない）を行う。`register-python-argcomplete`は依存の`argcomplete`と一緒にuv tool専用のvenvへ入る一方でPATHには載らないため、`uv tool dir`から解決した絶対パスで登録する（PATH上の名前で呼ぶと、システムに`python3-argcomplete`が無い環境で`sudo apt install python3-argcomplete`を促される）。以前のバージョンが追記したPATH依存の行は再実行時に自動で置き換わる。登録後は `source ~/.bashrc` するか、シェルを開き直せば補完が効くようになる。

以後は`claude-token-monitor watch`/`claude-token-monitor report`のようにコンソールスクリプト経由で実行すればTab補完が効く（`just watch`/`just report`や`uv run main.py ...`は従来どおり補完なしで使える。どちらの呼び方でも動作は同じ）。

`register-python-argcomplete`が生成するのは自己完結したbash関数定義であり、システムの`bash-completion`パッケージ（`apt-get install bash-completion`等）や`python3-argcomplete`は不要。このホスト環境（WSL2）は`sudo`がパスワード必須で非対話導入ができない制約があるため、この「システムパッケージ不要」という性質は都合が良い。

## 依存パッケージの追加

```bash
uv add <パッケージ名>
```

`uv add` / `uv sync` を実行すると `uv.lock` が生成・更新される。このファイルはコミットしてバージョンを固定する。

## Lint / Format

開発用依存として `ruff` を導入済み。lint・フォーマット（`ruff format`）どちらもruffに一本化している。

```bash
just fmt         # uv run ruff format .
just fmt-check   # uv run ruff format --check .（適用はしない）
just lint        # uv run ruff check .
```

`ruff` の設定は `pyproject.toml` の `[tool.ruff.lint]` にまとめている（`flake8` と違って別ファイルが不要）。

## テスト / カバレッジ

開発用依存として `pytest`（テストランナー）・`pytest-cov`（カバレッジ計測）を導入済み。テストは `tests/` 配下に `test_*.py` として置く。

```bash
just test         # テストのみ実行
just cover         # カバレッジ付きで実行（terminalに未カバー行を表示）
just cover-html    # カバレッジのHTMLレポートを生成（htmlcov/index.html）
just cover-lcov    # カバレッジのlcovレポートを生成（Coverage Gutters拡張向け）
```

カバレッジの対象・除外は `pyproject.toml` の `[tool.coverage.run]` で設定している（`.venv/`・`tests/` は対象外）。`htmlcov/`・`.coverage`・`.pytest_cache/` はいずれもテスト実行のたびに再生成される成果物なので `.gitignore` 済み。

## ドキュメンテーションコメント / APIドキュメント生成

公開関数・モジュールへのdocstring記述は `ruff` の `D`（pydocstyle由来）ルールにより強制される。docstringが無い、あるいは1行目がおかしい場合は `D1xx`/`D2xx` 等のエラーで検出される。

さらに、docstringの `Args:` に書いた引数名が実際の関数シグネチャと一致しているかは `ruff` の `DOC`（pydoclint由来）ルールにより検証される。引数名の誤記や過不足があると `undocumented-param`（引数の記述漏れ）や `docstring-extraneous-parameter`（シグネチャに無い引数の記述）のエラーで検出される（型注釈の一致までは要求しない）。

```bash
just lint
```

docstringは [Google スタイル](https://google.github.io/styleguide/pyguide.html#38-comments-and-docstrings)（`Args:`/`Returns:` セクション）で書く。英語の文章作法を前提にした `D400`（ピリオド終端）・`D401`（命令形）・`D415` は日本語のdocstringには馴染まないため `pyproject.toml` の `[tool.ruff.lint]` で無視している。`tests/` 配下のテスト関数はpytestの慣習としてdocstring不要のため、`per-file-ignores` で `D`・`DOC` どちらも除外している。

APIドキュメントはdocstringから `pdoc` でHTML生成する。

```bash
just doc
```

`apidocs/index.html` を開くと、docstringから生成されたAPIリファレンス（Google スタイルの `Args:`/`Returns:` セクション込み）が確認できる。テストのたびに再生成される成果物なので `apidocs/` は `.gitignore` 済み。

## 依存の脆弱性検査

[pip-audit](https://pypi.org/project/pip-audit/) で依存パッケージをPyPA Advisory Database/OSVの脆弱性DBと照合する。

```bash
just audit
```

`pip-audit` はプロジェクトの依存（`uv add --dev`）には加えていない。`pip-audit` 自身が持つ依存（`requests`等）がプロジェクト本体の依存解決に巻き込まれてバージョン競合を起こしうるため、`uvx pip-audit`（隔離された使い捨て環境での実行）に、ロック済み依存を一時的に書き出したファイルを渡す形で検査する。`--disable-pip --no-deps` は、`pip-audit` が内部で `pip` を起動して公開直後の `pip` などを取得するのを防ぐためのもの。プロジェクトの `.venv` には一切触れない。ネットワークアクセス（PyPI JSON APIへの問い合わせ）が必要。

## サプライチェーン攻撃対策

`pyproject.toml` の `[tool.uv]` で `exclude-newer = "7 days"` を設定している。公開から7日未満のパッケージバージョンは解決対象から除外され、悪意あるバージョンが検知・撤回される猶予を確保する。

`uvx` と `uv tool install` は `pyproject.toml` のこの設定を読まないため、`justfile` 側で `--exclude-newer "7 days"` を付けている。

これは「まだ誰も気づいていない攻撃を待ち時間でやり過ごす」対策であり、「既に報告済みの脆弱性と照合する」上記の `pip-audit` とは目的が異なる。片方がもう片方の代替にはならないため両方を入れている。
