# Documentación: Sistema de Registro de Cuentas ToP desde Salesforce

**Proyecto:** sfdx-test-claude  
**Fecha:** Abril 2026  
**Versiones:** SF CLI 2.130.9 · Node.js v24.14.1 · ngrok 3.37.6 · API Salesforce 66.0

---

## Índice

1. [Visión general](#1-visión-general)
2. [Arquitectura](#2-arquitectura)
3. [Prerrequisitos](#3-prerrequisitos)
4. [Componente 1 — API local (Node.js)](#4-componente-1--api-local-nodejs)
5. [Componente 2 — Túnel ngrok](#5-componente-2--túnel-ngrok)
6. [Componente 3 — Salesforce (Apex + LWC)](#6-componente-3--salesforce-apex--lwc)
7. [Flujo completo de registro](#7-flujo-completo-de-registro)
8. [Estructura de archivos](#8-estructura-de-archivos)
9. [Cómo arrancar el sistema](#9-cómo-arrancar-el-sistema)
10. [Consideraciones y limitaciones](#10-consideraciones-y-limitaciones)

---

## 1. Visión general

El objetivo fue crear un formulario de registro de cuentas dentro de una org de Salesforce que, al completarse, cree una cuenta real en el servidor del juego **Tales of Pirates (PKO v1.38)** almacenada en SQL Server local, y además envíe un correo de bienvenida HTML al usuario.

El reto principal es que **Salesforce es cloud** y el servidor del juego corre en `localhost`. Para resolver esta brecha de conectividad se usa **ngrok**, un túnel que expone la API local a internet con una URL pública HTTPS.

---

## 2. Arquitectura

```
Usuario en Salesforce
        │
        │  Rellena el formulario LWC
        ▼
┌───────────────────┐
│   LWC Component   │  topAccountCreator (Lightning Web Component)
│  (Salesforce Org) │  Valida campos en cliente, llama a Apex
└────────┬──────────┘
         │  @AuraEnabled Apex call
         ▼
┌───────────────────┐
│   Apex Class      │  TopAccountService.createAccount()
│  TopAccountService│  Hace HTTP callout al endpoint público
└────────┬──────────┘
         │  HTTPS POST /create-account
         │  Header: x-api-key
         ▼
┌───────────────────┐
│  ngrok Tunnel     │  https://squatter-saved-broiler.ngrok-free.dev
│  (internet)       │  Redirige al puerto 3000 local
└────────┬──────────┘
         │  HTTP POST localhost:3000/create-account
         ▼
┌───────────────────┐
│  Node.js API      │  C:\top-account-api\index.js
│  Puerto 3000      │  Valida API key, hashea contraseña MD5, inserta en BD
└────────┬──────────┘
         │  ODBC / SQL Server Native Client 11.0
         ▼
┌───────────────────┐
│  SQL Server       │  Instancia: OMARMOLEJO1997
│  BD: AccountServer│  Tabla: dbo.account_login
└───────────────────┘

        + (si la cuenta se creó correctamente)
        │
        ▼
┌───────────────────┐
│  Salesforce Email │  Messaging.SingleEmailMessage
│  (Apex)           │  HTML pirata → correo del usuario
└───────────────────┘
```

---

## 3. Prerrequisitos

| Herramienta | Versión | Uso |
|---|---|---|
| Node.js | v24.14.1 | Ejecutar la API local |
| npm | 11.11.0 | Instalar dependencias |
| @salesforce/cli | 2.130.9 | Deployar a Salesforce |
| ngrok | 3.37.6 | Exponer API local |
| SQL Server Express | 2014 | Base de datos del juego |
| VS Code + Salesforce Extension Pack | — | Desarrollo |

---

## 4. Componente 1 — API local (Node.js)

### Ubicación
```
C:\top-account-api\
├── index.js          ← Código principal de la API
├── .env              ← Variables de entorno (credenciales)
├── package.json      ← Dependencias npm
└── node_modules\     ← Dependencias instaladas
```

### Dependencias npm
```json
{
  "express":      "^4.18.2",   // Servidor HTTP
  "msnodesqlv8":  "^5.1.9",   // Driver ODBC para SQL Server (soporta named pipes)
  "dotenv":       "^16.3.1"    // Variables de entorno
}
```

> **Por qué `msnodesqlv8` y no `mssql`?**  
> El driver estándar `mssql` usa TCP (puerto 1433). SQL Server Express en este equipo
> no tenía TCP habilitado y requería permisos de administrador para activarlo.
> `msnodesqlv8` usa ODBC via named pipes, que funciona sin configuración adicional.

### Variables de entorno (`.env`)
```env
DB_SERVER=OMARMOLEJO1997
DB_USER=sa
DB_PASSWORD="Y87dc#$98"
DB_NAME=AccountServer
API_PORT=3000
API_KEY=top-sf-secret-key-2024
```

> **Nota:** La contraseña va entre comillas porque `dotenv` interpreta `#` como inicio
> de comentario. Las comillas le indican que es parte del valor.

### Endpoints

#### `GET /health`
Verifica que la API está viva. No requiere autenticación.

**Respuesta:**
```json
{ "status": "ok", "timestamp": "2026-04-12T01:00:00.000Z" }
```

#### `POST /create-account`
Crea una cuenta en el servidor ToP.

**Headers requeridos:**
```
Content-Type: application/json
x-api-key: top-sf-secret-key-2024
```

**Body:**
```json
{
  "username": "MiPersonaje",
  "password": "micontraseña",
  "email": "jugador@correo.com"
}
```

**Respuestas:**

| HTTP | Significado |
|---|---|
| `201` | Cuenta creada exitosamente |
| `400` | Campos faltantes o inválidos |
| `401` | API key incorrecta o ausente |
| `409` | El nombre de usuario ya existe |
| `500` | Error interno (BD no disponible, etc.) |

### Lógica de contraseña

El servidor ToP almacena contraseñas como **MD5 en mayúsculas**:

```javascript
function md5Upper(text) {
  return crypto.createHash('md5').update(text).digest('hex').toUpperCase();
}
// "test123" → "CC03E747A6AFBBCBF8BE7668ACFEBEE5"
```

### Tabla SQL usada

```sql
INSERT INTO dbo.account_login WITH (HOLDLOCK)
  (name, password, originalPassword, sid, login_status,
   enable_login_tick, ban, email, total_live_time)
VALUES
  (?, ?, ?, 0, 0, 0, 0, ?, 0)
```

| Campo | Valor | Descripción |
|---|---|---|
| `name` | username | Nombre de usuario |
| `password` | MD5(password) | Contraseña hasheada |
| `originalPassword` | password | Contraseña en texto plano |
| `sid` | 0 | Tipo de cuenta (0 = normal) |
| `login_status` | 0 | Estado de login |
| `enable_login_tick` | 0 | Tick de habilitación |
| `ban` | 0 | No baneado |
| `email` | email | Correo electrónico |
| `total_live_time` | 0 | Tiempo de juego inicial |

### Iniciar la API
```bash
cd C:\top-account-api
node index.js
```

---

## 5. Componente 2 — Túnel ngrok

ngrok expone el puerto 3000 local como una URL HTTPS pública para que Salesforce (que es cloud) pueda llamar a la API.

### Instalación
```bash
winget install ngrok.ngrok
ngrok config add-authtoken TU_TOKEN
```

### Iniciar el túnel
```bash
ngrok http 3000
```

Esto genera una URL pública como:
```
https://squatter-saved-broiler.ngrok-free.dev
```

> **Importante:** En la cuenta gratuita de ngrok, **la URL cambia cada vez que reinicias el túnel**.
> Cuando cambie, debes actualizar `API_URL` en `TopAccountService.cls` y el Remote Site Setting
> en Salesforce, y volver a hacer deploy.

### Verificar que el túnel está activo
```bash
curl http://localhost:4040/api/tunnels
```

---

## 6. Componente 3 — Salesforce (Apex + LWC)

### Ubicación del proyecto SFDX
```
C:\Users\omarm\OneDrive\Documentos\sfdx-test-claude\
```

### Org target
```
playground-sr-top  (omarmolejo-legend-agentforce@trailhead.com)
```

---

### 6.1 Remote Site Setting

**Archivo:** `force-app/main/default/remoteSiteSettings/ToP_API.remoteSite-meta.xml`

Permite que Salesforce haga callouts HTTP hacia el dominio de ngrok.
Sin esto, cualquier `Http.send()` hacia una URL externa está bloqueado por defecto.

```xml
<RemoteSiteSetting>
    <description>API local del servidor Tales of Pirates expuesta via ngrok</description>
    <disableProtocolSecurity>false</disableProtocolSecurity>
    <isActive>true</isActive>
    <url>https://squatter-saved-broiler.ngrok-free.dev</url>
</RemoteSiteSetting>
```

---

### 6.2 Apex Class — `TopAccountService`

**Archivo:** `force-app/main/default/classes/TopAccountService.cls`

Responsabilidades:
1. Recibir la petición desde el LWC (`@AuraEnabled`)
2. Hacer el HTTP callout a la API local via ngrok
3. Parsear la respuesta JSON
4. Si la cuenta fue creada, enviar el email de bienvenida

#### Método principal
```apex
@AuraEnabled
public static AccountResult createAccount(String username, String password, String email)
```

#### Flujo interno
```
1. Construir HttpRequest con headers (Content-Type, x-api-key, ngrok-skip-browser-warning)
2. Serializar body: { username, password, email }
3. Http.send() → esperar respuesta
4. Deserializar JSON de respuesta
5. Si success=true → llamar sendWelcomeEmail()
6. Retornar AccountResult { success, message }
```

#### Email de bienvenida
- Usa `Messaging.SingleEmailMessage` de Salesforce
- Template HTML inline con diseño pirata (fondo oscuro, colores dorados)
- El envío está en un try/catch separado para que un fallo de email
  **no revierta** la creación de cuenta

---

### 6.3 LWC — `topAccountCreator`

**Archivos:**
```
force-app/main/default/lwc/topAccountCreator/
├── topAccountCreator.html     ← Template HTML
├── topAccountCreator.js       ← Lógica del componente
├── topAccountCreator.css      ← Estilos pirata
└── topAccountCreator.js-meta.xml  ← Metadata (targets, apiVersion)
```

#### Targets (dónde puede usarse el componente)
- `lightning__AppPage`
- `lightning__RecordPage`
- `lightning__HomePage`

#### Estados del componente

| Estado | Variable | Descripción |
|---|---|---|
| Formulario | `showForm = true` | `!isLoading && !successMessage` |
| Cargando | `isLoading = true` | Mientras espera respuesta de Apex |
| Éxito | `successMessage != ''` | Cuenta creada |
| Error | `errorMessage != ''` | Validación o error de servidor |

#### Validaciones del lado cliente (JS)
1. Username: solo `[a-zA-Z0-9_]`
2. Password: mínimo 4 caracteres
3. Email: debe contener `@`
4. Botón deshabilitado si cualquier campo está vacío

#### Diseño visual
- Tema pirata: fondo azul marino oscuro (`#0d1f3c`), acentos dorados (`#c9a84c`)
- Layout de 2 columnas: imagen del personaje izquierda, formulario derecha
- Header con logo oficial del juego
- Animación de ancla giratoria durante la carga
- Fuente: Georgia (serif) para estilo clásico

---

### 6.4 Static Resources — Imágenes del juego

**Archivos:**
```
force-app/main/default/staticresources/
├── top_char.jpg                    ← Arte de personaje del juego
├── top_char.resource-meta.xml
├── top_logo.png                    ← Logo oficial Tales of Pirates
└── top_logo.resource-meta.xml
```

Referenciadas en el LWC con:
```javascript
import topChar from '@salesforce/resourceUrl/top_char';
import topLogo from '@salesforce/resourceUrl/top_logo';
```

---

### 6.5 Deploy a Salesforce

```bash
cd "C:\Users\omarm\OneDrive\Documentos\sfdx-test-claude"

sf project deploy start \
  --source-dir force-app/main/default/classes/TopAccountService.cls \
  --source-dir force-app/main/default/lwc/topAccountCreator \
  --source-dir force-app/main/default/remoteSiteSettings/ToP_API.remoteSite-meta.xml \
  --source-dir force-app/main/default/staticresources \
  --target-org playground-sr-top
```

---

## 7. Flujo completo de registro

```
1. El usuario abre la página en Salesforce donde está el componente
2. Rellena: nombre de usuario, contraseña, email
3. Hace clic en "UNIRSE A LA TRIPULACIÓN"
4. El LWC valida los campos localmente
5. El LWC llama a TopAccountService.createAccount() via @AuraEnabled
6. Apex hace POST a https://[ngrok]/create-account con x-api-key
7. ngrok redirige la petición a localhost:3000
8. La API Node.js:
   a. Valida el API key
   b. Verifica que el username no exista en dbo.account_login
   c. Hashea la contraseña con MD5 en mayúsculas
   d. Inserta el registro en SQL Server
   e. Devuelve { success: true, message: "Cuenta '...' creada exitosamente" }
9. Apex recibe la respuesta exitosa
10. Apex llama a sendWelcomeEmail()
11. Salesforce envía email HTML al correo del usuario
12. El LWC muestra el mensaje de éxito con el nombre del usuario
```

---

## 8. Estructura de archivos

### API local
```
C:\top-account-api\
├── .env                    ← Credenciales (NO subir a git)
├── index.js                ← Servidor Express + lógica de BD
├── package.json
└── node_modules\
```

### Proyecto Salesforce
```
C:\Users\omarm\OneDrive\Documentos\sfdx-test-claude\
├── sfdx-project.json
├── manifest\
│   └── package.xml
└── force-app\main\default\
    ├── classes\
    │   ├── TopAccountService.cls
    │   └── TopAccountService.cls-meta.xml
    ├── lwc\topAccountCreator\
    │   ├── topAccountCreator.html
    │   ├── topAccountCreator.js
    │   ├── topAccountCreator.css
    │   └── topAccountCreator.js-meta.xml
    ├── remoteSiteSettings\
    │   └── ToP_API.remoteSite-meta.xml
    └── staticresources\
        ├── top_char.jpg
        ├── top_char.resource-meta.xml
        ├── top_logo.png
        └── top_logo.resource-meta.xml
```

---

## 9. Cómo arrancar el sistema

Cada vez que quieras usar el registro, debes tener activos los 3 servicios:

### Paso 1 — SQL Server
Verificar que está corriendo (normalmente arranca con Windows):
```powershell
Get-Service MSSQLSERVER
```

### Paso 2 — API Node.js
```bash
cd C:\top-account-api
node index.js
# Output esperado:
# ToP Account API corriendo en puerto 3000
# DB: OMARMOLEJO1997 / AccountServer
```

### Paso 3 — ngrok
```bash
ngrok http 3000
# o la ruta completa si ngrok no está en PATH:
# "C:\Users\omarm\AppData\Local\Microsoft\WinGet\Packages\Ngrok.Ngrok_...\ngrok.exe" http 3000
```

> **Si la URL de ngrok cambia**, actualiza en `TopAccountService.cls`:
> ```apex
> private static final String API_URL = 'https://NUEVA-URL.ngrok-free.dev/create-account';
> ```
> Y en el Remote Site Setting de Salesforce (Setup → Remote Site Settings → ToP_API).
> Luego haz deploy nuevamente.

### Paso 4 — Verificar todo
```bash
# API local
curl http://localhost:3000/health

# A través de ngrok
curl https://[tu-url-ngrok]/health -H "ngrok-skip-browser-warning: true"
```

---

## 10. Consideraciones y limitaciones

### Seguridad
- El API key (`top-sf-secret-key-2024`) está hardcodeado en el Apex. Para producción
  se recomienda almacenarlo en **Custom Metadata** o **Named Credentials**.
- La contraseña se guarda también en `originalPassword` como texto plano — esto
  es así porque el servidor ToP lo requiere. Es una limitación del juego, no del sistema.

### Disponibilidad
- **La API y ngrok deben estar corriendo** en tu PC para que el formulario funcione.
  Si apagas el equipo o cierras la terminal, el registro dejará de funcionar.
- La URL de ngrok en plan gratuito **cambia** al reiniciar el túnel.

### Límites de Salesforce
- Trailhead orgs tienen límite de **10 emails por ejecución Apex** y límite diario.
- El callout HTTP tiene un timeout de 10 segundos configurado.

### Para producción futura
- Reemplazar ngrok con un servidor con IP fija o dominio propio
- Almacenar la API key en Custom Metadata
- Agregar logs persistentes en Salesforce (objeto custom `Account_Registration_Log__c`)
- Agregar test class de Apex para `TopAccountService`
