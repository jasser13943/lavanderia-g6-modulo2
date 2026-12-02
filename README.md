# Lavandería Industrial G6 · Módulo 2: Recolección, Boleta Digital y Firma

Proyecto 6, Programación Aplicada (UNAH). Sistema de gestión de una lavandería industrial para hoteles y restaurantes.
**Responsable del módulo:** Melany Nayely Murillo Aguirre (20221003099)

Este repositorio es el proyecto base del equipo (`api-rest-composer`) **con el Módulo 2 ya integrado**. Funciona por sí solo, así que se puede probar sin los demás módulos.

## Qué hace el módulo

| Caso de uso | Qué hace | Pantalla |
|---|---|---|
| CU05 Registrar recolección y conteo | El conductor registra piezas y peso por tipo de prenda en cada parada | P05 |
| CU06 Emitir boleta digital | Se genera la boleta en estado **Pendiente de firma** | P06 |
| CU07 Firmar boleta | El cliente firma en pantalla; la boleta pasa a **Firmada** y **se crea la orden de trabajo** | P06 |
| CU08 Imprimir boleta | Formato de impresión 1 (imprimir o guardar como PDF) | P06 |
| CU01 (parte) | Login con JWT para conductores y clientes | — |

Flujos alternos cubiertos: cliente sin contrato vigente (se bloquea), conteo corregido (se anula la boleta y se emite otra), cliente que no firma (queda pendiente y se avisa al supervisor), sin conexión (P05 guarda en el dispositivo y sincroniza después).

## Cómo probarlo (XAMPP)

1. Copiar el proyecto en `C:\xampp\htdocs\api-rest-composer`.
2. Copiar `.env.example` como `.env` y poner usuario y clave de MySQL.
3. En la terminal del proyecto: `composer install`.
4. En phpMyAdmin importar **en este orden**: `database/lavanderia_bd.sql` y luego `database/modulo2_recoleccion.sql`.
5. Pantallas: `http://localhost/api-rest-composer/frontend/modulo2/`
6. API: importar `docs/Modulo2.postman_collection.json` en Thunder Client o Postman y correr las peticiones en orden.

| Usuario | Contraseña | Rol |
|---|---|---|
| conductor1 | Conductor123 | Conductor/recolector |
| supervisor1 | Supervisor123 | Supervisor |
| hotel_demo | Hotel123 | Cliente (Hotel Demo) |

## Lo que necesita saber el equipo

### Archivos que son solo del Módulo 2 (se copian tal cual al unir)
```
database/modulo2_recoleccion.sql
src/routes/recolecciones.php
src/controllers/recoleccionController.php
src/models/recoleccionModel.php
src/views/boleta_recoleccion.php
frontend/modulo2/            (index.html = P05, boleta.html = P06)
docs/MODULO2_RECOLECCION.md  (detalle técnico y endpoints)
docs/Modulo2.postman_collection.json
```

### Archivos compartidos que se modificaron (unir a mano, no reemplazar)
| Archivo | Cambio |
|---|---|
| `public/index.php` | Se agregó `'recolecciones'` a `$lista`, y la cabecera `Content-Type: application/json` |
| `src/config/Security.php` | `validateTokenJwt()` acepta `Authorization` o `authorization` (Thunder Client la manda en minúsculas). Compatible con lo anterior |
| `src/routes/auth.php` | Ahora es el login real: `POST auth/login/` y `GET auth/{usuario}/{clave}/` |
| `src/controllers/userController.php` | Nuevo método `getLogin()` |
| `src/models/userModel.php` | Nuevo método `login()` |

### El token JWT (lo pueden usar todos los módulos)
Al hacer login se recibe un token. Dentro lleva: `usuario_id`, `nombre_usuario`, `nombre_completo`, `rol_id`, `rol`, `cliente_id`, `conductor_id`.
En cualquier controlador se obtiene así:
```php
Security::validateTokenJwt(Security::secretKey(), $headers);
$usuario = Security::getDataJwt(); // $usuario['rol_id'], $usuario['cliente_id'], ...
```
Roles: 1 Administrador · 2 Conductor · 3 Planta · 4 Supervisor · 5 Facturación · 6 Cliente.

### Base de datos
- **Tablas del módulo:** `boletas_recoleccion`, `detalle_recoleccion`, `ordenes_trabajo`.
- **Tablas de otros módulos que el script crea solo si no existen**, con la estructura del diccionario: `tipos_prenda`, `contratos` (Módulo 1); `vehiculos`, `conductores`, `rutas`, `paradas_ruta` (Módulo 4); `bitacora`. Si su script ya las crea, no hay conflicto.
- **Cambios al diccionario de datos** (actualizar el documento):
  - `boletas_recoleccion.estado` pasa a `VARCHAR(20)`, porque "Pendiente de firma" tiene 18 caracteres.
  - `boletas_recoleccion` agrega `fecha_firma`, `nombre_firmante` y `firma_hash`; `firma_cliente` es `MEDIUMBLOB`.
  - `paradas_ruta.estado` usa `Recolectada` para paradas de recolección ya visitadas.
- Los errores de negocio de los SP se lanzan con `SIGNAL SQLSTATE '45000'` y la API los devuelve como 400 con ese mensaje. Recomendado para todos los módulos.

### Qué dejan listo para los otros módulos
- **Módulo 3 (Lotes):** las órdenes nuevas quedan en `ordenes_trabajo` con estado `Pendiente`, listas para asignarse a un lote.
- **Módulo 4 (Rutas/Conciliación):** `detalle_recoleccion` tiene las piezas recibidas por tipo de prenda para comparar contra lo entregado. `paradas_ruta.hora_real` queda registrada al recolectar (sirve para el KPI de puntualidad).
- **Módulo 5 (Facturación/KPIs):** `boletas_recoleccion` tiene peso y piezas por cliente y fecha.

### Pendientes de coordinar
- Si el Módulo 1 también hace el login (CU01), quedarse con una sola versión. Esta ya devuelve todos los datos del rol en el token.
- La pantalla de login dentro de `frontend/modulo2/` es solo para probar; la oficial es P01.
- Al unir, cada módulo agrega su ruta a `$lista` en `public/index.php`.
