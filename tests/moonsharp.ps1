# Executa, em ordem, os .lua de uma pasta no MoonSharp que vem com o Tabletop Simulator.
# Chamado por run_real.py --moonsharp. So le a DLL do jogo; nao abre nem altera nada.
param([string]$Dll, [string]$Pasta)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -Path $Dll
$script = [MoonSharp.Interpreter.Script]::new([MoonSharp.Interpreter.CoreModules]::Preset_Complete)
$script.Options.DebugPrint = [Action[string]] { param($texto) [Console]::WriteLine($texto) }
foreach ($arquivo in Get-ChildItem -LiteralPath $Pasta -Filter *.lua | Sort-Object Name) {
    try {
        [void]$script.DoString([IO.File]::ReadAllText($arquivo.FullName), $null, $arquivo.Name.Substring(4))
    } catch {
        $e = $_.Exception
        while ($e.InnerException) { $e = $e.InnerException }
        $texto = if ($e.PSObject.Properties['DecoratedMessage'] -and $e.DecoratedMessage) { $e.DecoratedMessage } else { $e.Message }
        [Console]::WriteLine("ERRO: $texto")
        exit 1
    }
}
exit 0
