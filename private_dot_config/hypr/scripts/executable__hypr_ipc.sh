#!/usr/bin/env bash
# Hyprland IPC 互換ヘルパー (Lua モード / Legacy hyprlang モード両対応)
#
# Hyprland 0.56+ の Lua 設定 (hyprland.lua) では hyprctl keyword が使えず，
# hyprctl eval / Lua 式による hyprctl dispatch を使う必要がある．
# このヘルパーは現在の設定プロバイダを自動判定して適切な IPC コマンドを実行する．

# Lua シングルクォート文字列向けに安全にエスケープする
_hypr_lua_escape() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\'/\\\'}"
    printf '%s' "$s"
}

# 現在稼働中の Hyprland が Lua 設定プロバイダなら 0，legacy なら 1 を返す
hypr_is_lua() {
    local out
    out="$(hyprctl eval 'local _ = 1' 2>/dev/null || true)"
    [[ "$out" == "ok" ]]
}

# モニターを無効化する
hypr_monitor_disable() {
    local mon="$1"
    if hypr_is_lua; then
        local m
        m="$(_hypr_lua_escape "$mon")"
        hyprctl eval "hl.monitor({ output = '${m}', disabled = true })" >/dev/null
    else
        hyprctl keyword monitor "${mon}, disable" >/dev/null
    fi
}

# モニターを有効化する
hypr_monitor_enable() {
    local mon="$1"
    local mode="${2:-preferred}"
    local pos="${3:-auto}"
    local scale="${4:-1}"
    if hypr_is_lua; then
        local m md p
        m="$(_hypr_lua_escape "$mon")"
        md="$(_hypr_lua_escape "$mode")"
        p="$(_hypr_lua_escape "$pos")"
        hyprctl eval "hl.monitor({ output = '${m}', mode = '${md}', position = '${p}', scale = ${scale}, disabled = false })" >/dev/null
    else
        hyprctl keyword monitor "${mon},${mode},${pos},${scale}" >/dev/null
    fi
}

# DPMS を制御する ($1: on|off, $2: モニター名省略可)
hypr_dpms() {
    local action="$1"
    local mon="${2:-}"
    if hypr_is_lua; then
        local a
        a="$(_hypr_lua_escape "$action")"
        if [[ -n "$mon" ]]; then
            local m
            m="$(_hypr_lua_escape "$mon")"
            hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = '${a}', monitor = '${m}' }))" >/dev/null
        else
            hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = '${a}' }))" >/dev/null
        fi
    else
        if [[ -n "$mon" ]]; then
            hyprctl dispatch dpms "$action" "$mon" >/dev/null
        else
            hyprctl dispatch dpms "$action" >/dev/null
        fi
    fi
}

# ワークスペースを指定モニターへ移動する ($1: workspace セレクタ, $2: monitor 名)
hypr_move_ws_to_mon() {
    local ws="$1"
    local mon="$2"
    if hypr_is_lua; then
        local w m
        w="$(_hypr_lua_escape "$ws")"
        m="$(_hypr_lua_escape "$mon")"
        hyprctl eval "hl.dispatch(hl.dsp.workspace.move({ workspace = '${w}', monitor = '${m}' }))" >/dev/null
    else
        hyprctl dispatch moveworkspacetomonitor "${ws} ${mon}" >/dev/null
    fi
}

# ワークスペースへフォーカスする ($1: workspace セレクタ)
hypr_focus_ws() {
    local ws="$1"
    if hypr_is_lua; then
        local w
        w="$(_hypr_lua_escape "$ws")"
        hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = '${w}' }))" >/dev/null
    else
        hyprctl dispatch workspace "$ws" >/dev/null
    fi
}

# ウィンドウへフォーカスする ($1: window セレクタ 例: address:0x...)
hypr_focus_win() {
    local win="$1"
    if hypr_is_lua; then
        local w
        w="$(_hypr_lua_escape "$win")"
        hyprctl eval "hl.dispatch(hl.dsp.focus({ window = '${w}' }))" >/dev/null
    else
        hyprctl dispatch focuswindow "$win" >/dev/null
    fi
}

# 指定ウィンドウへショートカットキーを送出する ($1: mods, $2: key, $3: window セレクタ)
hypr_send_shortcut() {
    local mods="$1"
    local key="$2"
    local win="$3"
    if hypr_is_lua; then
        local mo k w
        mo="$(_hypr_lua_escape "$mods")"
        k="$(_hypr_lua_escape "$key")"
        w="$(_hypr_lua_escape "$win")"
        hyprctl eval "hl.dispatch(hl.dsp.send_shortcut({ mods = '${mo}', key = '${k}', window = '${w}' }))" >/dev/null
    else
        hyprctl dispatch sendshortcut "${mods}, ${key}, ${win}" >/dev/null
    fi
}

# カーソルズーム倍率を設定する
hypr_set_zoom() {
    local factor="$1"
    if hypr_is_lua; then
        hyprctl eval "hl.config({ cursor = { zoom_factor = ${factor} } })" >/dev/null
    else
        hyprctl keyword cursor:zoom_factor "$factor" >/dev/null
    fi
}

# ワークスペースのモニター割当ルールを動的に適用する
hypr_workspace_rule() {
    local ws="$1"
    local mon="$2"
    local is_default="${3:-false}"
    if hypr_is_lua; then
        local w m
        w="$(_hypr_lua_escape "$ws")"
        m="$(_hypr_lua_escape "$mon")"
        if [[ "$is_default" == "true" ]]; then
            hyprctl eval "hl.workspace_rule({ workspace = '${w}', monitor = '${m}', default = true })" >/dev/null
        else
            hyprctl eval "hl.workspace_rule({ workspace = '${w}', monitor = '${m}' })" >/dev/null
        fi
    else
        if [[ "$is_default" == "true" ]]; then
            hyprctl keyword workspace "${ws}, monitor:${mon}, default:true" >/dev/null
        else
            hyprctl keyword workspace "${ws}, monitor:${mon}" >/dev/null
        fi
    fi
}

# 蓋スイッチのバインドを lid.sh に設定する
hypr_bind_lid() {
    local lid_script="$1"
    if hypr_is_lua; then
        local sc
        sc="$(_hypr_lua_escape "$lid_script")"
        hyprctl eval "hl.bind('switch:on:Lid Switch', hl.dsp.exec_cmd('${sc}'), { locked = true }); hl.bind('switch:off:Lid Switch', hl.dsp.exec_cmd('${sc}'), { locked = true })" >/dev/null
    else
        hyprctl keyword "bindl=,switch:on:Lid Switch, exec, ${lid_script}" >/dev/null
        hyprctl keyword "bindl=,switch:off:Lid Switch, exec, ${lid_script}" >/dev/null
    fi
}

# 蓋スイッチのバインドを解除する (モード 2 クラムシェル用)
hypr_unbind_lid() {
    if hypr_is_lua; then
        hyprctl eval "hl.unbind('switch:on:Lid Switch'); hl.unbind('switch:off:Lid Switch')" >/dev/null
    else
        hyprctl keyword unbind "SWITCH,,Lid Switch" >/dev/null
    fi
}
