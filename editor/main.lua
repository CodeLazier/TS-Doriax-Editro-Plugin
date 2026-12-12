-- TS-Doriax: deploy a TypeScriptToLua workspace from the editor.
local projectDefault = Editor.projectPath()
local pluginPath = Editor.pluginPath()
local settingsPath = pluginPath .. "/.ts-doriax.settings"
local DEFAULT_CLI = "npx --yes github:CodeLazier/TS-Doriax"
local packageManagers = {
    { id = "npm",  label = "npm" },
    { id = "pnpm", label = "pnpm" },
    { id = "yarn", label = "yarn" },
    { id = "bun",  label = "bun" },
}
local settings = {
    cli = DEFAULT_CLI,
    editor = "",
    pm = "npm",
    useLuaDir = true,
    luaDir = "scripts",
    debugEnabled = false,
    install = true,
    build = false,
}
local state = {
    project = projectDefault,
    running = false,
    message = "Configure the workspace and press Generate.",
    engineLuaDir = "",
    canSetLuaDir = true,
    logText = "",
    logPath = pluginPath .. "/ts-doriax.log",
    donePath = pluginPath .. "/.ts-doriax.done",
    runnerPath = pluginPath .. (package.config:sub(1, 1) == "\\"
        and "/.ts-doriax-runner.bat" or "/.ts-doriax-runner.sh"),
}

local function isWindows()
    return package.config:sub(1, 1) == "\\"
end

local function presetFor(pm)
    for _, preset in ipairs(packageManagers) do
        if preset.id == pm then return preset end
    end
    return packageManagers[1]
end

local function isOldRegistryCli(value)
    return value == ""
        or value == "npx --yes create-doriax-tstl@latest"
        or value == "pnpm dlx create-doriax-tstl@latest"
        or value == "yarn dlx create-doriax-tstl@latest"
        or value == "bunx create-doriax-tstl@latest"
end

local function applyPreset(pm)
    settings.pm = presetFor(pm).id
end

local function quote(value)
    return '"' .. tostring(value):gsub('"', '\\"') .. '"'
end

local function loadSettings()
    local file = io.open(settingsPath, "r")
    if not file then return end
    for line in file:lines() do
        local key, value = line:match("^([^=]+)=(.*)$")
        if key == "cli" then settings.cli = value
        elseif key == "editor" then settings.editor = value
        elseif key == "pm" then settings.pm = value
        elseif key == "useLuaDir" then settings.useLuaDir = value == "1"
        elseif key == "luaDir" then settings.luaDir = value
        elseif key == "debug" then settings.debugEnabled = value == "1"
        elseif key == "install" then settings.install = value == "1"
        elseif key == "build" then settings.build = value == "1"
        end
    end
    file:close()
end

local function saveSettings()
    local file = io.open(settingsPath, "w")
    if not file then return end
    file:write("cli=" .. settings.cli .. "\n")
    file:write("editor=" .. settings.editor .. "\n")
    file:write("pm=" .. settings.pm .. "\n")
    file:write("useLuaDir=" .. (settings.useLuaDir and "1" or "0") .. "\n")
    file:write("luaDir=" .. settings.luaDir .. "\n")
    file:write("debug=" .. (settings.debugEnabled and "1" or "0") .. "\n")
    file:write("install=" .. (settings.install and "1" or "0") .. "\n")
    file:write("build=" .. (settings.build and "1" or "0") .. "\n")
    file:close()
end

local function readFile(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local text = file:read("*a")
    file:close()
    return text
end

local function readLog()
    local text = readFile(state.logPath)
    if not text then return end
    if #text > 8000 then
        text = "...\n" .. text:sub(-8000)
    end
    state.logText = text
end

local function detectEditor(projectPath)
    local text = readFile(projectPath .. "/.vscode/launch.json")
    if text then
        local found = text:match('"program"%s*:%s*"([^"]+)"')
        if found and not found:find("%${") then
            found = found:gsub("\\\\", "\\")
            local file = io.open(found, "r")
            if file then
                file:close()
                return found
            end
        end
    end
    return ""
end

local function normalizeLuaDir(value)
    local dir = tostring(value or ""):gsub("\\", "/"):match("^%s*(.-)%s*$")
    dir = dir:gsub("^%./", ""):gsub("/+$", "")
    if dir == "" or dir == "." then return "." end
    if dir:sub(1, 1) == "/" or dir:match("^%a:") or dir:find("..", 1, true) then
        return nil
    end
    return dir
end

local function refreshSummary()
    local result = Editor.call("get_project_summary")
    if result and type(result) == "table" then
        state.engineLuaDir = tostring(result.lua_dir or "")
    end
end

local function checkLuaDirAction()
    local ok, tools = pcall(Editor.tools)
    if not ok or type(tools) ~= "table" then return true end
    for _, tool in ipairs(tools) do
        if type(tool) == "table" and tool.name == "set_project_asset_dirs" then
            return true
        end
    end
    return false
end

local function configureLuaDirectory()
    local outputDir = normalizeLuaDir(settings.luaDir)
    if not outputDir then
        state.message = "Lua directory must be a relative path inside the project."
        return false
    end

    if settings.useLuaDir then
        if not state.canSetLuaDir then
            state.message = "This editor build cannot set the project Lua directory. Set Project Settings > Directories > Lua directory to " ..
                outputDir .. " manually."
            return false
        end
        local result, message = Editor.call("set_project_asset_dirs", {
            lua_dir = outputDir,
        })
        if not result then
            state.message = "Could not set the project Lua directory: " ..
                tostring(message) ..
                " Set Project Settings > Directories > Lua directory to " ..
                outputDir .. " manually."
            return false
        end
        state.engineLuaDir = tostring(result.lua_dir or outputDir)
        state.message = "Project Lua directory set to " .. state.engineLuaDir .. "."
    else
        refreshSummary()
        state.message = "Output goes to the project root. Project Lua directory is unchanged."
    end
    return true
end

local function removeFile(path)
    if path and os.remove then os.remove(path) end
end

local function finish(code)
    state.running = false
    if code == 0 then
        state.message = "Done. TSTL environment created."
        Editor.log("")
        Editor.log("============================================================")
        Editor.log(" TS-Doriax: TSTL environment created successfully")
        Editor.log(" Project: " .. state.project)
        Editor.log(" Lua directory: " .. (state.engineLuaDir ~= "" and state.engineLuaDir or "(unchanged)"))
        Editor.log(" Add TypeScript scripts under: " .. state.project .. "/tstl/src")
        Editor.log("============================================================")
        Editor.log("")
    else
        state.message = "Failed with exit code " .. tostring(code) .. ". See log below."
        Editor.error("TS-Doriax: TSTL setup failed with exit code " .. tostring(code) .. ".")
    end
    removeFile(state.runnerPath)
    removeFile(state.donePath)
end

local function poll()
    if not state.running then return end
    local done = readFile(state.donePath)
    if done then
        local code = tonumber(done:match("%-?%d+")) or -1
        finish(code)
    end
    readLog()
end

local function startGeneration()
    if state.running then return end
    if state.project == "" then
        state.message = "Project path is empty."
        return
    end
    if settings.cli == "" then
        state.message = "CLI command is empty."
        return
    end
    if not configureLuaDirectory() then
        return
    end

    saveSettings()
    state.logText = ""
    state.message = "Running TSTL setup..."
    state.running = true

    local outputLuaDir = settings.useLuaDir and normalizeLuaDir(settings.luaDir) or "."
    local args = {
        settings.cli,
        "--project", quote(state.project),
        "--lua-dir", quote(outputLuaDir),
    }
    if settings.editor ~= "" then
        table.insert(args, "--editor")
        table.insert(args, quote(settings.editor))
    end
    if settings.debugEnabled then table.insert(args, "--debug") end
    if not settings.install then table.insert(args, "--no-install") end
    if settings.build then table.insert(args, "--build") end
    if settings.pm ~= "npm" then
        table.insert(args, "--pm")
        table.insert(args, settings.pm)
    end
    local command = table.concat(args, " ")

    removeFile(state.donePath)
    local runner = io.open(state.runnerPath, "w")
    if not runner then
        state.running = false
        state.message = "Could not create the runner script."
        return
    end

    if isWindows() then
        runner:write("@echo off\r\n")
        runner:write("cd /d " .. quote(state.project) .. "\r\n")
        runner:write("call " .. command .. " > " .. quote(state.logPath) .. " 2>&1\r\n")
        runner:write("echo %ERRORLEVEL% > " .. quote(state.donePath) .. "\r\n")
        runner:close()
        os.execute('start "" /b ' .. quote(state.runnerPath))
    else
        runner:write("#!/bin/sh\n")
        runner:write("cd " .. quote(state.project) .. "\n")
        runner:write(command .. " > " .. quote(state.logPath) .. " 2>&1\n")
        runner:write("echo $? > " .. quote(state.donePath) .. "\n")
        runner:close()
        os.execute("chmod +x " .. quote(state.runnerPath))
        os.execute(quote(state.runnerPath) .. " >/dev/null 2>&1 &")
    end
end

local function draw()
    poll()

    state.project = UI.inputText("Project", state.project)
    settings.editor = UI.inputText("Doriax editor (optional)", settings.editor)
    if UI.button("Detect editor") then
        local detected = detectEditor(state.project)
        if detected ~= "" then
            settings.editor = detected
            state.message = "Detected editor: " .. detected
        else
            state.message = "Could not detect the editor. Set it manually."
        end
    end

    if UI.collapsingHeader("Advanced", false) then
        settings.cli = UI.inputText("TSTL installer command", settings.cli)
        UI.textDisabled("Fetched automatically by default; change only for development.")
    end

    settings.useLuaDir = UI.checkbox("Use scripts Lua directory", settings.useLuaDir)
    if settings.useLuaDir then
        settings.luaDir = UI.inputText("Lua directory", settings.luaDir)
        local outputDir = normalizeLuaDir(settings.luaDir)
        if outputDir then
            UI.textDisabled("Output: " .. state.project .. "/" .. (outputDir == "." and "" or outputDir))
            UI.textDisabled("The editor creates this directory when missing.")
            if state.canSetLuaDir then
                UI.textDisabled("Project Lua directory can be set by this editor.")
            else
                UI.textWrapped("This editor build cannot set the project Lua directory. Set Project Settings > Directories > Lua directory manually.")
            end
        else
            UI.textWrapped("Lua directory must be a relative path inside the project.")
        end
    else
        UI.textDisabled("Output: project root. Engine Lua directory is not changed.")
    end
    if state.engineLuaDir ~= "" then
        UI.textDisabled("Engine Lua directory: " .. state.engineLuaDir)
        if not settings.useLuaDir and state.engineLuaDir ~= "." then
            UI.textWrapped("Warning: generated Lua is outside the current engine Lua directory.")
        end
    else
        UI.textDisabled("Engine Lua directory: unknown")
    end

    local labels = {}
    local index = 1
    for i, preset in ipairs(packageManagers) do
        labels[i] = preset.label
        if preset.id == settings.pm then index = i end
    end
    local changed
    index, changed = UI.combo("Package manager", index, labels)
    if changed then
        applyPreset(packageManagers[index].id)
    end

    settings.debugEnabled = UI.checkbox("Source maps (lldebugger preparation)", settings.debugEnabled)
    settings.install = UI.checkbox("Install dependencies", settings.install)
    settings.build = UI.checkbox("Build after install", settings.build)

    UI.separator()
    UI.textDisabled("Installs the TSTL workspace automatically; no package setup is needed.")
    if UI.button("Install TSTL environment") then
        startGeneration()
    end
    UI.sameLine()
    if UI.button("Reload settings") then
        loadSettings()
        state.message = "Settings reloaded."
    end

    UI.separator()
    UI.textWrapped(state.message)
    if state.running then
        UI.textDisabled("Running. The editor stays responsive; the log updates below.")
    end
    if state.logText ~= "" then
        UI.separator()
        UI.textDisabled("Log")
        UI.textWrapped(state.logText)
    end
end

loadSettings()
refreshSummary()
state.canSetLuaDir = checkLuaDirAction()
if isOldRegistryCli(settings.cli) then
    settings.cli = DEFAULT_CLI
end
if settings.editor == "" then
    settings.editor = detectEditor(state.project)
end
Editor.addWindow("TS-Doriax", draw, false)
