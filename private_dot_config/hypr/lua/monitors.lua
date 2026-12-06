-- モニター設定コンポーネント
-- 既存の monitors.conf および modes/mode*_monitors.conf (monitor_mode.sh で切替) を
-- そのまま読み込んで hl.monitor() へ変換するブリッジを実装する．

local theme = require("lua.theme")

--- 文字列の前後空白を除去する
---@param s string
---@return string
local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- カンマ区切り文字列を配列へ分割する
---@param line string
---@return string[]
local function split_csv(line)
    local out = {}
    local start_idx = 1
    while true do
        local comma = line:find(",", start_idx, true)
        if not comma then
            table.insert(out, trim(line:sub(start_idx)))
            break
        end
        table.insert(out, trim(line:sub(start_idx, comma - 1)))
        start_idx = comma + 1
    end
    return out
end

--- monitors.conf の 1 行をパースして hl.monitor() へ適用する
---@param raw_line string
local function apply_monitor_line(raw_line)
    -- 行末コメント・空白行を除外
    local line = trim((raw_line:gsub("#.*$", "")))
    if line == "" then
        return
    end

    local rhs = line:match("^monitor%s*=%s*(.+)$")
    if not rhs then
        return
    end

    local parts = split_csv(rhs)
    local output = parts[1] or ""
    local mode = parts[2] or "preferred"

    if mode == "disable" then
        hl.monitor({
            output = output,
            disabled = true,
        })
        return
    end

    local spec = {
        output = output,
        mode = mode,
        position = parts[3] or "auto",
    }

    local scale_raw = parts[4]
    if scale_raw and scale_raw ~= "" then
        spec.scale = tonumber(scale_raw) or scale_raw
    else
        spec.scale = 1
    end

    -- 追加キー/値オプション (transform, vrr, bitdepth, mirror など)
    local idx = 5
    while idx <= #parts do
        local key = parts[idx]
        local val = parts[idx + 1]
        if key == "transform" and val then
            spec.transform = tonumber(val) or 0
            idx = idx + 2
        elseif key == "vrr" and val then
            spec.vrr = tonumber(val) or 0
            idx = idx + 2
        elseif key == "bitdepth" and val then
            spec.bitdepth = tonumber(val) or 8
            idx = idx + 2
        elseif key == "mirror" and val then
            spec.mirror = val
            idx = idx + 2
        else
            idx = idx + 1
        end
    end

    hl.monitor(spec)
end

-- 未知モニター用の安全フォールバック
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = 1,
})

local conf_path = theme.hypr_dir .. "/monitors.conf"
local fh = io.open(conf_path, "r")
if fh then
    for line in fh:lines() do
        apply_monitor_line(line)
    end
    fh:close()
else
    -- monitors.conf 不在時の内蔵画面フォールバック
    hl.monitor({
        output = "eDP-1",
        mode = "preferred",
        position = "0x0",
        scale = 1,
    })
end
