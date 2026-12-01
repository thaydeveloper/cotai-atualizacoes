# Instala o CotAI no Windows. Abra o PowerShell (tecla Windows, digite PowerShell, Enter), cole e aperte Enter:
#
#   irm https://raw.githubusercontent.com/thaydeveloper/cotai-atualizacoes/main/instalar-windows.ps1 | iex
#
# Baixado pelo PowerShell, o Windows nao marca o CotAI como "baixado da internet": o SmartScreen
# nao bloqueia o "Iniciar CotAI". (Sem acentos neste arquivo: o PowerShell antigo le errado.)
# Para testar: COTAI_ZIP (zip local), COTAI_PASTA, COTAI_CODIGO, COTAI_CHAVE_IA, COTAI_NAO_ABRIR=1,
# COTAI_SEM_ATALHO=1, COTAI_ENDERECO (outro painel).

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$endereco = if ($env:COTAI_ENDERECO) { $env:COTAI_ENDERECO } else { 'https://cotai-licencas.cotai-licencas.workers.dev/baixar' }
$pasta = if ($env:COTAI_PASTA) { $env:COTAI_PASTA } else { Join-Path $env:USERPROFILE 'CotAI' }
$iniciar = Join-Path $pasta 'Iniciar CotAI - Windows.bat'
$arquivoEnv = Join-Path $pasta '.env'

function Abrir-CotAI {
  if (-not $env:COTAI_NAO_ABRIR) { Start-Process -FilePath $iniciar -WorkingDirectory $pasta }
}

Write-Host ''
$jaInstalado = (Test-Path (Join-Path $pasta 'src\main.py')) -or (Test-Path (Join-Path $pasta 'programa\cotai.exe'))
if ($jaInstalado) {
  Write-Host "O CotAI ja esta instalado em $pasta : atualizando e consertando os arquivos do programa."
  Write-Host 'O .env (codigo e chave), as planilhas e a conexao do WhatsApp ficam como estao.'
} else {
  Write-Host "Instalando o CotAI em $pasta ..."
}

# Codigo de cliente (controle de uso): o painel so entrega o CotAI a quem tem um codigo valido.
# Consertando, usa o codigo que ja esta no .env; instalando, pergunta (ou COTAI_CODIGO).
if ($null -ne $env:COTAI_CODIGO) {
  $codigo = $env:COTAI_CODIGO
} elseif ($jaInstalado -and (Test-Path $arquivoEnv)) {
  $achado = Select-String -Path $arquivoEnv -Pattern '^LICENCA=(.*)$' | Select-Object -First 1
  $codigo = if ($achado) { $achado.Matches[0].Groups[1].Value } else { '' }
} else {
  $codigo = Read-Host 'Codigo de cliente do CotAI (ex.: COTAI-ABCD-2345; Enter se ainda nao tiver)'
}
$codigo = "$codigo".ToUpper() -replace '[^A-Z0-9-]', ''

# Identificador do computador (o mesmo que o CotAI calcula), para o painel conferir se o acesso vale.
$maquina = ''
try {
  $guid = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Cryptography' -Name MachineGuid -ErrorAction Stop).MachineGuid
  if ($guid) {
    $bytes = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes("cotai-pc:$guid"))
    $maquina = (($bytes | ForEach-Object { $_.ToString('x2') }) -join '').Substring(0, 32)
  }
} catch { }

$temporaria = Join-Path ([IO.Path]::GetTempPath()) ('cotai-' + [guid]::NewGuid())
New-Item -ItemType Directory -Path $temporaria | Out-Null
try {
  $arquivo = Join-Path $temporaria 'CotAI.zip'
  if ($env:COTAI_ZIP) {
    Copy-Item $env:COTAI_ZIP $arquivo   # zip local (so para testar)
  } else {
    # O pacote compilado do Windows (CotAI-win32.zip) ou, se ainda nao houver, o interpretado (CotAI.zip).
    Write-Host 'Baixando o CotAI...'
    $baixou = $false
    foreach ($nome in @('CotAI-win32.zip', 'CotAI.zip')) {
      try {
        Invoke-WebRequest -Uri "$endereco/${nome}?codigo=$codigo&maquina=$maquina" -OutFile $arquivo -UseBasicParsing
        $baixou = $true; break
      } catch { }
    }
    if (-not $baixou) {
      Write-Host ''
      Write-Host 'Nao consegui baixar o CotAI. Confira o codigo de cliente (LICENCA) com o suporte do CotAI e tente de novo.'
      throw 'nao consegui baixar o CotAI'
    }
  }
  Expand-Archive -Path $arquivo -DestinationPath $temporaria -Force
  if (-not ((Test-Path (Join-Path $temporaria 'CotAI\src\main.py')) -or (Test-Path (Join-Path $temporaria 'CotAI\programa\cotai.exe')))) { throw 'o pacote do CotAI veio incompleto; tente de novo' }
  if ($jaInstalado) {
    # So os arquivos do programa: o pacote nao traz .env, planilhas, historico nem a sessao do WhatsApp
    Copy-Item (Join-Path $temporaria 'CotAI\*') $pasta -Recurse -Force
  } else {
    $mae = Split-Path $pasta -Parent
    if ($mae) { New-Item -ItemType Directory -Force -Path $mae | Out-Null }
    Move-Item (Join-Path $temporaria 'CotAI') $pasta
  }
} finally {
  Remove-Item $temporaria -Recurse -Force -ErrorAction SilentlyContinue
}
# Se algum arquivo tiver a marca "baixado da internet", ela sai
Get-ChildItem $pasta -Recurse -File | Unblock-File
# Versao compilada: o programa fica num executavel (programa\cotai.exe); o codigo em src\, se tiver
# vindo de uma instalacao interpretada, sai para nao ficar legivel.
if (Test-Path (Join-Path $pasta 'programa\cotai.exe')) { Remove-Item (Join-Path $pasta 'src') -Recurse -Force -ErrorAction SilentlyContinue }

# Grava o codigo no .env (perguntado la em cima)
if (-not (Test-Path $arquivoEnv)) { Copy-Item (Join-Path $pasta '.env.example') $arquivoEnv }
if ($codigo) {
  $semBom = New-Object System.Text.UTF8Encoding $false
  $texto = [IO.File]::ReadAllText($arquivoEnv)
  if ($texto -match '(?m)^LICENCA=') { $texto = $texto -replace '(?m)^LICENCA=.*$', "LICENCA=$codigo" }
  else { $texto += "`r`n# Codigo de cliente do CotAI (controle de uso)`r`nLICENCA=$codigo`r`n" }
  [IO.File]::WriteAllText($arquivoEnv, $texto, $semBom)
}

# Chave da IA (Anthropic) do proprio cliente: com ela, toda lista passa pela revisao da IA antes da planilha
if ($null -ne $env:COTAI_CHAVE_IA) { $chave = $env:COTAI_CHAVE_IA }
elseif ($jaInstalado) { $chave = '' }  # consertando: a chave que ja estava no .env fica
else {
  $segura = Read-Host 'Chave da IA da Anthropic (comeca com sk-ant-; Enter para pular)' -AsSecureString
  $chave = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($segura))
}
$chave = "$chave" -replace '[^A-Za-z0-9_-]', ''
if ($chave) {
  $semBom = New-Object System.Text.UTF8Encoding $false
  $texto = [IO.File]::ReadAllText($arquivoEnv)
  $texto = $texto -replace '(?m)^ANTHROPIC_API_KEY=.*$', "ANTHROPIC_API_KEY=$chave"
  $texto = $texto -replace '(?m)^IA_LEITURA=.*$', 'IA_LEITURA=sim'
  [IO.File]::WriteAllText($arquivoEnv, $texto, $semBom)
}

# Atalho na Area de Trabalho
if (-not $env:COTAI_SEM_ATALHO) {
  $mesa = [Environment]::GetFolderPath('Desktop')
  $atalho = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $mesa 'Iniciar CotAI.lnk'))
  $atalho.TargetPath = $iniciar
  $atalho.WorkingDirectory = $pasta
  $atalho.Save()
}

Write-Host ''
Write-Host "Pronto! O CotAI esta em $pasta."
Write-Host 'Para ligar: dois cliques em "Iniciar CotAI" na Area de Trabalho. Ligando agora pela primeira vez...'
Abrir-CotAI
