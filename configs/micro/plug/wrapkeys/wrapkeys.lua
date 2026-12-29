local micro = import("micro")
local buffer = import("micro/buffer")
local config = import("micro/config")
local shell = import("micro/shell")
local system = import("os")

local tabsReady = false

local function updateTabNames(opening)
    local files, counts = {}, {}
    local function add(buf)
        if not buf or buf.Type.Kind ~= buffer.BTDefault or buf.Path == "" then return end
        local name = buf.AbsPath:match("[^/\\]+$")
        if not name then return end
        local key = name:lower()
        counts[key] = (counts[key] or 0) + 1
        files[#files + 1] = {buf = buf, name = name, key = key}
    end

    local tabs = micro.Tabs()
    if tabs then
        for i = 1, #tabs.List do
            local pane = tabs.List[i]:CurPane()
            if pane then add(pane.Buf) end
        end
    end
    -- Micro calls onBufferOpen before it adds the new tab.
    add(opening)
    for _, file in ipairs(files) do
        file.buf:SetName(counts[file.key] > 1 and file.buf.AbsPath or file.name)
    end
    return true
end

function onBufferOpen(buf)
    if tabsReady and buf.Type.Kind == buffer.BTDefault then updateTabNames(buf) end
end

function postinit()
    tabsReady = true
    updateTabNames()
end

function onQuit() return updateTabNames() end
function onForceQuit() return updateTabNames() end
function onSave() return updateTabNames() end
function onSaveAs() return updateTabNames() end
function onNextTab() return updateTabNames() end
function onPreviousTab() return updateTabNames() end

function formatDocument(bp)
    if bp.Cursor.Num ~= 0 then return true end
    local buf = bp.Buf
    if buf.AbsPath == "" then
        micro.InfoBar():Error("Give the file a name so Prettier can detect its language")
        return true
    end

    -- Pass unsaved edits to Node without changing the source file.
    local path = system.TempDir() .. "/micro-prettier-" .. math.random(1000000000)
    local flags = system.O_WRONLY + system.O_CREATE + system.O_EXCL
    local file, err = system.OpenFile(path, flags, 384)
    if err ~= nil then
        micro.InfoBar():Error(tostring(err))
        return true
    end
    local _, writeErr = file:Write(buf:Bytes())
    local closeErr = file:Close()
    if writeErr or closeErr then
        system.Remove(path)
        micro.InfoBar():Error(tostring(writeErr or closeErr))
        return true
    end
    local script = config.ConfigDir .. "/plug/wrapkeys/format.cjs"
    local output, runErr = shell.ExecCommand(config.ConfigDir .. "/../../node.exe", script, path, buf.AbsPath)
    system.Remove(path)
    if not runErr and output == "UNCHANGED" then return true end
    if runErr or output:sub(1, 3) ~= "OK\n" then
        micro.InfoBar():Error(output ~= "" and output or tostring(runErr))
        return true
    end

    local text = output:sub(4)
    local cursor = bp.Cursor
    local x, y = cursor.X, cursor.Y
    cursor:ResetSelection()
    buf:Replace(buffer.Loc(0, 0), buf:End(), text)
    cursor:GotoLoc(buffer.Loc(x, math.min(y, buf:LinesNum() - 1)))
    cursor:Relocate()
    bp:Relocate()
    return true
end

local function addCursor(bp, step)
    -- micro calls the action once for each cursor.
    local primary = bp.Cursor
    if primary.Num ~= 0 then
        return true
    end

    local buf = bp.Buf
    local count = buf:NumCursors()
    local edge = primary
    for i = 1, count - 1 do
        local cursor = buf:GetCursor(i)
        if (cursor.Y - edge.Y) * step > 0 then
            edge = cursor
        end
    end

    local y = edge.Y + step
    if y < 0 or y >= buf:LinesNum() then
        return true
    end
    local column = edge.LastVisualX
    if count == 1 then
        column = edge:GetVisualX()
    end
    local x = edge:GetCharPosInLine(buf:LineBytes(y), column)

    -- micro moves the source cursor and leaves a copy on its old line.
    -- Start at zero so a short line cannot change the copy's position.
    local origin = buffer.Loc(edge.X, edge.Y)
    bp.Cursor = edge
    edge:Start()
    if step < 0 then
        bp:SpawnMultiCursorUp()
    else
        bp:SpawnMultiCursorDown()
    end
    local copy = buf:GetCursor(count)
    copy:GotoLoc(origin)
    copy.LastVisualX = column
    edge:GotoLoc(buffer.Loc(x, y))
    edge.LastVisualX = column
    bp.Cursor = primary
    bp:Relocate()
    return true
end

function addCursorUp(bp)
    return addCursor(bp, -1)
end

function addCursorDown(bp)
    return addCursor(bp, 1)
end

local function insertIndentedLine(bp, above)
    local cursor = bp.Cursor
    local y = cursor.Y
    local indent = bp.Buf:Line(y):match("^[ \t]*")
    cursor:ResetSelection()
    if above then
        bp.Buf:Insert(buffer.Loc(0, y), indent .. "\n")
    else
        bp:EndOfLine()
        bp.Buf:Insert(buffer.Loc(cursor.X, y), "\n" .. indent)
        y = y + 1
    end
    cursor:GotoLoc(buffer.Loc(#indent, y))
    bp:Relocate()
    return true
end

function insertBelow(bp)
    return insertIndentedLine(bp, false)
end

function insertAbove(bp)
    return insertIndentedLine(bp, true)
end

local function duplicateLine(bp, offset)
    local cursor = bp.Cursor
    local x, y = cursor.X, cursor.Y
    cursor:ResetSelection()
    bp.Buf:Insert(buffer.Loc(0, y), bp.Buf:Line(y) .. "\n")
    cursor:GotoLoc(buffer.Loc(x, y + offset))
    return true
end

function duplicateUp(bp)
    return duplicateLine(bp, 0)
end

function duplicateDown(bp)
    return duplicateLine(bp, 1)
end

local function selectMatches(bp, all)
    -- micro calls the action once for each cursor.
    if bp.Cursor.Num ~= 0 then
        return true
    end

    local buf = bp.Buf
    local last = buf:GetCursor(buf:NumCursors() - 1)
    if not last:HasSelection() then
        -- Select first to avoid ASCII word boundaries in micro's search.
        last:SelectWord()
        if not all or not last:HasSelection() then
            return true
        end
    end

    -- micro merges duplicate cursors when the search wraps.
    repeat
        local count = buf:NumCursors()
        bp:SpawnMultiCursor()
    until not all or buf:NumCursors() <= count
    return true
end

function selectNext(bp)
    return selectMatches(bp, false)
end

function selectAllMatches(bp)
    return selectMatches(bp, true)
end

function toggleWrap(bp)
    local enabled = not bp.Buf.Settings["softwrap"]
    bp.Buf:SetOption("softwrap", tostring(enabled))
    micro.InfoBar():Message("softwrap = " .. tostring(bp.Buf.Settings["softwrap"]))
    return true
end
