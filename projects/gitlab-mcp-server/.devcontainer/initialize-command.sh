#!/usr/bin/env bash
# devcontainer.json の initializeCommand から、コンテナのビルド・起動前にホスト側で実行する
set -euo pipefail

# bindマウント元が無ければ、空のディレクトリ・ファイルを作る。
# Docker側に作らせるとroot所有になったり、ファイルのはずがディレクトリになったりするため、ここで用意する
umask 077
mkdir -p "$HOME/.claude"
if [ ! -e "$HOME/.claude.json" ]; then
    # 0バイトだとJSONとして読めないため、空のオブジェクトを書く
    echo '{}' >"$HOME/.claude.json"
fi
if [ ! -f "$HOME/.claude.json" ]; then
    echo "$HOME/.claude.json がファイルではありません。中身を確認して削除してください" >&2
    exit 1
fi

# ホストのユーザー名・UID・GIDを、compose.yaml が参照する .env に書き出す。
# 既にあるキーは書き換えないので、手で変更した値は残る（取り直すには .env を削除する）
env_file="$(dirname "${BASH_SOURCE[0]}")/.env"
touch "$env_file"
# 末尾に改行が無いファイルへ追記すると、前の行と連結してしまうので補う
if [ -n "$(tail -c 1 "$env_file")" ]; then
    echo >>"$env_file"
fi

add_env() {
    if ! grep -q "^$1=" "$env_file"; then
        echo "$1=$2" >>"$env_file"
    fi
}
add_env DEVCONTAINER_USERNAME "$(id -un)"
add_env DEVCONTAINER_UID "$(id -u)"
add_env DEVCONTAINER_GID "$(id -g)"
