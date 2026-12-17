-- PATCH v0.3: BOTAO DE DITADO PARA GEMINI ASSISTANT
-- Este trecho deve ser integrado ao GeminiAssistant_Rustudio_v0.2.lua.
-- O botao foca a caixa de mensagem; o teclado Android pode mostrar seu microfone
-- de ditado. O plugin nao grava audio nem acessa o microfone diretamente.

-- 1) Depois da criacao de `input` e antes da criacao de `sendButton`,
--    ajuste a largura da caixa de mensagem:
input.Size = UDim2.new(1, -58, 0, 48)

-- 2) Logo depois, crie o botao:
local micButton = make("TextButton", {
    Position = UDim2.new(1, -48, 1, -105),
    Size = UDim2.fromOffset(38, 48),
    BackgroundColor3 = Color3.fromRGB(75, 85, 115),
    TextColor3 = Color3.new(1, 1, 1),
    Text = "🎙",
    TextSize = 18,
    Font = Enum.Font.GothamBold
}, root)

-- 3) Junto dos outros eventos (perto de sendButton.MouseButton1Click):
micButton.MouseButton1Click:Connect(function()
    input:CaptureFocus()
    status.Text = "Use o microfone do teclado Android para ditar sua mensagem."
end)

-- Observacao:
-- Este e um complemento, nao um plugin completo. Mantenha o restante do v0.2.
-- Se o teclado do aparelho nao mostrar ditado, ative a entrada por voz
-- nas configuracoes do teclado Android. A disponibilidade depende do teclado.
