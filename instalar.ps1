# instalar.ps1 - comando de instalacion para Windows. Solo ASCII; compatible con Windows PowerShell 5.1.
#
#   irm <direccion>/instalar.ps1 | iex
#
# No pide permisos de administrador y no toca el PATH de todo el computador. Todo queda dentro de una carpeta,
# salvo dos cosas. Cuatro accesos con su icono (se apagan con OFICINA_SIN_ACCESOS): uno en la
# carpeta Inicio, que arranca Guardian Estudio solo al prender el computador, y "Guardian Estudio" en el
# Escritorio, en el menu Inicio y dentro de la propia carpeta. Y la ruta de
# busqueda de la cuenta (la variable Path del usuario, que Windows guarda en su registro, HKCU\Environment): al
# final se le agregan las carpetas de sistema\bin de Guardian Estudio, para lo que corre sin la configuracion de una
# carpeta (se apaga con OFICINA_SIN_RUTA; lo explica PRIVACIDAD.md).
# Hace lo minimo: revisa el computador, baja el Node oficial fijado y compara su suma, baja el manifiesto y
# su firma, comprueba el sello con ese Node, baja el paquete y compara su suma, lo abre en una carpeta de
# paso y le entrega el control al guion de Node del propio paquete (sistema/instalar.mjs), que hace el resto.
# Volver a pegar el comando repara. Nunca toca las carpetas config ni marcas.
#
# Opciones (variables de entorno; se ponen antes de pegar el comando):
#   $env:OFICINA_DIR         = 'C:\GuardianEstudio'  donde instalar (sin ella, la carpeta GuardianEstudio de tu usuario)
#   $env:OFICINA_ORIGEN      = 'https://...'   de donde bajar el paquete: una direccion https o una carpeta
#   $env:OFICINA_NODE_DE     = 'C:\descargas'  de donde tomar el zip oficial de Node: direccion https o carpeta
#   $env:OFICINA_SIN_ABRIR   = '1'             no abre Claude al terminar
#   $env:OFICINA_SIN_ACCESOS = '1'             no crea el inicio automatico con el computador ni los accesos del Escritorio y del menu Inicio
#   $env:OFICINA_ACCESOS_DIR = 'C:\carpeta'    deja esos accesos en otra carpeta
#   $env:OFICINA_SIN_MOTOR   = '1'             no arranca el motor al terminar
#   $env:OFICINA_SIN_NIVEL_2 = '1'             no instala todavia los editores de video y de imagenes
#   $env:OFICINA_SIN_RUTA    = '1'             no agrega sistema\bin a la ruta de busqueda de la cuenta
#
# Este archivo es una plantilla: instalador/empaquetar.mjs le pone la direccion, las llaves raiz, el Node
# fijado y el comprobador del sello. Sin pasar por el empaquetador no instala nada.
& {
  $ErrorActionPreference = 'Stop'
  $ProgressPreference = 'SilentlyContinue'
  $global:OFICINA_RESULTADO = 'fallo'

  # Lo que fija cada publicacion.
  $Producto = 'Guardian Estudio'
  $OrigenFijo = 'https://go-digitals.github.io/guardian-estudio'
  $LlavesRaiz = '5OPoZXa38HZuQEXa5COZQLS81XjG+drdb+VMOc1l50M=,N1PAvkh4SWgqGua9pize4z3pGG+zfPKtXJwZlP7FNHs='
  $AutorizacionMinima = '1'
  $MinimoNumero = '7'
  $Retiradas = ''
  $NodeVersion = '24.22.3'
  $NodeArchivo = 'node-v24.22.3-win-x64.zip'
  $NodeSuma = 'e612af99f626ab415ea225af6bce5c971feb448cb5cae250bb1c3fa50c5f7d9f'
  $NodeDeFijo = 'https://nodejs.org/dist/v24.22.3'

  # En un equipo con PowerShell restringido casi nada de lo que sigue esta permitido: se dice antes de empezar.
  if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Host '[X] Este equipo tiene PowerShell restringido por su organizacion y no deja instalar.'
    Write-Host '    Que hacer: usa un computador personal, o pide a quien administra este equipo que lo permita.'
    return
  }

  # Las tildes van escritas como \u00f3 porque este archivo solo puede llevar letras sin tilde.
  function T([string]$texto) { return [regex]::Unescape($texto) }
  $Producto = T $Producto
  function Decir([string]$texto, [string]$resto = '') { Write-Host ((T $texto) + $resto) }
  function Suma([string]$archivo) { return (Get-FileHash -Algorithm SHA256 -LiteralPath $archivo).Hash.ToLower() }
  function Quitar([string]$ruta) {
    if (Test-Path -LiteralPath $ruta) { Remove-Item -LiteralPath $ruta -Recurse -Force -ErrorAction SilentlyContinue }
  }
  # Una carpeta con barra final y espacios rompe los datos que se le pasan a Node en PowerShell 5.1 (la barra
  # se come la comilla de cierre): se quita la barra, sin dejar en blanco la raiz de una unidad.
  function SinBarraFinal([string]$ruta) {
    $r = $ruta.TrimEnd('\')
    if ($r -match '^[A-Za-z]:$') { $r = $r + '\.' }
    return $r
  }
  # Restos de un comando que se corto: carpetas de paso cuyo proceso ya no existe.
  function QuitarRestos([string]$carpeta) {
    if (-not (Test-Path -LiteralPath $carpeta)) { return }
    foreach ($e in @(Get-ChildItem -LiteralPath $carpeta -Force -ErrorAction SilentlyContinue)) {
      $m = [regex]::Match($e.Name, '(?:\.(\d{1,9})\.paso|^paso-(\d{1,9}))$')
      if (-not $m.Success) { continue }
      $num = $m.Groups[1].Value
      if (-not $num) { $num = $m.Groups[2].Value }
      $vivo = $null -ne (Get-Process -Id ([int]$num) -ErrorAction SilentlyContinue)
      if ((-not $vivo) -or ([int]$num -eq $PID)) { Quitar $e.FullName }
    }
  }

  $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
  $curl = Join-Path $env:SystemRoot 'System32\curl.exe'

  # Trae un archivo desde una direccion https o desde una carpeta. Devuelve si quedo en el disco.
  function Traer([string]$base, [string]$nombre, [string]$destino) {
    if (Test-Path -LiteralPath $destino) { Remove-Item -LiteralPath $destino -Force }
    if ($base -match '^https://') {
      $direccion = $base.TrimEnd('/') + '/' + $nombre
      $bajado = $false
      if (Test-Path -LiteralPath $curl) {
        & $curl --proto '=https' --tlsv1.2 -fL --retry 3 -sS -o $destino $direccion
        $bajado = ($LASTEXITCODE -eq 0)
      }
      if (-not $bajado) {
        try { Invoke-WebRequest -UseBasicParsing -Uri $direccion -OutFile $destino } catch { }
      }
    } elseif ($base -match '^[a-zA-Z][a-zA-Z0-9+.-]*://') {
      throw (T 'El origen tiene que ser una direcci\u00f3n https o una carpeta.')
    } else {
      $fuente = Join-Path $base $nombre
      if (Test-Path -LiteralPath $fuente) { Copy-Item -LiteralPath $fuente -Destination $destino -Force }
    }
    if (-not (Test-Path -LiteralPath $destino)) { return $false }
    return ((Get-Item -LiteralPath $destino).Length -gt 0)
  }

  $raizAnterior = $env:OFICINA_RAIZ
  $paso = $null
  $candado = $null
  $sistema = $null
  try {
    Write-Host ''
    Decir 'Instalando ' ($Producto + ' ...')

    # ---------- 1. Revision previa ----------
    if ($LlavesRaiz.StartsWith('@@') -or -not $LlavesRaiz) {
      throw (T 'Este comando no trae la llave de quien publica: no pas\u00f3 por el empaquetador. Usa el comando de la p\u00e1gina oficial.')
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    if (-not [Environment]::Is64BitOperatingSystem) { throw (T 'Se necesita Windows de 64 bits.') }
    $build = [Environment]::OSVersion.Version.Build
    if ($build -lt 17763) { throw (T 'Se necesita Windows 10 (versi\u00f3n 1809) o posterior. Actualiza Windows y vuelve a intentar.') }
    if (-not (Test-Path -LiteralPath $tar)) { throw (T 'A este Windows le falta su programa para abrir archivos comprimidos (tar.exe). Actualiza Windows y vuelve a intentar.') }

    $origen = $OrigenFijo
    if ($env:OFICINA_ORIGEN) { $origen = $env:OFICINA_ORIGEN }
    if ($origen -match 'PENDIENTE' -or $origen -match '\.invalid') {
      throw (T 'Este comando todav\u00eda no tiene de d\u00f3nde bajar el paquete: el producto no se ha publicado.')
    }
    if ($origen -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://') { $origen = SinBarraFinal ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($origen)) }

    # La carpeta: corta, sin espacios ni tildes, y fuera de las nubes que sincronizan archivos.
    $raiz = $env:OFICINA_DIR
    if (-not $raiz) {
      if ($env:USERPROFILE -match '[^\x21-\x7E]') { $raiz = Join-Path $env:SystemDrive 'GuardianEstudio' } else { $raiz = Join-Path $env:USERPROFILE 'GuardianEstudio' }
    }
    $raiz = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($raiz).TrimEnd('\')
    # Lo que se le dice a la persona para elegir otra carpeta: la linea exacta que tiene que pegar.
    $otraCarpeta = T ' Pega primero esta l\u00ednea y despu\u00e9s el comando otra vez:  $env:OFICINA_DIR = ''C:\\GuardianEstudio'''
    foreach ($nube in @($env:OneDrive, $env:OneDriveConsumer, $env:OneDriveCommercial)) {
      if ($nube -and $raiz.StartsWith($nube, [StringComparison]::OrdinalIgnoreCase)) {
        throw ((T 'La carpeta elegida est\u00e1 dentro de OneDrive, que cambia los archivos mientras se trabaja. Hay que elegir una carpeta fuera de OneDrive.') + $otraCarpeta)
      }
    }
    if ($raiz -match '\\(OneDrive[^\\]*|Dropbox|Google Drive|GoogleDrive|iCloudDrive)(\\|$)') {
      throw ((T 'La carpeta elegida est\u00e1 dentro de una nube que sincroniza archivos. Hay que elegir otra.') + $otraCarpeta)
    }
    # Letras que este Windows no sabe pasarle a sus propias herramientas (un emoji, letras griegas en un Windows
    # en espanol): tar.exe y otras fallarian mas adelante con un error que no lo explica.
    $ansi = [Text.Encoding]::Default
    if ($ansi.GetString($ansi.GetBytes($raiz)) -ne $raiz) {
      throw ((T 'El nombre de la carpeta tiene letras o s\u00edmbolos (por ejemplo un emoji) que algunas herramientas de este Windows no saben leer. Hay que elegir una carpeta con un nombre sencillo.') + $otraCarpeta)
    }
    # Corchetes o llaves en la ruta: van en las reglas de permisos de cada carpeta y la app los lee como comodines.
    if ($raiz -match '[\[\]{}]') {
      throw ((T 'El nombre de la carpeta tiene corchetes o llaves, que la app de Claude lee como comodines en sus permisos. Hay que elegir una carpeta sin ellos.') + $otraCarpeta)
    }
    # Una instalacion no va dentro de otra (una sesion hereda las reglas de las carpetas de arriba). Se revisa antes
    # de escribir nada.
    $arriba = Split-Path -Parent $raiz
    while ($arriba) {
      if ((Test-Path -LiteralPath (Join-Path $arriba 'sistema\actual.json')) -or (Test-Path -LiteralPath (Join-Path $arriba 'sistema\versiones'))) {
        throw ((T 'La carpeta elegida est\u00e1 dentro de otra instalaci\u00f3n de Guardian Estudio (') + $arriba + (T '). Hay que elegir una carpeta aparte.') + $otraCarpeta)
      }
      $siguiente = Split-Path -Parent $arriba
      if ($siguiente -eq $arriba) { break }
      $arriba = $siguiente
    }
    # Una carpeta que ya tiene otras cosas y no es una instalacion no se toca (ahi se pisaria algun archivo de la persona).
    if (Test-Path -LiteralPath $raiz -PathType Leaf) {
      throw ((T 'La ruta elegida para Guardian Estudio es un archivo, no una carpeta.') + $otraCarpeta)
    }
    if (Test-Path -LiteralPath $raiz) {
      $esOficina = (Test-Path -LiteralPath (Join-Path $raiz 'sistema\versiones')) -or (Test-Path -LiteralPath (Join-Path $raiz 'sistema\actual.json')) -or ((Test-Path -LiteralPath (Join-Path $raiz 'hacer.mjs')) -and (Test-Path -LiteralPath (Join-Path $raiz 'marcas')))
      $ajenos = @(Get-ChildItem -LiteralPath $raiz -Force | Where-Object { @('sistema', 'marcas', 'config') -notcontains $_.Name })
      if ($ajenos.Count -gt 0 -and -not $esOficina) {
        throw ((T 'La carpeta elegida ya tiene otras cosas adentro y no es una instalaci\u00f3n de Guardian Estudio. Hay que elegir una carpeta nueva o vac\u00eda.') + $otraCarpeta)
      }
      if (Test-Path -LiteralPath (Join-Path $raiz 'sistema') -PathType Leaf) {
        throw ((T 'Dentro de la carpeta elegida, sistema es un archivo y no una carpeta.') + $otraCarpeta)
      }
    }
    $conEspacios = 'false'
    if ($raiz -match '[^\x21-\x7E]') {
      $conEspacios = 'true'
      Decir '  Aviso: la carpeta tiene espacios o tildes en su ruta. Algunas herramientas de audio y video pueden fallar; es mejor una ruta sin ellos: ' $raiz
    }
    $libreGb = -1
    try {
      $unidad = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($raiz))
      $libreGb = [math]::Floor($unidad.AvailableFreeSpace / 1GB)
    } catch { }
    if ($libreGb -ge 0 -and $libreGb -lt 1) { throw (T 'No hay espacio en el disco: se necesita al menos 1 GB libre para empezar, y unos 6 GB para Guardian Estudio completo.') }
    if ($libreGb -ge 0 -and $libreGb -lt 6) { Decir ('  Aviso: quedan ' + $libreGb + ' GB libres. Guardian Estudio completo, con el editor de video, necesita unos 6 GB.') }
    $sac = 'sin dato'
    try {
      $politica = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction Stop
      $valor = $politica.VerifiedAndReputablePolicyState
      if ($valor -eq 1) { $sac = 'activo' } elseif ($valor -eq 2) { $sac = 'evaluacion' } elseif ($valor -eq 0) { $sac = 'apagado' }
    } catch { }
    if ($sac -eq 'activo') {
      Decir '  Aviso: Windows tiene activo Smart App Control, que bloquea programas sin firma. El estratega y Guardian Estudio van a funcionar; el editor de video no va a poder hacer videos.'
      Decir '  El estratega tambi\u00e9n queda listo, pero Windows no le deja usar la lectura p\u00fablica de TikTok: sus n\u00fameros van a llegar por la conexi\u00f3n oficial.'
    }
    Decir '[1/5] Computador revisado. Carpeta: ' $raiz

    # >>> permisos de la carpeta
    # La carpeta de Guardian Estudio es solo de quien la instala (y de Windows: SYSTEM y Administradores), por su numero de
    # cuenta (SID), que no depende del idioma. Una carpeta nueva en la raiz de un disco (C:\GuardianEstudio, D:\GuardianEstudio) hereda
    # que cualquier otra cuenta del computador la pueda cambiar, y el programa de Guardian Estudio corre como la persona.
    # Una carpeta que ya existe y es de otra cuenta no se usa: su duenio podria volver a abrirla.
    # Tres casos que no son eso y se dicen como son (segunda revision de la base): un disco sin permisos ni enlaces de
    # carpeta (exFAT, FAT32), una carpeta de una cuenta que ya no existe en este computador, y una instalacion hecha
    # desde una ventana de administrador que se repara desde una normal.
    $formato = ''
    try { $formato = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($raiz))).DriveFormat } catch { }
    if ($formato -and @('NTFS', 'ReFS') -notcontains $formato) {
      throw ((T 'La carpeta elegida est\u00e1 en un disco ') + $formato + (T ' (como el de muchas memorias USB y discos externos): ah\u00ed no se pueden poner las librer\u00edas que comparten tus marcas ni dejar la carpeta solo para tu cuenta. Hay que elegir una carpeta en un disco del computador, como C:.') + $otraCarpeta)
    }
    New-Item -ItemType Directory -Force -Path $raiz | Out-Null
    $yo = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $duenio = (Get-Acl -LiteralPath $raiz).GetOwner([System.Security.Principal.SecurityIdentifier]).Value
    if (@($yo, 'S-1-5-18', 'S-1-5-32-544') -notcontains $duenio) {
      # De una cuenta que ya no existe en este computador (Windows reinstalado, un disco de otro computador): nadie de
      # aqui la puede usar como duenia. Se pasa a quien instala; si Windows no lo deja, se dice como.
      $existe = $true
      try { [void](New-Object System.Security.Principal.SecurityIdentifier($duenio)).Translate([System.Security.Principal.NTAccount]) } catch { $existe = $false }
      if ($existe) { throw ((T 'La carpeta elegida es de otra cuenta de este computador: Guardian Estudio no se puede instalar ah\u00ed.') + $otraCarpeta) }
      & (Join-Path $env:SystemRoot 'System32\icacls.exe') $raiz '/setowner' ('*' + $yo) | Out-Null
      if ($LASTEXITCODE -ne 0) { throw ((T 'La carpeta elegida es de una cuenta que ya no existe en este computador (de antes de reinstalar Windows, o de otro computador). Para pasarla a tu nombre, Windows pide permiso de administrador una vez: abre PowerShell como administrador y pega el comando otra vez.') + $otraCarpeta) }
    }
    & (Join-Path $env:SystemRoot 'System32\icacls.exe') $raiz '/inheritance:r' '/grant:r' ('*' + $yo + ':(OI)(CI)F') '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' '/remove:g' '*S-1-1-0' '*S-1-5-11' '*S-1-5-32-545' '*S-1-5-4' '*S-1-5-32-546' '*S-1-5-7' '*S-1-3-0' '*S-1-3-1' | Out-Null
    if ($LASTEXITCODE -ne 0) {
      # Una instalacion que se hizo desde una ventana de administrador (su duenio es el grupo Administradores) y se repara
      # desde una normal: Windows no deja cambiar sus permisos sin ese permiso. Se repara igual y se dice como cerrarla
      # (el diagnostico tambien lo dice).
      if ((Test-Path -LiteralPath (Join-Path $raiz 'sistema\versiones')) -and $duenio -eq 'S-1-5-32-544') {
        Write-Host (T '  Aviso: Guardian Estudio se instal\u00f3 en esta carpeta como administrador y desde esta ventana Windows no deja dejarla solo para tu cuenta. La reparo igual; para cerrarla, pega el comando una vez en PowerShell abierto como administrador.')
      } else {
        throw ((T 'No pude dejar la carpeta de Guardian Estudio solo para tu cuenta de Windows.') + $otraCarpeta)
      }
    }
    # <<< permisos de la carpeta

    $sistema = Join-Path $raiz 'sistema'
    $descargas = Join-Path $sistema 'descargas'
    New-Item -ItemType Directory -Force -Path $descargas | Out-Null
    # Una sola ventana a la vez instalando en esta carpeta: este candado lo tiene abierto quien instala.
    try {
      $candado = [IO.File]::Open((Join-Path $sistema 'comando.candado'), [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    } catch {
      throw (T 'Ya hay otra ventana instalando Guardian Estudio en esta carpeta. Espera a que termine; si la cerraste, vuelve a pegar el comando en un minuto.')
    }
    QuitarRestos $descargas
    QuitarRestos (Join-Path $sistema 'node')

    # ---------- 2. El Node oficial fijado ----------
    $dirNode = Join-Path $sistema ('node\v' + $NodeVersion)
    $node = Join-Path $dirNode 'node.exe'
    $versionDeNode = ''
    if (Test-Path -LiteralPath $node) { try { $versionDeNode = (& $node --version) } catch { } }
    if ($versionDeNode -ne ('v' + $NodeVersion)) {
      $nodeDe = $NodeDeFijo
      if ($env:OFICINA_NODE_DE) { $nodeDe = $env:OFICINA_NODE_DE }
      if ($nodeDe -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://') { $nodeDe = SinBarraFinal ($ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($nodeDe)) }
      $zip = Join-Path $descargas $NodeArchivo
      if (-not ((Test-Path -LiteralPath $zip) -and ((Suma $zip) -eq $NodeSuma))) {
        if (-not (Traer $nodeDe $NodeArchivo $zip)) { throw (T 'No se pudo bajar Node. Revisa tu conexi\u00f3n a internet y vuelve a pegar el comando.') }
        if ((Suma $zip) -ne $NodeSuma) {
          Quitar $zip
          throw (T 'El archivo de Node que lleg\u00f3 no es el oficial (su suma no coincide). Puede ser la red o un antivirus. Vuelve a intentar.')
        }
      }
      $pasoNode = $dirNode + '.' + $PID + '.paso'
      Quitar $pasoNode
      New-Item -ItemType Directory -Force -Path $pasoNode | Out-Null
      & $tar -xf $zip -C $pasoNode --strip-components 1
      if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath (Join-Path $pasoNode 'node.exe'))) {
        Quitar $pasoNode
        throw (T 'No se pudo abrir el archivo de Node. Puede faltar espacio en el disco o haberlo borrado un antivirus.')
      }
      # La carpeta de Node que ya estaba (sin node.exe, o con uno que no responde) se quita antes: si quedara,
      # Move-Item meteria la nueva DENTRO de ella y node.exe seguiria faltando.
      if (Test-Path -LiteralPath $dirNode) {
        Quitar $dirNode
        if (Test-Path -LiteralPath $dirNode) {
          Quitar $pasoNode
          throw (T 'No se pudo cambiar la carpeta de Node: otro programa la est\u00e1 usando. Cierra Claude y la p\u00e1gina de Guardian Estudio y vuelve a pegar el comando.')
        }
      }
      $movido = $false
      for ($i = 1; $i -le 5 -and -not $movido; $i++) {
        try { Move-Item -LiteralPath $pasoNode -Destination $dirNode; $movido = $true } catch { Start-Sleep -Milliseconds (400 * $i) }
      }
      if (-not $movido) { Quitar $pasoNode; throw (T 'No se pudo dejar Node en su carpeta: otro programa la est\u00e1 usando. Cierra Claude y vuelve a intentar.') }
      Quitar $zip
      $versionDeNode = ''
      try { $versionDeNode = (& $node --version) } catch { }
    }
    if ($versionDeNode -ne ('v' + $NodeVersion)) {
      throw (T 'Node qued\u00f3 en el disco pero este equipo no lo deja correr (puede bloquearlo un antivirus o una regla de la organizaci\u00f3n).')
    }
    Decir '[2/5] Node ' ($NodeVersion + ' listo (oficial, suma comprobada).')

    # ---------- 3. El manifiesto y su sello ----------
    $paso = Join-Path $descargas ('paso-' + $PID)
    Quitar $paso
    New-Item -ItemType Directory -Force -Path $paso | Out-Null
    $manifiesto = Join-Path $paso 'manifiesto.json'
    $firma = Join-Path $paso 'manifiesto.firma.json'
    if (-not (Traer $origen 'manifiesto.json' $manifiesto)) { throw (T 'No se pudo bajar la lista del paquete (manifiesto.json). Revisa tu conexi\u00f3n a internet y vuelve a intentar.') }
    if (-not (Traer $origen 'manifiesto.firma.json' $firma)) { throw (T 'No se pudo bajar la firma del paquete. Revisa tu conexi\u00f3n a internet y vuelve a intentar.') }
    $comprobador = Join-Path $paso 'comprobar-sello.mjs'
    $codigoDelComprobador = @'
// El sello del paquete: c\u00f3mo se comprueba que lo que se va a instalar lo public\u00f3 quien deb\u00eda, que no fue
// cambiado por el camino, que no est\u00e1 vencido ni retirado y que no es m\u00e1s viejo que lo ya instalado.
//
// Este archivo no importa nada del programa (solo lo que trae Node): el instalador lo copia tal cual dentro
// del comando de instalaci\u00f3n, para comprobar el sello ANTES de confiar en ning\u00fan otro archivo del paquete.
// Por eso mismo no puede usar nada fuera de la biblioteca de Node.
//
// Dos llaves (plano 18.26):
//   - la llave RA\u00cdZ, guardada fuera de l\u00ednea, solo firma \u00abautorizaciones\u00bb: un texto corto que dice cu\u00e1l es la
//     llave de publicaci\u00f3n vigente, su n\u00famero y hasta cu\u00e1ndo vale;
//   - la llave de PUBLICACI\u00d3N firma cada manifiesto.
// Quien instala solo conoce las llaves ra\u00edz p\u00fablicas (van dentro del comando y dentro del propio paquete).
//
// Tres archivos por versi\u00f3n publicada:
//   manifiesto.json        { formato, producto, canal, version, numero, publicado, vence, retiradas[],
//                            paquete: { archivo, bytes, sha256 }, archivos: { "ruta": { sha256, bytes } },
//                            descargas: [ { nombre, plataforma, version, url | archivo, sha256, bytes, \u2026 } ] }
//   manifiesto.firma.json  { formato, algoritmo: "ed25519", firma,
//                            autorizacion: { texto, firma, raiz } }      (texto = JSON con llave_publicacion,
//                                                                         numero, desde y vence)
//   oficina-<version>.tar.gz
//
// Uso desde el comando de instalaci\u00f3n (imprime \u00abclave=valor\u00bb, una por l\u00ednea, y sale con 0; si algo falla, 1):
//   node sello.mjs verificar --manifiesto <archivo> --firma <archivo> --raices <llave,llave> [--minimo-autorizacion N]
import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

export const FORMATO_DE_SELLO = 1;
const DIA = 24 * 3600 * 1000;
// Cu\u00e1nto puede ir adelantada la fecha de un manifiesto respecto al reloj de este computador sin sospechar.
const HOLGURA_DE_RELOJ = 2 * DIA;

// Un error con el mensaje para la persona, el paso para arreglarlo y un c\u00f3digo fijo (la misma forma que
// ErrorClaro de nucleo/comun.mjs, que aqu\u00ed no se puede importar).
export class ErrorDeSello extends Error {
  constructor(mensaje, queHacer = "", codigo = "sello_invalido") {
    super(mensaje);
    this.queHacer = queHacer;
    this.codigo = codigo;
  }
}

const NO_INSTALES = "No instales este paquete. Vuelve a pegar el comando de instalaci\u00f3n desde la p\u00e1gina oficial; si se repite, avisa a quien te lo comparti\u00f3.";

// ---------- Llaves y firmas ----------

// Una llave p\u00fablica ed25519 son 32 bytes; viajan en base64 (44 letras). Node la pide con su envoltorio est\u00e1ndar.
const ENVOLTORIO_PUBLICA = Buffer.from("302a300506032b6570032100", "hex");

export function llavePublica(base64) {
  const texto = String(base64 ?? "").trim();
  const cruda = /^[A-Za-z0-9+/]{43}=$/.test(texto) ? Buffer.from(texto, "base64") : Buffer.alloc(0);
  if (cruda.length !== 32) throw new ErrorDeSello("Una de las llaves del sello est\u00e1 mal escrita.", NO_INSTALES, "llave_mal_escrita");
  return crypto.createPublicKey({ key: Buffer.concat([ENVOLTORIO_PUBLICA, cruda]), format: "der", type: "spki" });
}

// \u00bfEsa firma (base64) es de esa llave p\u00fablica (base64) sobre esos bytes exactos?
export function firmaValida(datos, firmaBase64, publicaBase64) {
  try {
    const firma = Buffer.from(String(firmaBase64 ?? "").trim(), "base64");
    if (firma.length !== 64) return false;
    return crypto.verify(null, Buffer.isBuffer(datos) ? datos : Buffer.from(String(datos), "utf8"), llavePublica(publicaBase64), firma);
  } catch {
    return false;
  }
}

export const sha256 = (datos) => crypto.createHash("sha256").update(datos).digest("hex");

// La suma de un archivo, le\u00eddo por trozos (sirve para archivos de cientos de megas).
export function sha256DeArchivo(archivo) {
  const suma = crypto.createHash("sha256");
  const trozo = Buffer.allocUnsafe(1024 * 1024);
  const fd = fs.openSync(archivo, "r");
  try {
    for (;;) {
      const leidos = fs.readSync(fd, trozo, 0, trozo.length, null);
      if (leidos <= 0) break;
      suma.update(trozo.subarray(0, leidos));
    }
  } finally {
    fs.closeSync(fd);
  }
  return suma.digest("hex");
}

// ---------- Nombres de archivo que no pueden salirse de su carpeta ----------

const RESERVADOS_DE_WINDOWS = /^(con|prn|aux|nul|com[0-9]|lpt[0-9])(\.|$)/i;
const TRAMO_VALIDO = /^[A-Za-z0-9._@+()\[\]#,= -]+$/;

// Devuelve la ruta relativa limpia (con \u00ab/\u00bb) o lanza. Rechaza todo lo que pueda escribir fuera de la carpeta
// de destino o dar problemas en Windows o en Mac: rutas absolutas, \u00ab..\u00bb, barras invertidas, dos puntos (en
// Windows abren otro \u00abflujo\u00bb del archivo), nombres reservados, espacios o puntos al final y letras raras.
export function nombreSeguro(relativa) {
  const texto = String(relativa ?? "");
  const mal = (porque) => new ErrorDeSello(`El paquete trae un nombre de archivo que no se admite (${porque}): \u00ab${texto.slice(0, 120)}\u00bb.`, NO_INSTALES, "nombre_peligroso");
  if (!texto || texto.length > 220) throw mal(texto ? "demasiado largo" : "vac\u00edo");
  if (texto.includes("\\")) throw mal("trae una barra invertida");
  if (texto.startsWith("/") || /^[A-Za-z]:/.test(texto)) throw mal("es una ruta completa");
  const tramos = texto.split("/");
  for (const tramo of tramos) {
    if (tramo === "" || tramo === "." || tramo === "..") throw mal("intenta salirse de su carpeta");
    if (tramo.length > 120) throw mal("tiene una parte demasiado larga");
    if (!TRAMO_VALIDO.test(tramo)) throw mal("trae letras o signos que no se admiten");
    if (tramo.endsWith(".") || tramo.endsWith(" ") || tramo.startsWith(" ")) throw mal("empieza o termina con espacio o punto");
    if (RESERVADOS_DE_WINDOWS.test(tramo)) throw mal("usa un nombre reservado de Windows");
  }
  return tramos.join("/");
}

// ---------- Formas ----------

const VERSION = /^(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})\.(0|[1-9]\d{0,5})(-[a-z0-9]+(\.[a-z0-9]+){0,3})?$/;
export const versionValida = (v) => typeof v === "string" && v.length <= 40 && VERSION.test(v);
const esSuma = (s) => typeof s === "string" && /^[0-9a-f]{64}$/.test(s);
const esEntero = (n, minimo = 0) => Number.isSafeInteger(n) && n >= minimo;
const esFecha = (f) => typeof f === "string" && f.length <= 40 && Number.isFinite(Date.parse(f));
const esNombreDeArchivo = (n) => typeof n === "string" && n.length <= 120 && /^[A-Za-z0-9][A-Za-z0-9._+-]*$/.test(n) && !n.endsWith(".");
const esDireccion = (u) => typeof u === "string" && u.length <= 600 && /^https:\/\/[A-Za-z0-9.-]+(:\d+)?\/[A-Za-z0-9._~:/?#\[\]@!$&'()*+,;=%-]*$/.test(u);

// Compara dos versiones \u00ab1.2.3\u00bb: negativo si a es menor, 0 si son iguales, positivo si a es mayor.
// Una versi\u00f3n con sufijo (\u00ab1.2.3-prueba\u00bb) va antes que la misma sin sufijo.
export function compararVersiones(a, b) {
  const partes = (v) => { const [numeros, sufijo = ""] = String(v).split("-"); return { n: numeros.split(".").map(Number), sufijo }; };
  const x = partes(a);
  const y = partes(b);
  for (let i = 0; i < 3; i++) if ((x.n[i] || 0) !== (y.n[i] || 0)) return (x.n[i] || 0) - (y.n[i] || 0);
  if (x.sufijo === y.sufijo) return 0;
  if (!x.sufijo) return 1;
  if (!y.sufijo) return -1;
  return x.sufijo < y.sufijo ? -1 : 1;
}

function leerObjeto(texto, queEs) {
  let dato;
  try {
    dato = JSON.parse(Buffer.isBuffer(texto) ? texto.toString("utf8").replace(/^\ufeff/, "") : String(texto).replace(/^\ufeff/, ""));
  } catch {
    throw new ErrorDeSello(`${queEs} no se puede leer: lleg\u00f3 da\u00f1ado o no es lo que se esperaba.`, "Revisa tu conexi\u00f3n a internet y vuelve a pegar el comando de instalaci\u00f3n.", "sello_ilegible");
  }
  if (!dato || typeof dato !== "object" || Array.isArray(dato)) {
    throw new ErrorDeSello(`${queEs} no tiene la forma esperada.`, NO_INSTALES, "sello_ilegible");
  }
  return dato;
}

// ---------- La autorizaci\u00f3n: la ra\u00edz dice cu\u00e1l es la llave de publicaci\u00f3n ----------

// Lo que firma la ra\u00edz: los bytes exactos de este texto (as\u00ed no hay dudas de orden ni de espacios).
export function textoDeAutorizacion({ llavePublicacion, numero, desde, vence, id = "" }) {
  return JSON.stringify({ formato: FORMATO_DE_SELLO, tipo: "autorizacion", id: String(id), llave_publicacion: llavePublicacion, numero, desde, vence });
}

export function verificarAutorizacion(autorizacion, { raices = [], ahora = Date.now(), minimo = 0 } = {}) {
  if (!autorizacion || typeof autorizacion.texto !== "string" || typeof autorizacion.firma !== "string") {
    throw new ErrorDeSello("Al sello le falta la autorizaci\u00f3n de la llave que lo firm\u00f3.", NO_INSTALES, "llave_no_autorizada");
  }
  const confiables = [...new Set((Array.isArray(raices) ? raices : []).map((r) => String(r ?? "").trim()).filter(Boolean))];
  if (!confiables.length) {
    throw new ErrorDeSello("Este instalador no trae la llave de quien publica, as\u00ed que no puede comprobar el sello.", "Usa el comando de instalaci\u00f3n de la p\u00e1gina oficial.", "sin_llaves_raiz");
  }
  const raiz = confiables.find((r) => firmaValida(Buffer.from(autorizacion.texto, "utf8"), autorizacion.firma, r));
  if (!raiz) {
    throw new ErrorDeSello("La llave que firm\u00f3 este paquete no est\u00e1 autorizada por quien publica el producto.", NO_INSTALES, "llave_no_autorizada");
  }
  const a = leerObjeto(autorizacion.texto, "La autorizaci\u00f3n del sello");
  if (a.formato !== FORMATO_DE_SELLO || a.tipo !== "autorizacion" || !esEntero(a.numero, 1) || !esFecha(a.desde) || !esFecha(a.vence)) {
    throw new ErrorDeSello("La autorizaci\u00f3n del sello no tiene la forma esperada.", NO_INSTALES, "llave_no_autorizada");
  }
  llavePublica(a.llave_publicacion);
  if (Date.parse(a.vence) <= ahora) {
    throw new ErrorDeSello("La llave que firm\u00f3 este paquete ya venci\u00f3.", "Vuelve a pegar el comando de instalaci\u00f3n desde la p\u00e1gina oficial: trae el paquete vigente. Si la fecha de tu computador est\u00e1 mal, corr\u00edgela primero.", "autorizacion_vencida");
  }
  if (Date.parse(a.desde) > ahora + HOLGURA_DE_RELOJ) {
    throw new ErrorDeSello("La fecha de este computador parece estar atrasada: el sello es de una fecha posterior.", "Pon la fecha y la hora correctas en el computador y vuelve a intentar.", "reloj_atrasado");
  }
  if (a.numero < minimo) {
    throw new ErrorDeSello("La llave que firm\u00f3 este paquete fue reemplazada por una m\u00e1s nueva.", NO_INSTALES, "llave_retirada");
  }
  return { ...a, raiz };
}

// ---------- El manifiesto ----------

// Revisa la forma de un manifiesto ya le\u00eddo. Devuelve el mismo objeto o lanza.
export function validarManifiesto(m) {
  const mal = (que) => new ErrorDeSello(`El manifiesto del paquete no tiene la forma esperada (${que}).`, NO_INSTALES, "manifiesto_invalido");
  if (!m || m.formato !== FORMATO_DE_SELLO) throw mal("formato");
  if (typeof m.producto !== "string" || !m.producto || m.producto.length > 80) throw mal("producto");
  if (!versionValida(m.version)) throw mal("versi\u00f3n");
  if (!esEntero(m.numero, 1)) throw mal("n\u00famero");
  if (!esFecha(m.publicado) || !esFecha(m.vence)) throw mal("fechas");
  if (m.canal !== undefined && !/^[a-z]{3,12}$/.test(String(m.canal))) throw mal("canal");
  if (!Array.isArray(m.retiradas) || m.retiradas.length > 500 || !m.retiradas.every(versionValida)) throw mal("versiones retiradas");
  const p = m.paquete;
  if (!p || !esNombreDeArchivo(p.archivo) || !esSuma(p.sha256) || !esEntero(p.bytes, 1)) throw mal("paquete");
  if (!m.archivos || typeof m.archivos !== "object" || Array.isArray(m.archivos)) throw mal("lista de archivos");
  const nombres = Object.keys(m.archivos);
  if (!nombres.length || nombres.length > 20000) throw mal("lista de archivos");
  const vistos = new Set();
  for (const nombre of nombres) {
    if (nombreSeguro(nombre) !== nombre) throw mal("nombre de archivo");
    // En Windows y en Mac \u00abA.txt\u00bb y \u00aba.txt\u00bb son el mismo archivo: dos nombres as\u00ed se pisar\u00edan.
    const sinMayusculas = nombre.toLowerCase();
    if (vistos.has(sinMayusculas)) throw new ErrorDeSello(`El paquete trae dos archivos con el mismo nombre: \u00ab${nombre}\u00bb.`, NO_INSTALES, "nombre_peligroso");
    vistos.add(sinMayusculas);
    const a = m.archivos[nombre];
    if (!a || !esSuma(a.sha256) || !esEntero(a.bytes)) throw mal(`archivo ${nombre}`);
  }
  if (!Array.isArray(m.descargas) || m.descargas.length > 300) throw mal("descargas");
  for (const d of m.descargas) {
    if (!d || typeof d.nombre !== "string" || !/^[a-z][a-z0-9-]{0,39}$/.test(d.nombre)) throw mal("descarga sin nombre");
    if (typeof d.plataforma !== "string" || !/^(todas|[a-z0-9]+-[a-z0-9]+)$/.test(d.plataforma)) throw mal(`plataforma de ${d.nombre}`);
    if (!esSuma(d.sha256) || !esEntero(d.bytes, 1)) throw mal(`suma de ${d.nombre}`);
    if (d.url !== undefined && !esDireccion(d.url)) throw mal(`direcci\u00f3n de ${d.nombre}`);
    if (d.archivo !== undefined && !esNombreDeArchivo(d.archivo)) throw mal(`archivo de ${d.nombre}`);
    if (d.url === undefined && d.archivo === undefined) throw mal(`direcci\u00f3n de ${d.nombre}`);
    if (!["zip", "tar.gz", "archivo"].includes(d.tipo)) throw mal(`tipo de ${d.nombre}`);
    if (d.destino !== undefined && nombreSeguro(d.destino) !== d.destino) throw mal(`destino de ${d.nombre}`);
    if (d.quitar !== undefined && !(esEntero(d.quitar) && d.quitar <= 3)) throw mal(`carpetas a quitar de ${d.nombre}`);
    if (d.version !== undefined && (typeof d.version !== "string" || !/^[A-Za-z0-9._+-]{1,40}$/.test(d.version))) throw mal(`versi\u00f3n de ${d.nombre}`);
    for (const c of d.comprobar ?? []) if (nombreSeguro(c) !== c) throw mal(`comprobaci\u00f3n de ${d.nombre}`);
    if (d.dentro !== undefined && nombreSeguro(d.dentro) !== d.dentro) throw mal(`nombre dentro de ${d.nombre}`);
  }
  return m;
}

// La comprobaci\u00f3n completa. Recibe los BYTES del manifiesto (lo firmado son esos bytes, no su contenido le\u00eddo).
//   raices               llaves ra\u00edz p\u00fablicas en las que se conf\u00eda (base64)
//   memoria              lo m\u00e1s alto que este computador ya acept\u00f3: { numero, autorizacion } (o null la primera vez)
//   minimoAutorizacion   n\u00famero de autorizaci\u00f3n m\u00ednimo que admite el comando de instalaci\u00f3n
//   producto             si se da, el manifiesto tiene que ser de ese producto (las mismas llaves podr\u00edan sellar otro)
// Devuelve { manifiesto, autorizacion } o lanza un ErrorDeSello con su c\u00f3digo:
//   sello_ilegible \u00b7 sin_llaves_raiz \u00b7 llave_no_autorizada \u00b7 autorizacion_vencida \u00b7 llave_retirada \u00b7 reloj_atrasado
//   sello_invalido \u00b7 manifiesto_invalido \u00b7 nombre_peligroso \u00b7 otro_producto \u00b7 manifiesto_vencido \u00b7 version_retirada
//   version_menor
//   minimoNumero         n\u00famero de manifiesto m\u00ednimo que admite el comando (el de la publicaci\u00f3n con que se estamp\u00f3)
//   retiradas            versiones retiradas que el comando o la memoria ya conocen, adem\u00e1s de las del manifiesto
export function verificarSello({ manifiesto, firma, raices, ahora = Date.now(), memoria = null, minimoAutorizacion = 0, producto = null, minimoNumero = 0, retiradas = [] }) {
  const bytes = Buffer.isBuffer(manifiesto) ? manifiesto : Buffer.from(String(manifiesto ?? ""), "utf8");
  const f = leerObjeto(firma, "La firma del paquete");
  if (f.formato !== FORMATO_DE_SELLO || f.algoritmo !== "ed25519" || typeof f.firma !== "string") {
    throw new ErrorDeSello("La firma del paquete no tiene la forma esperada.", NO_INSTALES, "sello_ilegible");
  }
  const autorizacion = verificarAutorizacion(f.autorizacion, { raices, ahora, minimo: Math.max(Number(minimoAutorizacion) || 0, Number(memoria?.autorizacion) || 0) });
  if (!firmaValida(bytes, f.firma, autorizacion.llave_publicacion)) {
    throw new ErrorDeSello("El sello del paquete no coincide: el paquete fue cambiado o lleg\u00f3 da\u00f1ado.", NO_INSTALES, "sello_invalido");
  }
  // Desde aqu\u00ed el contenido es de quien publica; lo que sigue son sus propias reglas.
  const m = validarManifiesto(leerObjeto(bytes, "El manifiesto del paquete"));
  if (producto && m.producto !== producto) {
    throw new ErrorDeSello(`Este paquete es de otro producto (\u00ab${m.producto}\u00bb), no de \u00ab${producto}\u00bb.`, NO_INSTALES, "otro_producto");
  }
  if (Date.parse(m.publicado) > ahora + HOLGURA_DE_RELOJ) {
    throw new ErrorDeSello("La fecha de este computador parece estar atrasada: el paquete es de una fecha posterior.", "Pon la fecha y la hora correctas en el computador y vuelve a intentar.", "reloj_atrasado");
  }
  if (Date.parse(m.vence) <= ahora) {
    throw new ErrorDeSello(`Este paquete (versi\u00f3n ${m.version}) ya venci\u00f3: hay uno m\u00e1s nuevo publicado.`, "Vuelve a pegar el comando de instalaci\u00f3n desde la p\u00e1gina oficial. Si la fecha de tu computador est\u00e1 mal, corr\u00edgela primero.", "manifiesto_vencido");
  }
  // Retirada: la lista de este manifiesto, la que trae el comando y la que ya vio este computador. Un manifiesto
  // viejo nunca se retira a s\u00ed mismo; por eso cuentan las otras dos.
  const conocidas = [...m.retiradas, ...(Array.isArray(retiradas) ? retiradas : []), ...(Array.isArray(memoria?.retiradas) ? memoria.retiradas : [])].map(String);
  if (conocidas.includes(m.version)) {
    throw new ErrorDeSello(`La versi\u00f3n ${m.version} fue retirada por quien la publica.`, "Vuelve a pegar el comando de instalaci\u00f3n desde la p\u00e1gina oficial: trae la versi\u00f3n vigente.", "version_retirada");
  }
  if (memoria && esEntero(memoria.numero, 1) && m.numero < memoria.numero) {
    throw new ErrorDeSello(`Este paquete (versi\u00f3n ${m.version}) es m\u00e1s viejo que el que ya est\u00e1 instalado en este computador.`, "No hace falta hacer nada: tu estudio ya tiene una versi\u00f3n m\u00e1s nueva. Si quer\u00edas repararlo, usa el comando de instalaci\u00f3n de la p\u00e1gina oficial.", "version_menor");
  }
  if (esEntero(Number(minimoNumero), 1) && m.numero < Number(minimoNumero)) {
    throw new ErrorDeSello(`Este paquete (versi\u00f3n ${m.version}) es m\u00e1s viejo que el que publica hoy quien lo hace: puede venir de una copia vieja.`, "Vuelve a pegar el comando de instalaci\u00f3n desde la p\u00e1gina oficial.", "version_menor");
  }
  return { manifiesto: m, autorizacion };
}

// \u00bfEste archivo descargado es el que dice el manifiesto? (tama\u00f1o y suma)
export function comprobarArchivo(archivo, { sha256: esperada, bytes }, queEs = "El archivo descargado") {
  let tamano = -1;
  try { tamano = fs.statSync(archivo).size; } catch { /* no est\u00e1 */ }
  if (tamano < 0) {
    throw new ErrorDeSello(`${queEs} no qued\u00f3 en el disco.`, "Puede haberlo borrado un antivirus o haberse cortado la descarga. Vuelve a intentar.", "descarga_ausente");
  }
  if ((esEntero(bytes) && tamano !== bytes) || sha256DeArchivo(archivo) !== esperada) {
    throw new ErrorDeSello(`${queEs} no coincide con el que se public\u00f3: lleg\u00f3 incompleto o fue cambiado.`, "Vuelve a intentar. Si se repite, revisa tu conexi\u00f3n a internet (una red de oficina o un antivirus pueden estar cambiando las descargas).", "suma_distinta");
  }
  return true;
}

// ---------- Desde el comando de instalaci\u00f3n ----------

function leerOpciones(argv) {
  const r = { _: [] };
  for (let i = 0; i < argv.length; i++) {
    if (!argv[i].startsWith("--")) { r._.push(argv[i]); continue; }
    const valor = argv[i + 1];
    if (valor === undefined || valor.startsWith("--")) r[argv[i].slice(2)] = true;
    else { r[argv[i].slice(2)] = valor; i++; }
  }
  return r;
}

const esteArchivo = fileURLToPath(import.meta.url);
if (process.argv[1] && path.resolve(process.argv[1]) === esteArchivo) {
  const a = leerOpciones(process.argv.slice(2));
  try {
    if (a._[0] !== "verificar" || typeof a.manifiesto !== "string" || typeof a.firma !== "string") {
      throw new ErrorDeSello("Faltan datos para comprobar el sello.", "Uso: node sello.mjs verificar --manifiesto <archivo> --firma <archivo> --raices <llave,llave>", "uso");
    }
    let memoria = null;
    if (typeof a.memoria === "string") {
      try { memoria = JSON.parse(fs.readFileSync(a.memoria, "utf8")); } catch { memoria = null; }
    }
    const { manifiesto: m, autorizacion } = verificarSello({
      manifiesto: fs.readFileSync(a.manifiesto),
      firma: fs.readFileSync(a.firma),
      raices: String(a.raices === true ? "" : a.raices ?? "").split(","),
      minimoAutorizacion: Number(a["minimo-autorizacion"]) || 0,
      producto: typeof a.producto === "string" ? a.producto : null,
      memoria,
      minimoNumero: Number(a["minimo-numero"]) || 0,
      retiradas: typeof a.retiradas === "string" ? a.retiradas.split(",").map((v) => v.trim()).filter(Boolean) : [],
    });
    // Solo letras sin tilde: esta salida la lee el comando de instalaci\u00f3n, no una persona.
    console.log([
      `version=${m.version}`, `numero=${m.numero}`, `paquete=${m.paquete.archivo}`, `sha256=${m.paquete.sha256}`,
      `bytes=${m.paquete.bytes}`, `autorizacion=${autorizacion.numero}`,
    ].join("\n"));
  } catch (e) {
    if (e instanceof ErrorDeSello) {
      console.error(`[X] ${e.message}`);
      if (e.queHacer) console.error(`    Qu\u00e9 hacer: ${e.queHacer}`);
      console.error(`    (c\u00f3digo: ${e.codigo})`);
    } else {
      console.error(`[X] No se pudo comprobar el sello: ${e?.message || e}`);
    }
    process.exit(1);
  }
}
'@
    [IO.File]::WriteAllText($comprobador, $codigoDelComprobador, (New-Object Text.UTF8Encoding $false))
    $argumentos = @($comprobador, 'verificar', '--manifiesto', $manifiesto, '--firma', $firma, '--raices', $LlavesRaiz, '--minimo-autorizacion', $AutorizacionMinima, '--minimo-numero', $MinimoNumero, '--producto', $Producto)
    # (PowerShell 5.1 no le pasa a Node un dato vacio: las retiradas van solo si hay alguna.)
    $conRetiradas = @()
    if ($Retiradas) { $conRetiradas = @('--retiradas', $Retiradas) }
    $argumentos += $conRetiradas
    $memoria = Join-Path $sistema 'estado\sello.json'
    if (Test-Path -LiteralPath $memoria) { $argumentos += @('--memoria', $memoria) }
    $salida = & $node $argumentos
    if ($LASTEXITCODE -ne 0) { throw (T 'El sello del paquete no pas\u00f3 la comprobaci\u00f3n (el motivo est\u00e1 arriba). No se instal\u00f3 nada nuevo.') }
    $ficha = @{}
    foreach ($linea in @($salida)) {
      $corte = ([string]$linea).IndexOf('=')
      if ($corte -gt 0) { $ficha[([string]$linea).Substring(0, $corte)] = ([string]$linea).Substring($corte + 1) }
    }
    if (-not $ficha['paquete'] -or -not $ficha['sha256'] -or -not $ficha['version']) { throw (T 'El comprobador del sello no respondi\u00f3 lo esperado.') }
    $versionNueva = [string]$ficha['version']
    $nombreDelPaquete = [string]$ficha['paquete']
    $sumaDelPaquete = [string]$ficha['sha256']
    Decir '[3/5] Sello comprobado: versi\u00f3n ' $versionNueva

    # ---------- 4. El paquete ----------
    $paquete = Join-Path $paso $nombreDelPaquete
    if (-not (Traer $origen $nombreDelPaquete $paquete)) { throw (T 'No se pudo bajar el paquete. Revisa tu conexi\u00f3n a internet y vuelve a intentar.') }
    if ((Suma $paquete) -ne $sumaDelPaquete) { throw (T 'El paquete que lleg\u00f3 no es el publicado (su suma no coincide). No se instal\u00f3 nada nuevo. Vuelve a intentar.') }
    $abierto = Join-Path $paso 'programa'
    New-Item -ItemType Directory -Force -Path $abierto | Out-Null
    & $tar -xzf $paquete -C $abierto
    $guion = Join-Path $abierto 'sistema\instalar.mjs'
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $guion)) { throw (T 'No se pudo abrir el paquete. Puede faltar espacio en el disco.') }
    Decir '[4/5] Paquete bajado y comprobado.'

    # ---------- 5. El resto lo hace el guion de Node del propio paquete ----------
    $previa = Join-Path $paso 'previa.json'
    $datosPrevios = '{"sistema":"windows","build":' + $build + ',"smart_app_control":"' + $sac + '","libre_gb":' + $libreGb + ',"ruta_con_espacios":' + $conEspacios + '}'
    [IO.File]::WriteAllText($previa, $datosPrevios, (New-Object Text.UTF8Encoding $false))
    Decir '[5/5] Instalando Guardian Estudio ...'
    $env:OFICINA_RAIZ = $raiz
    # Node escribe en UTF-8: si la salida se guarda en un archivo, PowerShell la leeria con otra pagina de
    # codigos y saldrian letras danadas. Se le dice que es UTF-8 (y se deja como estaba al terminar).
    $codificacionAntes = [Console]::OutputEncoding
    try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
    & $node $guion --raiz $raiz --origen $origen --manifiesto $manifiesto --firma $firma --paquete $paquete --raices $LlavesRaiz --minimo-autorizacion $AutorizacionMinima --minimo-numero $MinimoNumero @conRetiradas --previa $previa
    if ($LASTEXITCODE -eq 3) { throw (T 'Guardian Estudio qued\u00f3 instalado a medias (el motivo est\u00e1 arriba).') }
    if ($LASTEXITCODE -ne 0) { throw (T 'La instalaci\u00f3n no termin\u00f3 (el motivo est\u00e1 arriba).') }
    $global:OFICINA_RESULTADO = 'ok'
  } catch {
    Write-Host ''
    Write-Host ('[X] ' + $_.Exception.Message) -ForegroundColor Red
    Decir '    Tus marcas y tu configuraci\u00f3n no se tocaron. Para reintentar, vuelve a pegar el mismo comando.'
  } finally {
    if ($codificacionAntes) { try { [Console]::OutputEncoding = $codificacionAntes } catch { } }
    if ($null -eq $raizAnterior) { Remove-Item Env:\OFICINA_RAIZ -ErrorAction SilentlyContinue } else { $env:OFICINA_RAIZ = $raizAnterior }
    if ($paso) { Quitar $paso }
    if ($candado) {
      $candado.Close()
      Remove-Item -LiteralPath (Join-Path $sistema 'comando.candado') -Force -ErrorAction SilentlyContinue
    }
  }
}
