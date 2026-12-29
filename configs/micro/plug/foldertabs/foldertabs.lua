local micro = import("micro")
local buffer = import("micro/buffer")
local config = import("micro/config")
local system = import("os")
local filepath = import("path/filepath")
local files = import("io/ioutil")
local util = import("micro/util")
local clock = import("time")
local strings = import("strings")

local session
-- Keep the last local snapshot separate from the shared file.
local previous = {}
local previousList = ""
local openingTab = false
local closed = {}
local placeholder
local drafts = {}
local revision = 0

local function pathKey(path)
    return strings.ToLower(filepath.Clean(path))
end

local function snapshot(opening)
    local paths = {}
    local seen = {}
    local function add(buf)
        if buf and buf.Type.Kind == buffer.BTDefault and buf.Path ~= "" then
            local key = pathKey(buf.AbsPath)
            if seen[key] then return end
            seen[key] = true
            paths[#paths + 1] = buf.AbsPath
        end
    end

    local tabs = micro.Tabs().List
    for i = 1, #tabs do
        local pane = tabs[i]:CurPane()
        if pane then add(pane.Buf) end
    end
    -- Micro opens the buffer before it adds the tab.
    add(opening)
    return paths, seen
end

local function readSession(path)
    local bytes, err = files.ReadFile(path)
    if not err then return util.String(bytes) end
    if system.IsNotExist(err) then return "" end
    return nil, err
end

-- Only one editor can create the pending file. Rename it to commit the update.
local function acquire(path)
    local flags = system.O_CREATE + system.O_EXCL + system.O_WRONLY
    for attempt = 1, 31 do
        local file, err = system.OpenFile(path, flags, 384)
        if not err then return file end
        if not system.IsExist(err) then return nil, err end
        -- Windows protects the open file. Recover a file left after a crash.
        local info, statErr = system.Stat(path)
        if not statErr and clock.Now():Unix() - info:ModTime():Unix() > 30 then
            system.Remove(path)
        elseif attempt < 31 then
            clock.Sleep(10 * clock.Millisecond)
        end
    end
    return nil, "Another editor is updating " .. session
end

local function merge(data, paths, current, localList)
    -- Preserve local tab order when no other editor changed the file.
    if data == previousList then return localList end
    local merged, included = {}, {}
    local function add(name, key)
        if included[key] then return end
        included[key] = true
        merged[#merged + 1] = name
    end
    -- Keep remote additions. Remove only files closed in this editor.
    for name in data:gmatch("[^\r\n]+") do
        local key = pathKey(name)
        if not previous[key] or current[key] then add(name, key) end
    end
    -- A file still open here may have been closed in another editor.
    for _, name in ipairs(paths) do
        local key = pathKey(name)
        if not previous[key] then add(name, key) end
    end
    return table.concat(merged, "\n")
end

local function writePending(file, data)
    local written, err = file:WriteString(data)
    local closeErr = file:Close()
    if err or closeErr then return err or closeErr end
    if written ~= #data then return "Incomplete session write" end
end

local function forgetDraft(id)
    local draft = drafts[id]
    if not draft then return true end
    local err = system.Remove(draft.path)
    if err and not system.IsNotExist(err) then
        micro.InfoBar():Error(tostring(err))
        return false
    end
    drafts[id] = nil
    return true
end

local function stamp(buf)
    if buf.Path == "" then return "-" end
    return string.format("%.0f", buf.ModTime:UnixNano())
end

local function checkpoint(bp)
    if not session or not bp or not bp.Buf then return true end
    local buf, id = bp.Buf, bp:ID()
    if buf.Type.Kind ~= buffer.BTDefault then return true end
    if not buf:Modified() then return forgetDraft(id) end

    local name = buf.Path ~= "" and buf.AbsPath or ""
    local header = stamp(buf) .. "\n" .. name .. "\n"
    if name == "" and drafts[id] and drafts[id].header then
        header = drafts[id].header
    end
    local data = header .. util.String(buf:Bytes())
    if drafts[id] and drafts[id].data == data then return true end

    -- Publish a new revision before removing the old one. Other editors
    -- can edit their copy without overwriting this revision.
    revision = revision + 1
    local path = string.format("%s.%d.%d.%d.draft", session, clock.Now():Unix(), system.Getpid(), revision)
    local pending = path .. ".pending"
    local file, err = acquire(pending)
    if file then
        err = writePending(file, data)
        if not err then err = system.Rename(pending, path) end
        if err then system.Remove(pending) end
    end
    if err then
        micro.InfoBar():Error(tostring(err))
        return false
    end
    forgetDraft(id)
    drafts[id] = {path = path, data = data, header = header}
    return true
end

local function checkpointAll()
    local tabs = micro.Tabs().List
    for i = 1, #tabs do
        local panes = tabs[i].Panes
        for j = 1, #panes do
            if not checkpoint(panes[j]) then return false end
        end
    end
    return true
end

local function save(opening)
    if not session then return true end
    local paths, current = snapshot(opening)
    local localList = table.concat(paths, "\n")
    if localList == previousList then return true end

    local pending = session .. ".pending"
    local file, err = acquire(pending)
    if not file then
        micro.InfoBar():Error(tostring(err))
        return true
    end
    local data, readErr = readSession(session)
    local updated = data and merge(data, paths, current, localList)
    if updated and updated ~= data then
        err = writePending(file, updated)
    else
        err = file:Close()
    end
    err = readErr or err
    if not err and updated ~= data then err = system.Rename(pending, session) end
    if err or updated == data then system.Remove(pending) end
    if err then
        micro.InfoBar():Error(tostring(err))
    else
        previous = current
        previousList = localList
    end
    return true
end

local function restoreBuffer(name)
    if not config.GetGlobalOption("backup") or config.GetGlobalOption("permbackup") then
        return buffer.NewBufferFromFile(name)
    end
    -- Match micro 2.0.11 EscapePath on Windows.
    local key = filepath.Clean(name):gsub("[:/\\]", "%%")
    local dir = config.ConfigDir .. "/backups/"
    local backup = dir .. key
    local pending = dir .. "recover/" .. key
    local saved = system.Stat(pending)
    if not saved and not system.Stat(backup) then
        return buffer.NewBufferFromFile(name)
    end

    -- Micro prompts before it returns the buffer. Keep the backup in
    -- a separate directory during open. Resume an interrupted recovery.
    if not saved then
        local err = system.MkdirAll(dir .. "recover", 448)
        if err then return buffer.NewBufferFromFile(name) end
        err = system.Rename(backup, pending)
        if err then return buffer.NewBufferFromFile(name) end
    elseif system.Stat(backup) then
        micro.InfoBar():Error("Two backups found. Kept " .. pending)
        return buffer.NewBufferFromFile(name)
    end
    local bytes, readErr = files.ReadFile(pending)
    local ok, buf, err
    if not readErr then
        ok, buf, err = pcall(buffer.NewBufferFromFile, name)
    end
    if system.Stat(backup) then
        micro.InfoBar():Error("Another backup appeared. Kept " .. pending)
    else
        local restoreErr = system.Rename(pending, backup)
        if restoreErr then micro.InfoBar():Error(tostring(restoreErr)) end
    end
    if readErr then return nil, readErr end
    if not ok then return nil, buf end
    if err then return nil, err end
    local text = util.String(bytes)
    buf:Replace(buf:Start(), buf:End(), (text:gsub("\r\n", "\n")))
    return buf
end

local function openFile(name, replaceEmpty, recovering)
    local loadBuffer = recovering and restoreBuffer or buffer.NewBufferFromFile
    local buf, err = loadBuffer(name)
    if err then
        micro.InfoBar():Error(tostring(err))
        return false
    end
    if not replaceEmpty then micro.CurPane():AddTab() end
    micro.CurPane():OpenBuffer(buf)
    return true
end

local function findFile(name)
    local key = pathKey(name)
    local target = system.Stat(name)
    local tabs = micro.Tabs()
    for i = 1, #tabs.List do
        local tab = tabs.List[i]
        for j = 1, #tab.Panes do
            local buf = tab.Panes[j].Buf
            if buf and buf.Path ~= "" then
                local matches = pathKey(buf.AbsPath) == key
                if not matches and target then
                    local existing = system.Stat(buf.AbsPath)
                    matches = existing and system.SameFile(target, existing)
                end
                if matches then
                    return i, j
                end
            end
        end
    end
end

local function openTab(name)
    local pane = micro.CurPane()
    local replace = placeholder == pane:ID() and pane.Buf.Path == "" and not pane.Buf:Modified()
    openingTab = true
    local opened = openFile(name, replace)
    openingTab = false
    if opened then placeholder = nil end
    save()
    return opened
end

local function folderTab(bp, args)
    if #args ~= 1 then
        micro.InfoBar():Error("foldertab requires one file path")
        return
    end
    local name, err = filepath.Abs(args[1])
    if err then
        micro.InfoBar():Error(tostring(err))
        return
    end
    local i, j = findFile(name)
    if i then
        local tabs = micro.Tabs()
        tabs:SetActive(i - 1)
        tabs.List[i]:SetActive(j - 1)
    else
        openTab(name)
    end
end

local function remember(buf)
    if buf.Type.Kind == buffer.BTDefault and buf.Path ~= "" then
        closed[#closed + 1] = buf.AbsPath
    end
end

local function closePane(bp, afterClose, exitLast)
    local function close()
        if not forgetDraft(bp:ID()) then return end
        local tabs = micro.Tabs().List
        remember(bp.Buf)
        if not exitLast and #tabs == 1 and #tabs[1].Panes == 1 then
            -- Keep the editor open so the last file can be restored.
            bp:OpenBuffer(buffer.NewBuffer("", ""))
            placeholder = bp:ID()
        else
            bp:ForceQuit()
        end
        save()
        if afterClose then afterClose() end
    end

    if not bp.Buf:Modified() then
        close()
    elseif config.GetGlobalOption("autosave") > 0 then
        bp:SaveCB("Quit", close)
    else
        micro.InfoBar():YNPrompt("Save changes to " .. bp.Buf:GetName() .. " before closing? (y,n,esc)",
            function(yes, canceled)
                if canceled then return end
                if yes then
                    bp:SaveCB("Quit", close)
                else
                    close()
                end
            end)
    end
end

function closeTab(bp)
    closePane(bp)
    return true
end

function closeRight()
    local tabs = micro.Tabs()
    local keep = tabs:Active() + 1
    local function resume()
        while #tabs.List > keep do
            tabs:SetActive(#tabs.List - 1)
            local pane = micro.CurPane()
            if not pane or not pane.Buf then return end
            if pane.Buf:Modified() then
                -- Continue only after the user saves or discards this buffer.
                closePane(pane, resume)
                return
            end
            closePane(pane)
        end
        tabs:SetActive(keep - 1)
    end
    resume()
    return true
end

function reopenTab()
    while #closed > 0 do
        local name = table.remove(closed)
        local info, err = system.Stat(name)
        if info and not info:IsDir() and not findFile(name) then
            if not openTab(name) then closed[#closed + 1] = name end
            return true
        elseif err and not system.IsNotExist(err) then
            closed[#closed + 1] = name
            micro.InfoBar():Error(tostring(err))
            return true
        end
    end
    micro.InfoBar():Message("No closed files to reopen")
    return true
end

function init()
    config.MakeCommand("foldertab", folderTab, config.FileComplete)
end

local function restore(data, buf)
    local empty = buf.Path == ""
    local selected = not empty and pathKey(buf.AbsPath)
    local position
    local seen = {}
    for name in data:gmatch("[^\r\n]+") do
        local key = pathKey(name)
        if not seen[key] then
            seen[key] = true
            if key == selected then
                position = #micro.Tabs().List
            else
                local info, err = system.Stat(name)
                if not err and not info:IsDir() and openFile(name, empty, true) then
                    empty = false
                end
            end
        end
    end
    -- Micro puts the requested file first. Move it to its saved position.
    if selected then
        micro.Tabs():SetActive(0)
        local target = position or #micro.Tabs().List
        if target > 1 then micro.CurPane():HandleCommand("tabmove " .. target) end
    end
end

local function draftPane(name, version, text)
    if name ~= "" then
        local tab, pane = findFile(name)
        if tab then
            local candidate = micro.Tabs().List[tab].Panes[pane]
            if candidate.Buf:Modified() and not drafts[candidate:ID()]
                and util.String(candidate.Buf:Bytes()) == text then
                return candidate, true
            end
            if not candidate.Buf:Modified() and stamp(candidate.Buf) == version then
                return candidate
            end
        end
    end
    -- Keep a changed or missing original separate from its draft.
    local bp = micro.CurPane()
    if bp.Buf.Path ~= "" or bp.Buf:Size() > 0 or drafts[bp:ID()] then
        bp:AddTab()
        bp = micro.CurPane()
    end
    if name ~= "" then bp.Buf:SetName("Draft: " .. name) end
    return bp
end

local function restoreDraft(path)
    local data, err = readSession(path)
    if err then
        micro.InfoBar():Error(tostring(err))
        return
    end
    if data == "" then return end
    local version, name, text = data:match("^([%d%-]+)\n([^\n]*)\n(.*)$")
    if not text then
        micro.InfoBar():Error("Invalid draft: " .. path)
        return
    end
    local bp, identical = draftPane(name, version, text)
    local buf = bp.Buf
    if not identical then
        buf:Replace(buf:Start(), buf:End(), (text:gsub("\r\n", "\n")))
    end
    bp.Cursor:Relocate()
    bp:Relocate()
    drafts[bp:ID()] = {path = path, data = data, header = version .. "\n" .. name .. "\n"}
end

local function restoreDrafts(dir)
    local entries, err = files.ReadDir(dir)
    if err then
        micro.InfoBar():Error(tostring(err))
        return
    end
    local tabs = micro.Tabs()
    local active = tabs:Active()
    for i = 1, #entries do
        local file = entries[i]:Name()
        if file:match("^tabs%.txt%.%d+%.%d+%.%d+%.draft$") then
            restoreDraft(dir .. "/" .. file)
        end
    end
    tabs:SetActive(active)
end

function postinit()
    local pane = micro.CurPane()
    if #micro.Tabs().List ~= 1 or not pane or not pane.Buf then return end
    local buf = pane.Buf
    if buf.Type.Kind ~= buffer.BTDefault then return end
    if buf.Path == "" and buf:Size() ~= 0 then return end
    local cwd, err = system.Getwd()
    if err then return end
    local key = cwd:lower():gsub("\\", "/"):gsub(":", "")
    local dir = config.ConfigDir .. "/sessions/" .. key
    err = system.MkdirAll(dir, 448)
    if err then
        micro.InfoBar():Error(tostring(err))
        return
    end

    local path = dir .. "/tabs.txt"
    local data, readErr = readSession(path)
    if readErr then
        micro.InfoBar():Error(tostring(readErr))
        return
    end
    restore(data, buf)
    restoreDrafts(dir)
    previousList = data
    for name in data:gmatch("[^\r\n]+") do
        previous[pathKey(name)] = true
    end
    -- Enable writes after Micro restores all tabs.
    session = path
    save()
end

function onBufferOpen(buf)
    if not openingTab and buf.Type.Kind == buffer.BTDefault and buf.Path ~= "" then save(buf) end
end

function onRune(bp) return checkpoint(bp) end
function onDeleteWordLeft(bp) return checkpoint(bp) end
function onDeleteWordRight(bp) return checkpoint(bp) end
function onInsertTab(bp) return checkpoint(bp) end
function onPaste(bp) return checkpoint(bp) end
function onCut(bp) return checkpoint(bp) end
function onBackspace(bp) return checkpoint(bp) end
function onDelete(bp) return checkpoint(bp) end
function onInsertNewline(bp) return checkpoint(bp) end
function onUndo(bp) return checkpoint(bp) end
function onRedo(bp) return checkpoint(bp) end
function onSave(bp)
    checkpoint(bp)
    return save()
end
function onSaveAs(bp) return onSave(bp) end
function preQuit(bp)
    if not drafts[bp:ID()] then return true end
    if not bp.Buf:Modified() then return forgetDraft(bp:ID()) end
    -- Remove the draft only after the user confirms the close.
    closePane(bp, nil, true)
    return false
end
function preForceQuit(bp) return forgetDraft(bp:ID()) end
function onQuit(bp)
    if bp.Buf.Path ~= "" and not findFile(bp.Buf.AbsPath) then remember(bp.Buf) end
    return save()
end
function onForceQuit(bp) return onQuit(bp) end
function preQuitAll() return checkpointAll() and save() end
