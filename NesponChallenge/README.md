# Nespon Challenge — Account Level Manager

Solución completa para la prueba técnica de Nespon Solutions, implementada con **Salesforce DX**, **Apex** y **Lightning Web Components (LWC)**.
Incluye integración con el **Salesforce DX MCP Server** para automatizar el ciclo de desarrollo (deploy, tests, SOQL) directamente desde el asistente de IA.

---

## Descripción de la solución

La solución gestiona dos niveles de cuentas (`Level 1` / `Level 2`) mediante una Lightning App Page con un componente LWC que incluye:

- Dos tablas independientes (`lightning-datatable`) — una por nivel.
- Filtros por **Nombre** y **Teléfono** en cada tabla (debounced).
- Filtro global de **Owner** (lookup de User, aplicado a ambas tablas).
- **Ordenación** por Nombre y Última modificación (ASC/DESC), gestionada server-side.
- **Paginación** configurable (10 registros por página).
- Botón **"Update Account Level"** que alterna el nivel de las cuentas seleccionadas.
- **Modal de confirmación** previo a la actualización.
- **Toasts** para éxito, error y éxito parcial.
- **Spinner** de carga mientras se ejecutan las operaciones.
- **Validaciones server-side** con soporte de éxito parcial.

---

## Reglas de negocio implementadas (server-side)

| Regla | Descripción |
|---|---|
| 🚫 Oportunidad Closed Won | No se permite cambiar el nivel si la cuenta tiene oportunidades en `StageName = 'Closed Won'`. |
| 🚫 Customer - Direct downgrade | No se permite degradar de Level 2 → Level 1 si `Type = 'Customer - Direct'`. |
| ✅ Éxito parcial | Los registros válidos se actualizan correctamente; los inválidos reciben mensajes de error individuales. |

---

## Estructura del proyecto

```
salesforce/
├── sfdx-project.json
├── .forceignore
├── README.md
└── force-app/
    └── main/
        └── default/
            ├── objects/
            │   └── Account/
            │       └── fields/
            │           └── Level__c.field-meta.xml          ← Campo picklist Level 1 / Level 2
            ├── classes/
            │   ├── AccountLevelController.cls                ← Controlador Apex principal
            │   ├── AccountLevelController.cls-meta.xml
            │   ├── AccountLevelControllerTest.cls            ← Tests (9 casos)
            │   └── AccountLevelControllerTest.cls-meta.xml
            ├── lwc/
            │   └── accountLevelManager/
            │       ├── accountLevelManager.html              ← Template
            │       ├── accountLevelManager.js                ← Controller JS
            │       ├── accountLevelManager.css               ← Estilos
            │       ├── accountLevelManager.js-meta.xml       ← Metadatos
            │       └── __tests__/
            │           └── accountLevelManager.test.js       ← Jest unit tests (13 casos)
            └── flexipages/
                └── Account_Level_Manager.flexipage-meta.xml  ← Lightning App Page
.mcp.json                                                     ← Salesforce DX MCP Server config
```

---

## Prerrequisitos

| Herramienta | Versión mínima | Instalación |
|---|---|---|
| Node.js | 18+ | https://nodejs.org |
| Salesforce CLI (`sf`) | 2.x | `npm install -g @salesforce/cli` |
| Visual Studio Code | cualquiera | https://code.visualstudio.com |
| Extensión Salesforce (VS Code) | — | Marketplace: "Salesforce Extension Pack" |
| Org de Developer (gratuita) | — | https://developer.salesforce.com/signup |

---

## Configuración del entorno (paso a paso)

### 1. Crear una Developer Org

Ve a https://developer.salesforce.com/signup y regístrate con tu email.
Recibirás un enlace de activación. Usa ese org para el despliegue.

### 2. Autenticar la Org con Salesforce CLI

```bash
# Abrir el navegador para iniciar sesión
sf org login web --alias nespon-dev --instance-url https://login.salesforce.com
```

### 3. Clonar / abrir el proyecto

```bash
# Si está en un repositorio
git clone <url-del-repo>
cd salesforce

# O simplemente abre la carpeta en VS Code
code .
```

### 4. Desplegar los metadatos a la Org

```bash
# Desplegar todos los metadatos de una vez
sf project deploy start --source-dir force-app --target-org nespon-dev

# Alternativamente, componente por componente:
sf project deploy start \
  --metadata "CustomField:Account.Level__c" \
  --metadata "ApexClass:AccountLevelController" \
  --metadata "ApexClass:AccountLevelControllerTest" \
  --metadata "LightningComponentBundle:accountLevelManager" \
  --metadata "FlexiPage:Account_Level_Manager" \
  --target-org nespon-dev
```

### 5. Ejecutar los tests Apex

```bash
sf apex run test \
  --class-names AccountLevelControllerTest \
  --target-org nespon-dev \
  --result-format human \
  --wait 10
```

Se ejecutarán **9 casos de prueba** que cubren:
- Consulta paginada Level 1 y Level 2.
- Filtros de nombre y teléfono.
- Paginación y ordenación descendente.
- Campo de ordenación inválido (fallback a Name).
- Actualización exitosa Level 1 → Level 2 y Level 2 → Level 1.
- Bloqueo por Oportunidad Closed Won.
- Bloqueo por Customer - Direct (degradación).
- Éxito parcial (un registro válido + uno bloqueado).
- Lista vacía de IDs.

### 6. Abrir la Lightning App Page

Una vez desplegada la FlexiPage, actívala en Salesforce:

1. En la Org, ve a **Setup → Lightning App Builder**.
2. Abre **"Account Level Manager"**.
3. Haz clic en **Activate** → **Activate for all users** (o asigna perfiles).
4. Guarda y abre la página desde el **App Launcher**.

Alternativa rápida para ver el componente sin activar la página:

```bash
# Abrir la org en el navegador
sf org open --target-org nespon-dev
```

Luego navega a cualquier Lightning App y agrega el componente `c-account-level-manager` mediante el Lightning App Builder.

---

## Cómo usar la aplicación

1. **Filtra por Owner** usando el campo de búsqueda global en la parte superior.
2. **Filtra por Nombre / Teléfono** en cada tabla por separado (con búsqueda en tiempo real, debounced).
3. **Ordena** haciendo clic en el encabezado de las columnas "Account Name" o "Last Modified By".
4. **Navega por páginas** usando los botones "Anterior" / "Siguiente" de cada tabla.
5. **Selecciona cuentas** usando las casillas de verificación de cualquiera de las dos tablas.
6. Haz clic en **"Update Account Level"**.
7. Revisa el resumen en el **modal de confirmación** y confirma.
8. Las tablas se refrescan automáticamente con los datos actualizados.

---

## Integración MCP — Salesforce DX MCP Server

### ¿Qué es?

El **Salesforce DX MCP Server** (`@salesforce/mcp`) es un servidor MCP oficial de Salesforce que permite a un asistente de IA interactuar directamente con tu org: desplegar metadatos, ejecutar SOQL, correr Apex tests, y generar código LWC, todo en lenguaje natural.

Fuente: [Introducing MCP Support Across Salesforce (Jun 2025)](https://developer.salesforce.com/blogs/2025/06/introducing-mcp-support-across-salesforce)

### Configuración incluida (`.mcp.json`)

El archivo `.mcp.json` en la raíz del proyecto ya configura el servidor para **Claude Code** y **Cowork**:

```json
{
  "mcpServers": {
    "salesforce-dx": {
      "command": "npx",
      "args": [
        "-y", "@salesforce/mcp",
        "--orgs",     "DEFAULT_TARGET_ORG",
        "--toolsets", "orgs,metadata,data,testing,lwc-experts,code-analysis",
        "--allow-non-ga-tools"
      ]
    }
  }
}
```

Para otros clientes usa la misma configuración en:

| Cliente | Archivo de configuración |
|---|---|
| Claude Code / Cowork | `.mcp.json` (ya incluido) |
| VS Code + Copilot | `.vscode/mcp.json` |
| Cursor | `mcp.json` |
| Cline | `cline_mcp_settings.json` |

### Toolsets activados y qué hacen en este proyecto

| Toolset | Herramientas clave | Uso en NesponChallenge |
|---|---|---|
| `orgs` | Listar orgs autorizadas, ver estado | Verificar que `nespon-dev` está conectada |
| `metadata` | Deploy / retrieve componentes | Desplegar `AccountLevelController`, LWC y FlexiPage |
| `data` | `run_soql_query` | Verificar datos de Account con `Level__c` en la org |
| `testing` | `run_apex_test` | Ejecutar `AccountLevelControllerTest` directamente |
| `lwc-experts` | `create_lwc_jest_tests`, `guide_lwc_best_practices` | Generar / revisar los tests Jest del componente |
| `code-analysis` | `run_code_analyzer`, `query_code_analyzer_results` | Análisis estático del Apex y LWC antes del despliegue |

### Prerrequisito: autorizar la org

El MCP server necesita que la org esté autorizada localmente:

```bash
sf org login web --alias nespon-dev --instance-url https://login.salesforce.com
```

### Ejemplos de prompts con MCP activo

Una vez conectado el MCP, puedes pedirle al asistente:

```
# Desplegar todo el proyecto
"Despliega todos los metadatos de NesponChallenge en la org nespon-dev"

# Verificar datos en la org
"Ejecuta una consulta SOQL para ver las cuentas con Level__c = 'Level 1' en la org"

# Correr los tests Apex
"Corre la clase AccountLevelControllerTest y muéstrame los resultados"

# Análisis de código
"Analiza el código Apex de AccountLevelController con el code analyzer"

# Soporte LWC
"Revisa si hay mejores prácticas que deba aplicar al componente accountLevelManager"
```

### Tests Jest LWC

Además del MCP, el proyecto incluye **13 casos Jest** para el componente LWC:

```bash
# Ejecutar tests unitarios
npm run test:unit

# Con cobertura
npm run test:unit:coverage

# Modo watch (desarrollo)
npm run test:unit:watch
```

Los tests cubren: render inicial, carga de datos por nivel, filtros con debounce, paginación, estado del botón Update, modal de confirmación, manejo de errores y limpieza de filtros.

---

## MCP conectado: Lerners / Ciudadela

Este entorno Cowork tiene conectado adicionalmente el **MCP de la plataforma Lerners** (Ciudadela), para gestión de comunidades de propietarios. Herramientas disponibles que podrían complementar la solución Salesforce:

| Herramienta MCP | Uso potencial |
|---|---|
| `getCurrentUserBasicInfo` | Obtener el usuario actual para pre-filtrar el Owner. |
| `searchCommunities` | Listar comunidades relacionadas con las cuentas. |
| `getCommunityDetails` | Mostrar detalles de la comunidad al seleccionar una cuenta. |
| `searchProviders` | Asociar proveedores a cuentas de Level 2 (Customer - Direct). |
| `graphqlQuery` | Consultas personalizadas al backend de Lerners. |

Para usar estas herramientas directamente desde Cowork, invócalas en conversación con el asistente — ya están activas sin configuración adicional.

---

## Notas técnicas

- **API Version**: 61.0 (Spring '25).
- **Sharing model**: `with sharing` en el controlador Apex (respeta la visibilidad de registros del usuario).
- **SOQL injection prevention**: uso de `String.escapeSingleQuotes()` para los filtros LIKE y bind variables (`:level`, `:ownerId`) para valores exactos.
- **Paginación server-side**: `LIMIT + OFFSET` en SOQL con validación de parámetros.
- **Debounce**: 400 ms en los filtros de texto para evitar llamadas Apex en cada pulsación.
- **`lightning-record-picker`**: disponible desde API 56.0 (Winter '23). Si la org es anterior, reemplazar por un campo de texto con búsqueda manual.
- **`lwc:if`**: directiva condicional disponible desde API 59.0. Para orgs anteriores, usar `if:true`.

---

## Documentación de referencia

- [Trailhead: Data Modeling](https://trailhead.salesforce.com/es-MX/content/learn/modules/data_modeling)
- [Trailhead: Apex Database](https://trailhead.salesforce.com/es-MX/content/learn/modules/apex_database)
- [Trailhead: LWC Basics](https://trailhead.salesforce.com/es-MX/content/learn/modules/lex_dev_lc_basics)
- [LWC Developer Guide](https://developer.salesforce.com/docs/component-library/documentation/en/lwc)
- [lightning-datatable docs](https://developer.salesforce.com/docs/component-library/bundle/lightning-datatable/documentation)
- [lightning-record-picker docs](https://developer.salesforce.com/docs/component-library/bundle/lightning-record-picker/documentation)
