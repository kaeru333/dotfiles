-- ワークスペース割当コンポーネント
-- 既存の workspaces.conf (monitor_mode.sh / modes/ で切替) を読み取り hl.workspace_rule() へ変換する．

local theme = require("lua.theme")

--- 文字列の前後空白を除去する
---@param s string
---@return string
local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

--- workspaces.conf の 1 行をパースして hl.workspace_rule() へ適用する
---@param raw_line string
local function apply_workspace_line(raw_line)
    local line = trim((raw_line:gsub("#.*$", "")))
    if line == "" then
        return
    end

    local rhs = line:match("^workspace%s*=%s*(.+)$")
    if not rhs then
        return
    end

    local parts = {}
    for token in rhs:gmatch("[^,]+") do
        table.insert(parts, trim(token))
    end

    local ws_name = parts[1]
    if not ws_name or ws_name == "" then
        return
    end

    local spec = {
        workspace = ws_name,
    }

    for i = 2, #parts do
        local key, val = parts[i]:match("^([^:]+):(.*)$")
        if key and val then
            key = trim(key)
            val = trim(val)
            if key == "monitor" then
                spec.monitor = val
            elseif key == "default" then
                spec.default = (val == "true")
            elseif key == "persistent" then
                spec.persistent = (val == "true")
            elseif key == "layout" then
                spec.layout = val
            elseif key == "gapsin" or key == "gaps_in" then
                spec.gaps_in = tonumber(val)
            elseif key == "gapsout" or key == "gaps_out" then
                spec.gaps_out = tonumber(val)
            end
        end
    end

    hl.workspace_rule(spec)
end

local conf_path = theme.hypr_dir .. "/workspaces.conf"
local fh = io.open(conf_path, "r")
if fh then
    for line in fh:lines() do
        apply_workspace_line(line)
    end
    fh:close()
end
