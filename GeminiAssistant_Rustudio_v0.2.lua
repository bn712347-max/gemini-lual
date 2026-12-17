-- Gemini Studio Assistant v0.2
-- Leitura inicial automatica de TODO o Workspace, com resumo enviado ao Gemini.
-- A chave API permanece apenas na memoria desta sessao.
-- Alteracoes propostas pelo Gemini exigem aprovacao manual.

local HttpService = game:GetService("HttpService")
local Selection = game:GetService("Selection")
local Workspace = game:GetService("Workspace")

local MODEL = "gemini-3.8-flash"
local ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/models/" .. MODEL .. ":generateContent"
local MAX_TREE_CHARS = 24000
local MAX_SCRIPT_CHARS = 3500
local MAX_INSTANCES = 1800

local toolbar = plugin:CreateToolbar("Gemini Assistant")
local toggleButton = toolbar:CreateButton("GeminiAssistant", "Abrir o assistente Gemini", "")
toggleButton.ClickableWhenViewportHidden = true

local widgetInfo = DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 410, 590, 320, 380)
local widget = plugin:CreateDockWidgetPluginGuiAsync("GeminiAssistantWidget_v02", widgetInfo)
widget.Title = "Gemini Assistant"

local apiKey = ""
local history = {}
local pendingActions = {}
local busy = false
local initialScanDone = false
local lastSnapshot = ""

local function make(className, props, parent)
    local obj = Instance.new(className)
    for key, value in pairs(props or {}) do obj[key] = value end
    obj.Parent = parent
    return obj
end

local root = make("Frame", {
    Size = UDim2.fromScale(1, 1),
    BackgroundColor3 = Color3.fromRGB(22, 24, 31),
    BorderSizePixel = 0
}, widget)

make("TextLabel", {
    Position = UDim2.fromOffset(10, 5), Size = UDim2.new(1, -20, 0, 30),
    BackgroundTransparency = 1, Text = "GEMINI • EXPLORER INTELLIGENCE",
    TextColor3 = Color3.fromRGB(225, 230, 245), Font = Enum.Font.GothamBold,
    TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left
}, root)

local keyBox = make("TextBox", {
    Position = UDim2.fromOffset(10, 39), Size = UDim2.new(1, -20, 0, 35),
    BackgroundColor3 = Color3.fromRGB(38, 42, 53), TextColor3 = Color3.fromRGB(245, 245, 250),
    PlaceholderColor3 = Color3.fromRGB(150, 155, 170), PlaceholderText = "Cole sua chave da API Gemini",
    Text = "", ClearTextOnFocus = false, TextSize = 12, Font = Enum.Font.Gotham,
    TextXAlignment = Enum.TextXAlignment.Left
}, root)

local status = make("TextLabel", {
    Position = UDim2.fromOffset(10, 77), Size = UDim2.new(1, -20, 0, 30),
    BackgroundTransparency = 1, Text = "Aguardando a chave. Depois farei a leitura inicial do Workspace.",
    TextColor3 = Color3.fromRGB(160, 190, 210), TextSize = 10,
    Font = Enum.Font.Gotham, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left
}, root)

local scanButton = make("TextButton", {
    Position = UDim2.fromOffset(10, 108), Size = UDim2.new(1, -20, 0, 29),
    BackgroundColor3 = Color3.fromRGB(65, 90, 145), TextColor3 = Color3.new(1, 1, 1),
    Text = "Examinar Workspace novamente", TextSize = 11, Font = Enum.Font.GothamBold
}, root)

local chat = make("ScrollingFrame", {
    Position = UDim2.fromOffset(10, 143), Size = UDim2.new(1, -20, 1, -258),
    BackgroundColor3 = Color3.fromRGB(29, 32, 41), BorderSizePixel = 0,
    ScrollBarThickness = 5, CanvasSize = UDim2.fromOffset(0, 0),
    AutomaticCanvasSize = Enum.AutomaticSize.Y
}, root)
make("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder }, chat)
make("UIPadding", {
    PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8),
    PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)
}, chat)

local input = make("TextBox", {
    Position = UDim2.new(0, 10, 1, -105), Size = UDim2.new(1, -20, 0, 48),
    BackgroundColor3 = Color3.fromRGB(38, 42, 53), TextColor3 = Color3.fromRGB(245, 245, 250),
    PlaceholderColor3 = Color3.fromRGB(150, 155, 170),
    PlaceholderText = "Peça para analisar ou modificar seu jogo...",
    Text = "", ClearTextOnFocus = false, TextWrapped = true,
    TextYAlignment = Enum.TextYAlignment.Top, TextXAlignment = Enum.TextXAlignment.Left,
    TextSize = 13, Font = Enum.Font.Gotham
}, root)

local sendButton = make("TextButton", {
    Position = UDim2.new(0, 10, 1, -49), Size = UDim2.new(0.48, -5, 0, 36),
    BackgroundColor3 = Color3.fromRGB(70, 110, 220), TextColor3 = Color3.new(1, 1, 1),
    Text = "Enviar", TextSize = 13, Font = Enum.Font.GothamBold
}, root)

local applyButton = make("TextButton", {
    Position = UDim2.new(0.52, 0, 1, -49), Size = UDim2.new(0.48, -10, 0, 36),
    BackgroundColor3 = Color3.fromRGB(65, 75, 85), TextColor3 = Color3.new(1, 1, 1),
    Text = "Aplicar alteracoes (0)", TextSize = 11, Font = Enum.Font.GothamBold
}, root)

local function addMessage(who, message, color)
    local label = make("TextLabel", {
        BackgroundColor3 = color or Color3.fromRGB(43, 47, 59),
        BorderSizePixel = 0, Size = UDim2.new(1, -2, 0, 45),
        AutomaticSize = Enum.AutomaticSize.Y,
        Text = who .. ": " .. tostring(message),
        TextColor3 = Color3.fromRGB(238, 240, 247), TextSize = 12,
        Font = Enum.Font.Gotham, TextWrapped = true,
        TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top
    }, chat)
    make("UIPadding", {
        PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7),
        PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8)
    }, label)
    task.defer(function()
        chat.CanvasPosition = Vector2.new(0, math.max(0, chat.AbsoluteCanvasSize.Y))
    end)
end

local function safeProperty(object, property)
    local ok, value = pcall(function() return object[property] end)
    if not ok then return nil end
    if typeof(value) == "Vector3" then return { value.X, value.Y, value.Z } end
    if typeof(value) == "Color3" then return { value.R, value.G, value.B } end
    if typeof(value) == "EnumItem" then return tostring(value) end
    if type(value) == "string" or type(value) == "number" or type(value) == "boolean" then return value end
    return nil
end

local function buildWorkspaceSnapshot()
    local lines = {}
    local count = 0
    local scriptCount = 0
    local truncated = false

    local function walk(parent, depth)
        if count >= MAX_INSTANCES or #table.concat(lines, "\n") >= MAX_TREE_CHARS then
            truncated = true
            return
        end

        local children = parent:GetChildren()
        table.sort(children, function(a, b) return a.Name:lower() < b.Name:lower() end)

        for _, object in ipairs(children) do
            if count >= MAX_INSTANCES then
                truncated = true
                return
            end
            count += 1

            local indent = string.rep("  ", math.min(depth, 18))
            local line = indent .. "- " .. object.Name .. " <" .. object.ClassName .. ">"
            local details = {}

            if object:IsA("BasePart") then
                local size = safeProperty(object, "Size")
                local pos = safeProperty(object, "Position")
                local anchored = safeProperty(object, "Anchored")
                local transparency = safeProperty(object, "Transparency")
                if size then table.insert(details, "Size=" .. HttpService:JSONEncode(size)) end
                if pos then table.insert(details, "Position=" .. HttpService:JSONEncode(pos)) end
                if anchored ~= nil then table.insert(details, "Anchored=" .. tostring(anchored)) end
                if transparency ~= nil then table.insert(details, "Transparency=" .. tostring(transparency)) end
            elseif object:IsA("Model") then
                local pivotOk, pivot = pcall(function() return object:GetPivot().Position end)
                if pivotOk then table.insert(details, "Pivot=" .. tostring(pivot)) end
            end

            if #details > 0 then line ..= " {" .. table.concat(details, ", ") .. "}" end
            table.insert(lines, line)

            if object:IsA("LuaSourceContainer") then
                scriptCount += 1
                local sourceOk, source = pcall(function() return object.Source end)
                if sourceOk and type(source) == "string" then
                    local clipped = source:sub(1, MAX_SCRIPT_CHARS)
                    table.insert(lines, indent .. "  [CODIGO " .. object.ClassName .. " " .. object.Name .. "]")
                    table.insert(lines, indent .. "  " .. clipped:gsub("\n", "\n" .. indent .. "  "))
                    if #source > MAX_SCRIPT_CHARS then
                        table.insert(lines, indent .. "  [codigo cortado para caber no contexto]")
                    end
                else
                    table.insert(lines, indent .. "  [codigo indisponivel para leitura]")
                end
            end

            if #lines > 0 and #table.concat(lines, "\n") > MAX_TREE_CHARS then
                truncated = true
                return
            end
            walk(object, depth + 1)
            if truncated then return end
        end
    end

    table.insert(lines, "WORKSPACE ROOT: " .. Workspace.Name)
    walk(Workspace, 0)
    local snapshot = table.concat(lines, "\n")
    if truncated then snapshot ..= "\n[AVISO: leitura limitada por tamanho; nem todos os descendentes foram incluidos.]" end
    snapshot ..= "\nTOTAL DE INSTANCIAS LIDAS: " .. tostring(count)
    snapshot ..= "\nSCRIPTS ENCONTRADOS: " .. tostring(scriptCount)
    return snapshot, count, scriptCount, truncated
end

local SYSTEM_INSTRUCTION = [[
Voce e o assistente de desenvolvimento integrado ao editor.
Voce recebeu um levantamento do Workspace e pode receber novos levantamentos.
Responda SEMPRE com um unico JSON valido, sem markdown:
{"reply":"resposta em portugues","actions":[]}

Acoes permitidas:
{"type":"create_part","name":"Nome","size":[4,1,4],"position":[0,3,0],"color":[0.2,0.5,1],"anchored":true}
{"type":"rename_selected","name":"NovoNome"}
{"type":"set_selected_property","property":"Anchored","value":true}
{"type":"create_script","className":"Script","name":"Nome","parent":"ServerScriptService","source":"codigo Luau"}
{"type":"replace_selected_script","source":"codigo Luau"}

Propriedades permitidas: Anchored, CanCollide, Transparency, Material.
Destino permitido para script: ServerScriptService ou StarterPlayerScripts.
Nunca diga que aplicou uma acao antes da aprovacao do usuario.
Se o levantamento estiver truncado ou nao mostrar algo, diga isso e peca novo exame ou detalhes.
Nunca solicite nem revele a chave API. Nao crie codigo para roubo de dados, abuso, dano ou burlar seguranca.
Se faltar informacao, faca uma pergunta em reply e deixe actions vazio.
]]

local function updateApplyButton()
    applyButton.Text = "Aplicar alteracoes (" .. tostring(#pendingActions) .. ")"
    applyButton.BackgroundColor3 = #pendingActions > 0
        and Color3.fromRGB(45, 145, 105) or Color3.fromRGB(65, 75, 85)
end

local function sendToGemini(userText, includeSnapshot)
    local contents = {}
    for _, item in ipairs(history) do
        table.insert(contents, { role = item.role, parts = {{ text = item.text }} })
    end

    local prompt = userText
    if includeSnapshot then
        prompt = "LEITURA ATUALIZADA DO WORKSPACE:\n" .. lastSnapshot .. "\n\n" .. userText
    end
    table.insert(contents, { role = "user", parts = {{ text = prompt }} })

    local payload = {
        systemInstruction = { parts = {{ text = SYSTEM_INSTRUCTION }} },
        contents = contents,
        generationConfig = {
            temperature = 0.2, responseMimeType = "application/json", maxOutputTokens = 4000
        }
    }

    local response = HttpService:RequestAsync({
        Url = ENDPOINT, Method = "POST",
        Headers = { ["Content-Type"] = "application/json", ["x-goog-api-key"] = apiKey },
        Body = HttpService:JSONEncode(payload)
    })

    if not response.Success then
        local message = "Erro HTTP " .. tostring(response.StatusCode)
        local ok, decoded = pcall(function() return HttpService:JSONDecode(response.Body) end)
        if ok and decoded.error and decoded.error.message then message ..= ": " .. decoded.error.message end
        error(message)
    end

    local data = HttpService:JSONDecode(response.Body)
    local parts = data.candidates and data.candidates[1] and data.candidates[1].content and data.candidates[1].content.parts
    if not parts then error("Resposta vazia do Gemini.") end
    local rawText
    for _, part in ipairs(parts) do if part.text then rawText = part.text break end end
    if not rawText then error("Gemini nao retornou texto.") end

    local result = HttpService:JSONDecode(rawText)
    if type(result) ~= "table" or type(result.reply) ~= "string" then error("Formato de resposta inesperado.") end
    table.insert(history, { role = "user", text = prompt })
    table.insert(history, { role = "model", text = rawText })
    return result
end

local function runInitialScan()
    if busy or apiKey == "" then return end
    busy = true
    status.Text = "Examinando os objetos do Workspace..."
    task.spawn(function()
        local okScan, snapshot, count, scriptCount, truncated = pcall(buildWorkspaceSnapshot)
        if not okScan then
            status.Text = "Nao consegui ler o Workspace: " .. tostring(snapshot)
            busy = false
            return
        end
        lastSnapshot = snapshot
        status.Text = "Leitura concluida: " .. count .. " objetos, " .. scriptCount .. " scripts."
        addMessage("Sistema", "Workspace examinado. Enviando a estrutura ao Gemini...", Color3.fromRGB(55, 60, 80))

        local instruction = "Esta e a primeira inicializacao. Analise a estrutura do jogo que recebeu. Descreva resumidamente o que existe, como o Workspace esta organizado e quais informacoes ainda faltam. Nao proponha acoes ainda."
        local ok, result = pcall(sendToGemini, instruction, true)
        if ok then
            addMessage("Gemini", result.reply, Color3.fromRGB(43, 65, 58))
            initialScanDone = true
            status.Text = truncated and "Analise inicial pronta; leitura limitada. Use Examinar novamente." or "Analise inicial pronta. Pode conversar!"
        else
            addMessage("Erro", tostring(result), Color3.fromRGB(90, 48, 48))
            status.Text = "Falha ao enviar a leitura. Confira API e permissao HTTP."
        end
        busy = false
    end)
end

local function validVector3(value, fallback)
    if type(value) ~= "table" or #value < 3 then return fallback end
    return Vector3.new(tonumber(value[1]) or 0, tonumber(value[2]) or 0, tonumber(value[3]) or 0)
end

local function applyAction(action)
    if type(action) ~= "table" then return false, "Acao invalida." end

    if action.type == "create_part" then
        local part = Instance.new("Part")
        part.Name = tostring(action.name or "GeminiPart"):sub(1, 60)
        part.Size = validVector3(action.size, Vector3.new(4, 1, 4))
        part.Position = validVector3(action.position, Vector3.new(0, 3, 0))
        part.Anchored = action.anchored ~= false
        if type(action.color) == "table" then
            part.Color = Color3.new(
                math.clamp(tonumber(action.color[1]) or 0.5, 0, 1),
                math.clamp(tonumber(action.color[2]) or 0.5, 0, 1),
                math.clamp(tonumber(action.color[3]) or 1, 0, 1)
            )
        end
        part.Parent = Workspace
        return true, "Peca criada: " .. part.Name
    end

    if action.type == "rename_selected" then
        local selected = Selection:Get()
        if #selected == 0 then return false, "Selecione um objeto primeiro." end
        selected[1].Name = tostring(action.name or "Objeto"):sub(1, 60)
        return true, "Objeto renomeado."
    end

    if action.type == "set_selected_property" then
        local selected = Selection:Get()
        if #selected == 0 then return false, "Selecione um objeto primeiro." end
        local allowed = { Anchored = true, CanCollide = true, Transparency = true, Material = true }
        if not allowed[action.property] then return false, "Propriedade nao permitida." end
        local ok, err = pcall(function() selected[1][action.property] = action.value end)
        if not ok then return false, tostring(err) end
        return true, "Propriedade alterada: " .. action.property
    end

    if action.type == "create_script" then
        if action.className ~= "Script" and action.className ~= "LocalScript" then
            return false, "Tipo de script nao permitido."
        end
        local parent
        if action.parent == "ServerScriptService" then
            parent = game:GetService("ServerScriptService")
        elseif action.parent == "StarterPlayerScripts" then
            parent = game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")
        else
            return false, "Destino nao permitido."
        end
        local scriptObject = Instance.new(action.className)
        scriptObject.Name = tostring(action.name or "GeminiScript"):sub(1, 60)
        scriptObject.Source = tostring(action.source or "")
        scriptObject.Parent = parent
        return true, "Script criado: " .. scriptObject.Name
    end

    if action.type == "replace_selected_script" then
        local selected = Selection:Get()
        if #selected == 0 then return false, "Selecione um script primeiro." end
        local target = selected[1]
        if not target:IsA("Script") and not target:IsA("LocalScript") then
            return false, "O objeto selecionado nao e Script/LocalScript."
        end
        target.Source = tostring(action.source or "")
        return true, "Codigo atualizado."
    end

    return false, "Acao desconhecida: " .. tostring(action.type)
end

local function sendMessage()
    if busy then return end
    local message = input.Text
    if message == "" then return end
    apiKey = keyBox.Text:gsub("%s+", "")
    if apiKey == "" then status.Text = "Cole sua chave da API primeiro." return end

    input.Text = ""
    addMessage("Voce", message, Color3.fromRGB(48, 57, 78))
    busy = true
    sendButton.Text = "..."
    status.Text = "Gemini esta pensando..."

    task.spawn(function()
        local wantsRefresh = message:lower():find("explorer", 1, true)
            or message:lower():find("workspace", 1, true)
            or message:lower():find("examinar", 1, true)
            or message:lower():find("atualizar estrutura", 1, true)

        if wantsRefresh then
            local okScan, snapshot = pcall(buildWorkspaceSnapshot)
            if okScan then lastSnapshot = snapshot end
        end

        local ok, result = pcall(sendToGemini, message, wantsRefresh or not initialScanDone)
        if ok then
            addMessage("Gemini", result.reply, Color3.fromRGB(43, 65, 58))
            pendingActions = {}
            if type(result.actions) == "table" then
                for _, action in ipairs(result.actions) do table.insert(pendingActions, action) end
            end
            updateApplyButton()
            status.Text = #pendingActions > 0 and "Alteracoes aguardando sua aprovacao." or "Resposta recebida."
        else
            addMessage("Erro", tostring(result), Color3.fromRGB(90, 48, 48))
            status.Text = "Falha na solicitacao. Confira a chave e a permissao HTTP."
        end
        busy = false
        sendButton.Text = "Enviar"
    end)
end

keyBox.FocusLost:Connect(function()
    apiKey = keyBox.Text:gsub("%s+", "")
    if apiKey ~= "" and not initialScanDone then runInitialScan() end
end)

scanButton.MouseButton1Click:Connect(function()
    apiKey = keyBox.Text:gsub("%s+", "")
    if apiKey == "" then status.Text = "Cole sua chave antes de examinar." return end
    runInitialScan()
end)

sendButton.MouseButton1Click:Connect(sendMessage)
input.FocusLost:Connect(function(enterPressed) if enterPressed then sendMessage() end end)

applyButton.MouseButton1Click:Connect(function()
    if #pendingActions == 0 then status.Text = "Nenhuma alteracao pendente." return end
    local actions = pendingActions
    pendingActions = {}
    updateApplyButton()
    local successCount = 0
    for _, action in ipairs(actions) do
        local ok, message = applyAction(action)
        addMessage(ok and "Aplicado" or "Falhou", message,
            ok and Color3.fromRGB(38, 85, 65) or Color3.fromRGB(90, 48, 48))
        if ok then successCount += 1 end
    end
    status.Text = tostring(successCount) .. " de " .. tostring(#actions) .. " alteracoes aplicadas."
end)

toggleButton.Click:Connect(function() widget.Enabled = not widget.Enabled end)
widget:BindToClose(function() widget.Enabled = false end)

addMessage("Sistema", "Cole sua chave Gemini. Assim que confirmar, vou examinar automaticamente os descendentes do Workspace e enviar a estrutura para analise.", Color3.fromRGB(55, 60, 80))
updateApplyButton()
