VERSION = "1.0.0"

local micro = import("micro")
local buffer = import("micro/buffer")
local config = import("micro/config")
local shell = import("micro/shell")
local pending = {}

local function finish(output, args)
    local buf, path, id, manual = args[1], args[2], args[3], args[4]
    if pending[path] ~= id then return end
    pending[path] = nil
    if buf.AbsPath ~= path or buf:Modified() then return end

    local count = 0
    local complete = false
    for line in output:gmatch("[^\r\n]+") do
        local kind, row, col, stop, text = line:match("^([EW]) (%d+) (%d+) (%d+) (.+)$")
        if kind then
            local y = tonumber(row)
            local style = kind == "E" and buffer.MTError or buffer.MTWarning
            local first = buffer.Loc(tonumber(col), y)
            local last = buffer.Loc(tonumber(stop), y)
            buf:AddMessage(buffer.NewMessage("jscheck", text, first, last, style))
            count = count + 1
        elseif line == "done" then
            complete = true
        elseif line:sub(1, 2) == "! " then
            micro.InfoBar():Error(line:sub(3))
            return
        end
    end
    if not complete then
        micro.InfoBar():Error("jscheck: check Node.js and the path to check.cjs")
    elseif manual then
        micro.InfoBar():Message("jscheck: " .. count .. " diagnostics")
    end
end

local serial = 0
local function check(bp, mode)
    local buf = bp.Buf
    local path = buf.AbsPath
    if path == "" or not path:lower():match("%.[cm]?[jt]sx?$") then
        if mode ~= "save" then micro.InfoBar():Message("Open a JS or TS file first") end
        return
    end
    if mode ~= "save" and buf:Modified() then
        micro.InfoBar():Message("Save the file first")
        return
    end
    buf:ClearMessages("jscheck")
    serial = serial + 1
    pending[path] = serial
    local script = config.ConfigDir .. "/plug/jscheck/check.cjs"
    shell.JobSpawn(config.ConfigDir .. "/../../node.exe", {script, path, mode}, nil, nil, finish, buf, path, serial, mode ~= "save")
end

function init()
    -- Run ESLint only through jseslint. Keep other built-in linters.
    if linter and linter.removeLinter then
        linter.removeLinter("eslint")
    end
    config.MakeCommand("jscheck", function(bp) check(bp, "check") end, config.NoComplete)
    config.MakeCommand("jseslint", function(bp) check(bp, "eslint") end, config.NoComplete)
end

function onSave(bp)
    check(bp, "save")
    return true
end
