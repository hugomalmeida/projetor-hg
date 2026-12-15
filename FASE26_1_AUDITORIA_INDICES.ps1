
# HG.PROJETOR - FASE 26.1
# AUDITORIA DOS INDICES TYPE
# WINDOWS POWERSHELL 5.1
# SOMENTE LEITURA

$ErrorActionPreference = "Stop"

$Base = "C:\plataform-tools"

$Apks = @(
    "$Base\FASE17_APKS\com.jixin.dispatcher\dispatcher.apk",
    "$Base\FASE20_EXTRAIDOS\dispatcher.apk"
)

$Relatorio = "$Base\FASE26_1_AUDITORIA_INDICES.txt"

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Get-ResourceBytes($Path) {

    $Zip = [System.IO.Compression.ZipFile]::OpenRead($Path)

    try {
        $Entry = $Zip.GetEntry("resources.arsc")

        if (!$Entry) {
            throw "resources.arsc ausente: $Path"
        }

        $Stream = $Entry.Open()
        $Memory = New-Object System.IO.MemoryStream

        try {
            $Stream.CopyTo($Memory)
            return ,([byte[]]$Memory.ToArray())
        }
        finally {
            $Stream.Dispose()
            $Memory.Dispose()
        }
    }
    finally {
        $Zip.Dispose()
    }
}

Start-Transcript -Path $Relatorio -Force | Out-Null

try {

    $AllResults = @()

    foreach ($Apk in $Apks) {

        Write-Host ""
        Write-Host "=========================================="
        Write-Host "ARQUIVO: $Apk"
        Write-Host "=========================================="

        [byte[]]$D = Get-ResourceBytes $Apk

        $O = 563944

        $Header = [BitConverter]::ToUInt16($D, $O + 2)
        $Size = [BitConverter]::ToUInt32($D, $O + 4)
        $Count = [BitConverter]::ToUInt32($D, $O + 12)
        $EntriesStart = [BitConverter]::ToUInt32($D, $O + 16)

        $IndexBase = $O + $Header
        $ChunkEnd = $O + $Size
        $DataStart = $O + $EntriesStart

        $NoEntry = 0
        $Plausible = 0
        $Invalid = 0
        $Other = 0

        $Records = New-Object System.Collections.Generic.List[object]

        Write-Host ""
        Write-Host "--- CABECALHO ---"

        "Header: $Header"
        "Size: $Size"
        "EntryCount: $Count"
        "EntriesStart: $EntriesStart"
        "DataStart: $DataStart"
        "ChunkEnd: $ChunkEnd"

        Write-Host ""
        Write-Host "--- CLASSIFICACAO DOS INDICES ---"

        for ($i = 0; $i -lt $Count; $i++) {

            $P = $IndexBase + ($i * 4)

            if ($P + 4 -gt $D.Length) {
                throw "Indice fora do arquivo: $i"
            }

            $V = [BitConverter]::ToUInt32($D, $P)

            $Status = ""

            if ($V -eq [uint32]::MaxValue) {

                $NoEntry++
                $Status = "NO_ENTRY"
            }
            elseif ($V -lt ($Size - $EntriesStart)) {

                $EntryPosition = $DataStart + [long]$V

                if ($EntryPosition + 8 -le $ChunkEnd) {

                    $EntrySize = [BitConverter]::ToUInt16(
                        $D, [int]$EntryPosition
                    )

                    if ($EntrySize -ge 8 -and
                        $EntryPosition + $EntrySize -le $ChunkEnd) {

                        $Plausible++
                        $Status = "CANDIDATO_VALIDO"
                    }
                    else {
                        $Invalid++
                        $Status = "CABECALHO_INVALIDO"
                    }
                }
                else {
                    $Invalid++
                    $Status = "FORA_DO_CHUNK"
                }
            }
            else {

                $Invalid++
                $Status = "OFFSET_FORA_DO_LIMITE"
            }

            $Records.Add([PSCustomObject]@{
                Index = $i
                Raw = ("0x{0:X8}" -f $V)
                Decimal = $V
                Status = $Status
            })
        }

        Write-Host "Total de indices: $Count"
        Write-Host "NO_ENTRY: $NoEntry"
        Write-Host "Candidatos validos: $Plausible"
        Write-Host "Invalidos: $Invalid"

        Write-Host ""
        Write-Host "--- PRIMEIROS 40 INDICES NAO VAZIOS ---"

        $Records |
            Where-Object { $_.Status -ne "NO_ENTRY" } |
            Select-Object -First 40 |
            Format-Table Index,Raw,Decimal,Status -AutoSize

        Write-Host ""
        Write-Host "--- RESUMO DOS STATUS ---"

        $Records |
            Group-Object Status |
            Select-Object Name,Count |
            Format-Table -AutoSize

        $AllResults += [PSCustomObject]@{
            Path = $Apk
            Bytes = $D
            Records = $Records.ToArray()
        }
    }

    Write-Host ""
    Write-Host "=========================================="
    Write-Host "COMPARACAO ORIGINAL X EXTRAIDO"
    Write-Host "=========================================="

    $A = $AllResults[0]
    $B = $AllResults[1]

    $Different = 0

    for ($i = 0; $i -lt $A.Records.Count; $i++) {

        if ($A.Records[$i].Raw -ne $B.Records[$i].Raw) {
            $Different++

            "INDICE DIFERENTE: $i"
            "ORIGINAL: $($A.Records[$i].Raw)"
            "EXTRAIDO: $($B.Records[$i].Raw)"
        }
    }

    Write-Host ""
    "Indices diferentes: $Different"

    Write-Host ""
    Write-Host "=========================================="
    Write-Host "RESULTADO"
    Write-Host "=========================================="

    if ($Different -eq 0) {
        Write-Host "TABELAS IDENTICAS."
    }
    else {
        Write-Host "DIFERENCAS DETECTADAS."
    }

    Write-Host ""
    Write-Host "NENHUM APK FOI MODIFICADO."
}
catch {

    Write-Host ""
    Write-Host "ERRO NA FASE 26.1:"
    Write-Host $_.Exception.Message

    throw
}
finally {

    Stop-Transcript | Out-Null

    Write-Host ""
    Write-Host "Relatorio: $Relatorio"
}
