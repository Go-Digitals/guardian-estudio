#!/bin/bash
# instalar.sh - comando de instalacion para Mac. Solo ASCII; compatible con bash 3.2 (el de macOS).
#
#   curl -fsSL <direccion>/instalar.sh | bash
#
# SIN PROBAR EN UNA MAC REAL: esta escrito con la documentacion y siguiendo paso a paso al de Windows, que
# si se probo. Ninguna version llega a Mac sin haber corrido antes en una Mac (plano 18.25).
#
# No usa sudo, git, make, python ni brew (en una Mac recien comprada abren la ventana de las herramientas
# de Xcode). Hace lo minimo: revisa el computador, baja el Node oficial fijado y compara su suma, baja el
# manifiesto y su firma, comprueba el sello con ese Node, baja el paquete y compara su suma, lo abre en una
# carpeta de paso y le entrega el control al guion de Node del propio paquete (sistema/instalar.mjs).
# Volver a pegar el comando repara. Nunca toca las carpetas config ni marcas.
#
# Opciones (variables de entorno): OFICINA_DIR, OFICINA_ORIGEN (direccion https o carpeta), OFICINA_NODE_DE,
# OFICINA_SIN_ABRIR=1, OFICINA_SIN_ACCESOS=1, OFICINA_ACCESOS_DIR, OFICINA_SIN_MOTOR=1, OFICINA_SIN_NIVEL_2=1.
#
# Este archivo es una plantilla: instalador/empaquetar.mjs le pone la direccion, las llaves raiz, el Node
# fijado y el comprobador del sello. Todo va dentro de main y se llama en la ultima linea: si la descarga
# del comando se corta a la mitad, no corre nada.
set -eu

# Las tildes van escritas como \303\263 (sus bytes) porque este archivo solo puede llevar letras sin tilde.
# El primer dato es el texto fijo (va como formato de printf, que entiende esos bytes); el segundo, lo que
# cambia (una ruta, un nombre), que se escribe tal cual.
decir() { printf "$1"'%s\n' "${2:-}"; }
fallo() {
  printf '\n[X] '"$1"'%s\n' "${2:-}" >&2
  printf '    Tus marcas y tu configuraci\303\263n no se tocaron. Para reintentar, vuelve a pegar el mismo comando.\n' >&2
  if [ -n "${PASO:-}" ] && [ -d "${PASO:-}" ]; then rm -rf "$PASO"; fi
  exit 1
}
suma() { shasum -a 256 "$1" | cut -d' ' -f1; }

# Trae un archivo desde una direccion https o desde una carpeta: traer <base> <nombre> <destino>
traer() {
  rm -f "$3"
  case "$1" in
    https://*) curl --proto '=https' --tlsv1.2 -fL --retry 3 -sS -o "$3" "${1%/}/$2" || return 1 ;;
    *://*) return 1 ;;
    *) if [ -f "$1/$2" ]; then cp "$1/$2" "$3"; else return 1; fi ;;
  esac
  [ -s "$3" ]
}

main() {
  PRODUCTO="$(printf 'Guardian Estudio')"
  ORIGEN_FIJO='https://go-digitals.github.io/guardian-estudio'
  LLAVES_RAIZ='5OPoZXa38HZuQEXa5COZQLS81XjG+drdb+VMOc1l50M=,N1PAvkh4SWgqGua9pize4z3pGG+zfPKtXJwZlP7FNHs='
  AUTORIZACION_MINIMA='1'
  MINIMO_NUMERO='3'
  RETIRADAS=''
  NODE_VERSION='24.22.3'
  PASO=''
  OTRA_CARPETA=' Pega primero esta l\303\255nea y despu\303\251s el comando otra vez:  export OFICINA_DIR="$HOME/GuardianEstudio"'

  printf '\n'
  decir 'Instalando ' "$PRODUCTO ..."

  # ---------- 1. Revision previa ----------
  case "$LLAVES_RAIZ" in
    @@*|'') fallo 'Este comando no trae la llave de quien publica: no pas\303\263 por el empaquetador. Usa el comando de la p\303\241gina oficial.' ;;
  esac
  [ "$(uname -s)" = "Darwin" ] || fallo 'Este comando es para Mac. En Windows se usa el otro, el de PowerShell.'
  [ "$(id -u)" -ne 0 ] || fallo 'No uses sudo: Guardian Estudio se instala en tu carpeta personal, sin permisos de administrador.'
  for programa in curl tar shasum; do
    command -v "$programa" >/dev/null 2>&1 || fallo 'A esta Mac le falta un programa b\303\241sico: ' "$programa"
  done
  arquitectura="$(uname -m)"
  # Una terminal abierta con Rosetta dice x86_64 aunque el procesador sea de Apple.
  if [ "$arquitectura" = "x86_64" ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = "1" ]; then arquitectura="arm64"; fi
  case "$arquitectura" in
    arm64) NODE_ARCHIVO='node-v24.22.3-darwin-arm64.tar.gz'; NODE_SUMA='ff6e17d4874b76d272212b908cc020d6e815fba5a6c7eaaa06add725840307fd'; NODE_DE_FIJO='https://nodejs.org/dist/v24.22.3' ;;
    x86_64) NODE_ARCHIVO='node-v24.22.3-darwin-x64.tar.gz'; NODE_SUMA='977614af0504c81045e7fd85596dbca0e5f951b96681516dadafedcca8c447f7'; NODE_DE_FIJO='https://nodejs.org/dist/v24.22.3' ;;
    *) fallo 'El procesador de este computador no est\303\241 entre los admitidos: ' "$arquitectura" ;;
  esac
  macos="$(sw_vers -productVersion 2>/dev/null | cut -d. -f1)"
  case "$macos" in
    ''|*[!0-9]*) macos=0 ;;
  esac
  if [ "$macos" -lt 15 ]; then
    decir '  Aviso: el editor de video necesita macOS 15 o posterior. El estratega y Guardian Estudio s\303\255 van a funcionar.'
  fi

  ORIGEN="${OFICINA_ORIGEN:-$ORIGEN_FIJO}"
  case "$ORIGEN" in
    *PENDIENTE*|*.invalid*) fallo 'Este comando todav\303\255a no tiene de d\303\263nde bajar el paquete: el producto no se ha publicado.' ;;
    https://*) ;;
    *://*) fallo 'El origen tiene que ser una direcci\303\263n https o una carpeta.' ;;
    /*) ;;
    *) ORIGEN="$(pwd)/$ORIGEN" ;;
  esac

  # La carpeta: en la carpeta personal, fuera de las que se sincronizan con iCloud u otra nube.
  RAIZ="${OFICINA_DIR:-$HOME/GuardianEstudio}"
  case "$RAIZ" in
    /*) ;;
    *) RAIZ="$(pwd)/$RAIZ" ;;
  esac
  RAIZ="${RAIZ%/}"
  case "$RAIZ" in
    "$HOME/Library/Mobile Documents"*|"$HOME/Library/CloudStorage"*|"$HOME/Documents"*|"$HOME/Desktop"*|*/Dropbox/*|*/Dropbox|*"/Google Drive"*|*/OneDrive*)
      fallo "La carpeta elegida se sincroniza con una nube (o est\303\241 en Documentos o Escritorio, que iCloud puede sincronizar). Hay que elegir otra.$OTRA_CARPETA" ;;
  esac
  # Una instalacion no va dentro de otra (una sesion hereda las reglas de las carpetas de arriba): se revisa antes
  # de escribir nada.
  arriba="$(dirname "$RAIZ")"
  while [ -n "$arriba" ]; do
    if [ -f "$arriba/sistema/actual.json" ] || [ -d "$arriba/sistema/versiones" ]; then
      fallo "La carpeta elegida est\303\241 dentro de otra instalaci\303\263n de Guardian Estudio. Hay que elegir una carpeta aparte.$OTRA_CARPETA"
    fi
    [ "$arriba" = "/" ] && break
    arriba="$(dirname "$arriba")"
  done
  # Corchetes o llaves en la ruta: van en las reglas de permisos de cada carpeta y la app los lee como comodines.
  case "$RAIZ" in
    *'['*|*']'*|*'{'*|*'}'*) fallo "El nombre de la carpeta tiene corchetes o llaves, que la app de Claude lee como comodines en sus permisos. Hay que elegir una carpeta sin ellos.$OTRA_CARPETA" ;;
  esac
  # Una carpeta que ya tiene otras cosas y no es una instalacion no se toca (ahi se pisaria algun archivo de la persona).
  if [ -e "$RAIZ" ] && [ ! -d "$RAIZ" ]; then fallo "La ruta elegida para Guardian Estudio es un archivo, no una carpeta.$OTRA_CARPETA"; fi
  if [ -e "$RAIZ/sistema" ] && [ ! -d "$RAIZ/sistema" ]; then fallo "Dentro de la carpeta elegida, sistema es un archivo y no una carpeta.$OTRA_CARPETA"; fi
  if [ -d "$RAIZ" ]; then
    es_oficina=no
    if [ -d "$RAIZ/sistema/versiones" ] || [ -f "$RAIZ/sistema/actual.json" ]; then es_oficina=si; fi
    if [ -f "$RAIZ/hacer.mjs" ] && [ -d "$RAIZ/marcas" ]; then es_oficina=si; fi
    ajenos="$(ls -A "$RAIZ" 2>/dev/null | grep -v -x -e sistema -e marcas -e config | head -n 1 || true)"
    if [ -n "$ajenos" ] && [ "$es_oficina" = "no" ]; then
      fallo "La carpeta elegida ya tiene otras cosas adentro y no es una instalaci\303\263n de Guardian Estudio. Hay que elegir una carpeta nueva o vac\303\255a.$OTRA_CARPETA"
    fi
  fi
  con_espacios=false
  case "$RAIZ" in
    *[!A-Za-z0-9/._-]*) con_espacios=true; decir '  Aviso: la carpeta tiene espacios o tildes en su ruta. Algunas herramientas de audio y video pueden fallar: ' "$RAIZ" ;;
  esac
  # La carpeta de Guardian Estudio es solo de quien la instala (700): el programa de Guardian Estudio corre como la persona. Una
  # carpeta que ya existe y es de otra cuenta no se usa (su duenio podria volver a abrirla). Sin probar en una Mac.
  mkdir -p "$RAIZ"
  duenio="$(stat -f %u "$RAIZ" 2>/dev/null || stat -c %u "$RAIZ" 2>/dev/null || echo '?')"
  if [ "$duenio" != "$(id -u)" ]; then fallo "La carpeta elegida es de otra cuenta de este computador: Guardian Estudio no se puede instalar ah\303\255.$OTRA_CARPETA"; fi
  chmod 700 "$RAIZ" || fallo "No pude dejar la carpeta de Guardian Estudio solo para tu cuenta.$OTRA_CARPETA"
  mkdir -p "$RAIZ/sistema/descargas"
  libre_kb="$(df -k "$RAIZ" 2>/dev/null | awk 'NR==2 { print $4 }')"
  case "$libre_kb" in
    ''|*[!0-9]*) libre_gb=-1 ;;
    *) libre_gb=$((libre_kb / 1048576)) ;;
  esac
  if [ "$libre_gb" -ge 0 ] && [ "$libre_gb" -lt 1 ]; then fallo 'No hay espacio en el disco: se necesita al menos 1 GB libre para empezar, y unos 6 GB para Guardian Estudio completo.'; fi
  if [ "$libre_gb" -ge 0 ] && [ "$libre_gb" -lt 6 ]; then decir '  Aviso: queda poco espacio en el disco. Guardian Estudio completo, con el editor de video, necesita unos 6 GB.'; fi
  decir '[1/5] Computador revisado. Carpeta: ' "$RAIZ"

  SISTEMA="$RAIZ/sistema"
  DESCARGAS="$SISTEMA/descargas"

  # ---------- 2. El Node oficial fijado ----------
  # Una sola terminal a la vez instalando en esta carpeta.
  CANDADO="$SISTEMA/comando.candado"
  if ! mkdir "$CANDADO" 2>/dev/null; then
    dueno="$(cat "$CANDADO/pid" 2>/dev/null || true)"
    if [ -n "$dueno" ] && kill -0 "$dueno" 2>/dev/null; then
      fallo 'Ya hay otra terminal instalando Guardian Estudio en esta carpeta. Espera a que termine y vuelve a pegar el comando.'
    fi
    rm -rf "$CANDADO"; mkdir "$CANDADO" || fallo 'No se pudo empezar la instalaci\303\263n en esta carpeta.'
  fi
  printf '%s\n' "$$" > "$CANDADO/pid"
  trap 'rm -rf "$CANDADO"' EXIT
  # Restos de un comando que se corto: carpetas de paso cuyo proceso ya no existe.
  for resto in "$DESCARGAS"/paso-* "$SISTEMA"/node/*.paso; do
    [ -e "$resto" ] || continue
    numero="$(basename "$resto" | sed -n -e 's/^paso-\([0-9][0-9]*\)$/\1/p' -e 's/.*\.\([0-9][0-9]*\)\.paso$/\1/p' | head -n 1)"
    if [ -n "$numero" ] && ! kill -0 "$numero" 2>/dev/null; then rm -rf "$resto"; fi
  done

  DIR_NODE="$SISTEMA/node/v$NODE_VERSION"
  NODE="$DIR_NODE/bin/node"
  version_de_node=''
  if [ -x "$NODE" ]; then version_de_node="$("$NODE" --version 2>/dev/null || true)"; fi
  if [ "$version_de_node" != "v$NODE_VERSION" ]; then
    node_de="${OFICINA_NODE_DE:-$NODE_DE_FIJO}"
    comprimido="$DESCARGAS/$NODE_ARCHIVO"
    if [ ! -f "$comprimido" ] || [ "$(suma "$comprimido")" != "$NODE_SUMA" ]; then
      traer "$node_de" "$NODE_ARCHIVO" "$comprimido" || fallo 'No se pudo bajar Node. Revisa tu conexi\303\263n a internet y vuelve a pegar el comando.'
      if [ "$(suma "$comprimido")" != "$NODE_SUMA" ]; then
        rm -f "$comprimido"
        fallo 'El archivo de Node que lleg\303\263 no es el oficial (su suma no coincide). Vuelve a intentar.'
      fi
    fi
    paso_node="$DIR_NODE.$$.paso"
    rm -rf "$paso_node"
    mkdir -p "$paso_node"
    tar -xzf "$comprimido" -C "$paso_node" --strip-components 1 || { rm -rf "$paso_node"; fallo 'No se pudo abrir el archivo de Node. Puede faltar espacio en el disco.'; }
    [ -x "$paso_node/bin/node" ] || { rm -rf "$paso_node"; fallo 'El archivo de Node no trae lo esperado.'; }
    mkdir -p "$SISTEMA/node"
    # La carpeta de Node que ya estaba (incompleta o que no responde) se quita antes: si quedara, mv meteria la
    # nueva dentro de ella.
    rm -rf "$DIR_NODE"
    [ ! -e "$DIR_NODE" ] || { rm -rf "$paso_node"; fallo 'No se pudo cambiar la carpeta de Node. Cierra la p\303\241gina de Guardian Estudio y vuelve a pegar el comando.'; }
    mv "$paso_node" "$DIR_NODE"
    rm -f "$comprimido"
  fi
  xattr -dr com.apple.quarantine "$SISTEMA/node" 2>/dev/null || true
  version_de_node="$("$NODE" --version 2>/dev/null || true)"
  [ "$version_de_node" = "v$NODE_VERSION" ] || fallo 'Node qued\303\263 en el disco pero este equipo no lo deja correr.'
  decir '[2/5] Node ' "$NODE_VERSION listo (oficial, suma comprobada)."

  # ---------- 3. El manifiesto y su sello ----------
  PASO="$DESCARGAS/paso-$$"
  rm -rf "$PASO"
  mkdir -p "$PASO"
  manifiesto="$PASO/manifiesto.json"
  firma="$PASO/manifiesto.firma.json"
  traer "$ORIGEN" manifiesto.json "$manifiesto" || fallo 'No se pudo bajar la lista del paquete (manifiesto.json). Revisa tu conexi\303\263n a internet y vuelve a intentar.'
  traer "$ORIGEN" manifiesto.firma.json "$firma" || fallo 'No se pudo bajar la firma del paquete. Revisa tu conexi\303\263n a internet y vuelve a intentar.'
  comprobador="$PASO/comprobar-sello.mjs"
  cat > "$comprobador" <<'FIN_DEL_COMPROBADOR'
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
FIN_DEL_COMPROBADOR
  memoria="$SISTEMA/estado/sello.json"
  if [ -f "$memoria" ]; then
    ficha="$("$NODE" "$comprobador" verificar --manifiesto "$manifiesto" --firma "$firma" --raices "$LLAVES_RAIZ" --minimo-autorizacion "$AUTORIZACION_MINIMA" --minimo-numero "$MINIMO_NUMERO" --retiradas "$RETIRADAS" --producto "$PRODUCTO" --memoria "$memoria")" || fallo 'El sello del paquete no pas\303\263 la comprobaci\303\263n (el motivo est\303\241 arriba). No se instal\303\263 nada nuevo.'
  else
    ficha="$("$NODE" "$comprobador" verificar --manifiesto "$manifiesto" --firma "$firma" --raices "$LLAVES_RAIZ" --minimo-autorizacion "$AUTORIZACION_MINIMA" --minimo-numero "$MINIMO_NUMERO" --retiradas "$RETIRADAS" --producto "$PRODUCTO")" || fallo 'El sello del paquete no pas\303\263 la comprobaci\303\263n (el motivo est\303\241 arriba). No se instal\303\263 nada nuevo.'
  fi
  version_nueva="$(printf '%s\n' "$ficha" | sed -n 's/^version=//p' | head -n 1)"
  nombre_del_paquete="$(printf '%s\n' "$ficha" | sed -n 's/^paquete=//p' | head -n 1)"
  suma_del_paquete="$(printf '%s\n' "$ficha" | sed -n 's/^sha256=//p' | head -n 1)"
  if [ -z "$version_nueva" ] || [ -z "$nombre_del_paquete" ] || [ -z "$suma_del_paquete" ]; then fallo 'El comprobador del sello no respondi\303\263 lo esperado.'; fi
  decir '[3/5] Sello comprobado: versi\303\263n ' "$version_nueva"

  # ---------- 4. El paquete ----------
  paquete="$PASO/$nombre_del_paquete"
  traer "$ORIGEN" "$nombre_del_paquete" "$paquete" || fallo 'No se pudo bajar el paquete. Revisa tu conexi\303\263n a internet y vuelve a intentar.'
  [ "$(suma "$paquete")" = "$suma_del_paquete" ] || fallo 'El paquete que lleg\303\263 no es el publicado (su suma no coincide). No se instal\303\263 nada nuevo. Vuelve a intentar.'
  abierto="$PASO/programa"
  mkdir -p "$abierto"
  tar -xzf "$paquete" -C "$abierto" || fallo 'No se pudo abrir el paquete. Puede faltar espacio en el disco.'
  guion="$abierto/sistema/instalar.mjs"
  [ -f "$guion" ] || fallo 'El paquete no trae lo esperado.'
  decir '[4/5] Paquete bajado y comprobado.'

  # ---------- 5. El resto lo hace el guion de Node del propio paquete ----------
  previa="$PASO/previa.json"
  printf '{"sistema":"mac","macos":%s,"arquitectura":"%s","smart_app_control":"no aplica","libre_gb":%s,"ruta_con_espacios":%s}\n' "$macos" "$arquitectura" "$libre_gb" "$con_espacios" > "$previa"
  decir '[5/5] Instalando Guardian Estudio ...'
  codigo=0
  OFICINA_RAIZ="$RAIZ" "$NODE" "$guion" --raiz "$RAIZ" --origen "$ORIGEN" --manifiesto "$manifiesto" --firma "$firma" --paquete "$paquete" --raices "$LLAVES_RAIZ" --minimo-autorizacion "$AUTORIZACION_MINIMA" --minimo-numero "$MINIMO_NUMERO" --retiradas "$RETIRADAS" --previa "$previa" || codigo=$?
  if [ "$codigo" -eq 3 ]; then fallo 'Guardian Estudio qued\303\263 instalado a medias (el motivo est\303\241 arriba).'; fi
  [ "$codigo" -eq 0 ] || fallo 'La instalaci\303\263n no termin\303\263 (el motivo est\303\241 arriba).'
  xattr -dr com.apple.quarantine "$SISTEMA" 2>/dev/null || true
  rm -rf "$PASO"
}

main "$@"
