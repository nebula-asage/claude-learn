# __PROJECT_NAME__

Node.jsの練習用プロジェクト。パッケージ管理は [pnpm](https://pnpm.io/) を前提とし、pnpm本体もNode.jsランタイムもnpm/nvm/corepackを使わずpnpm公式スタンドアロン導入に一本化する。言語はTypeScriptで、ESLint（flat config, typescript-eslint）・Prettier・Vitestを組み込み済み。

## セットアップ

pnpmが未導入（またはnpm経由の旧導入）の場合は、公式スタンドアロンインストーラで12系に固定して導入する（理由は `.claude/skills/pnpm-project/SKILL.md` を参照）。

```bash
curl -fsSL https://get.pnpm.io/install.sh | env PNPM_VERSION=12 sh -
```

インストール後、新しいシェルを開くかプロファイルを再読込む（`source ~/.bashrc` 等）。

Node.jsランタイムはdistroのパッケージやnvmではなく、pnpm自身の`runtime`機能に導入・管理させる。

```bash
pnpm runtime set node lts -g
```

タスクランナーとして [just](https://just.systems/) を使う（`just --version` で確認。未導入ならGitHub ReleasesのtarballとSHA256SUMSで導入する）。`package.json` の `scripts` はそのまま残っており、`justfile` はその薄いラッパー。

## 実行方法

```bash
just install   # pnpm install
just build     # tsc でビルド（dist へ出力）
just start     # dist/index.js を実行
```

開発中は `just dev`（`tsc --watch`）でビルドを追従させる。`just` を引数なしで実行するとレシピ一覧が確認できる。

## Lint / Format / Test

```bash
just typecheck    # 型チェックのみ（--noEmit）。src と test の両方が対象
just lint          # eslint .（型情報を使った検査を含む）
just lint-fix      # eslint . --fix
just fmt           # prettier --write .
just fmt-check     # prettier --check .
just test          # vitest run
just test-watch    # vitest（watchモード）
just cover         # vitest run --coverage（カバレッジ計測。coverage/ 配下にHTML/JSON/Cloverレポートを生成）
```

ESLint（`eslint.config.js`）は `typescript-eslint` の `recommendedTypeChecked` をベースに、`tsconfig.json` と `tsconfig.test.json` の両方を型情報のソースとして使う。フォーマットはPrettier（`.prettierrc.json`）。新規コードを追加したら `just lint` と `just fmt-check` を通すこと。

`just cover` はvitestの既定カバレッジプロバイダ（`@vitest/coverage-v8`、内部でistanbul形式に変換してレポートする）を使う。`coverage/index.html` をブラウザで開くとファイル別・行/分岐単位の詳細を確認できる。`coverage/` は `.gitignore` 済みでコミット対象外。

`src/**/*.ts` には `eslint-plugin-jsdoc`（`flat/recommended-typescript-error`）も適用しており、exportしたシンボル（クラス・関数・interface・型エイリアス・定数、および interface の各フィールド）にはJSDocが必須。TypeScriptが型情報を持つため `@param`/`@returns` に型注記は書かない。ファイル先頭のモジュールコメントは `@module` ではなく `@packageDocumentation` を使う。

## APIドキュメント生成

```bash
just doc         # TypeDocでソースコードのJSDocコメントからAPIリファレンス(HTML)を docs/api に生成
just doc-check   # HTMLを出さずにドキュメント記述漏れだけ検証する
```

`docs/api/` はコミットせず、必要なときに手元で都度生成する運用にする（`.gitignore` 済み）。

## 依存パッケージの追加

```bash
pnpm add <パッケージ名>
```

`pnpm install` / `pnpm add` を実行すると `pnpm-lock.yaml` が生成・更新される。このファイルはコミットしてバージョンを固定する。

## サプライチェーン攻撃対策

`pnpm-workspace.yaml` に以下を設定している（pnpm 11以降、`.npmrc` はauth/registry設定専用でこれらの設定は読まれない）。

- `ignoreScripts: true`: postinstallなどのライフサイクルスクリプトを実行しない
- `minimumReleaseAge: 10080`: 公開から7日間（10080分）は新しいバージョンのインストールをスキップする
