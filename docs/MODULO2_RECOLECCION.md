# Módulo 2: Recolección, Boleta Digital y Firma

**Responsable:** Melany Nayely Murillo Aguirre (20221003099)
**Casos de uso:** CU05 Registrar recolección y conteo · CU06 Emitir boleta digital · CU07 Firmar boleta · CU08 Imprimir boleta
**Pantallas:** P05 Recolección y conteo · P06 Boleta digital de recolección
**Tablas:** `boletas_recoleccion`, `detalle_recoleccion`, `ordenes_trabajo`
**Requisitos:** RF03 (boletas digitales firmadas) y RF08 (API REST con JWT para conductores y clientes)

## Archivos del módulo

| Capa | Archivo | Qué hace |
|---|---|---|
| BD | `database/modulo2_recoleccion.sql` | Tablas, datos de prueba y procedimientos almacenados |
| Ruta | `src/routes/recolecciones.php` | Recurso `recolecciones` (registrado en `public/index.php`) |
| Controlador | `src/controllers/recoleccionController.php` | JWT, permisos por rol, validaciones con expresiones regulares |
| Modelo | `src/models/recoleccionModel.php` | Llamadas a los SP y transacciones |
| Vista | `src/views/boleta_recoleccion.php` | Formato de impresión 1 (CU08) |
| Login | `src/routes/auth.php`, `userController::getLogin`, `userModel::login` | CU01: token JWT para conductores y clientes |
| Front | `frontend/modulo2/index.html` (P05), `boleta.html` (P06) | Pantallas que consumen la API |
| Pruebas | `docs/Modulo2.postman_collection.json` | Colección para Postman o Thunder Client |

Cambio en un archivo compartido: `Security::validateTokenJwt()` ahora acepta la cabecera `Authorization` en mayúsculas o minúsculas (Thunder Client la manda en minúsculas, como indica el manual). Funciona igual que antes para los demás módulos.

## Instalación (XAMPP)

1. Copiar el proyecto en `C:\xampp\htdocs\api-rest-composer`.
2. Copiar `.env.example` como `.env` y ajustar usuario y clave de MySQL.
3. En la terminal, dentro del proyecto: `composer install`.
4. En phpMyAdmin, importar **en este orden**:
   1. `database/lavanderia_bd.sql`
   2. `database/modulo2_recoleccion.sql`
5. Abrir las pantallas: `http://localhost/api-rest-composer/frontend/modulo2/`

La ruta del día para `conductor1` se crea con la fecha del día en que se importa el script. Para probar otro día, vuelva a importar `modulo2_recoleccion.sql` (no duplica datos).

### Usuarios de prueba

| Usuario | Contraseña | Rol |
|---|---|---|
| conductor1 | Conductor123 | Conductor/recolector |
| supervisor1 | Supervisor123 | Supervisor de la lavandería |
| hotel_demo | Hotel123 | Cliente (Hotel Demo) |

## Endpoints

Base: `http://localhost/api-rest-composer/public/`
Todas las rutas de `recolecciones` piden la cabecera `Authorization: Bearer <token>`.

| Método | Ruta | Caso de uso | Roles |
|---|---|---|---|
| POST | `auth/login/` | CU01 | Todos |
| GET | `auth/{usuario}/{clave}/` | CU01 (forma del manual) | Todos |
| GET | `recolecciones/prendas/` | Lista de prendas para P05 | Conductor, supervisor, admin |
| GET | `recolecciones/paradas/?fecha=AAAA-MM-DD` | Paradas de recolección del conductor | Conductor |
| POST | `recolecciones/` | CU05 + CU06 | Conductor |
| GET | `recolecciones/?estado=&fecha=&cliente_id=` | Lista de boletas | Conductor (las suyas), cliente (las suyas), supervisor, admin |
| GET | `recolecciones/{id}/` | P06: boleta con detalle y firma | Conductor dueño, cliente dueño, supervisor, admin |
| POST | `recolecciones/{id}/firma/` | CU07 | Conductor dueño, cliente dueño |
| POST | `recolecciones/{id}/corregir/` | CU07 flujo 2a | Conductor dueño, supervisor |
| POST | `recolecciones/{id}/rechazo/` | CU06 flujo 3a | Conductor dueño |
| PUT | `recolecciones/{id}/anular/` | Anular boleta pendiente | Conductor dueño, supervisor |
| GET | `recolecciones/{id}/imprimir/` | CU08 (HTML para imprimir o guardar PDF) | Conductor dueño, supervisor |

### Ejemplos de body

Login:
```json
{ "nombre_usuario": "conductor1", "clave": "Conductor123" }
```

Registrar recolección (CU05/CU06):
```json
{
  "cliente_id": 1,
  "parada_id": 1,
  "observaciones": "Manteles con manchas fuertes",
  "detalle": [
    { "tipo_prenda_id": 1, "cantidad": 150, "peso_kg": 112.50 },
    { "tipo_prenda_id": 2, "cantidad": 200, "peso_kg": 80.00 }
  ]
}
```

Firmar (CU07). `firma` es la imagen PNG/JPG en base64 (lo que da `canvas.toDataURL()`):
```json
{ "firma": "data:image/png;base64,iVBORw0KGgo...", "nombre_firmante": "Lic. Carlos Mendoza" }
```

Corregir conteo: mismo `detalle` que al registrar. Rechazo y anulación: `{ "motivo": "..." }`.

### Respuestas

Todas siguen el formato de `responseHTTP`: `{ "status": "OK|ERROR", "message": "...", "data": ... }`.
Las reglas de negocio de los procedimientos (contrato no vigente, boleta ya firmada, etc.) se lanzan con `SIGNAL SQLSTATE '45000'` y la API las devuelve como **400** con el mismo mensaje.

## Reglas que cumple el módulo

- La boleta nace **Pendiente de firma**; la orden de trabajo se crea **solo** al confirmar la firma (`sp_confirmar_firma_y_crear_orden`, regla 4.15.1). Una orden por boleta (`UNIQUE`).
- No se registra recolección si el cliente no tiene contrato vigente (CU05 2a).
- Piezas y peso mayores que cero; si una prenda se agrega dos veces se suma.
- La parada enviada debe ser de recolección, del mismo cliente y de una ruta del conductor; al registrar se guarda `hora_real` (para el KPI de puntualidad).
- No se puede firmar sin firma; se guardan fecha/hora, nombre de quien firma y un hash SHA-256 verificador.
- Si el cliente no está de acuerdo, se anula la boleta y se emite una nueva (no se borra nada, regla 4.15.6).
- Si el cliente se niega a firmar, la boleta sigue pendiente y queda el aviso en `bitacora` para el supervisor.
- Sin conexión, P05 guarda la recolección en el dispositivo y la envía al recuperar la señal (CU05 3a).
- Cada conductor/cliente solo ve sus propias boletas.

## Ajustes al diccionario de datos (para avisar al equipo)

- `boletas_recoleccion.estado` pasa a `VARCHAR(20)`, porque “Pendiente de firma” no cabe en 15.
- `boletas_recoleccion` agrega `fecha_firma`, `nombre_firmante` y `firma_hash` (vienen de CU07, P06 y el Formato de impresión 1). `firma_cliente` es `MEDIUMBLOB` para que quepa la imagen.
- `paradas_ruta.estado` usa el valor `Recolectada` en paradas de recolección.
- Las tablas de otros módulos (`tipos_prenda`, `contratos`, `vehiculos`, `conductores`, `rutas`, `paradas_ruta`, `bitacora`) se crean con `CREATE TABLE IF NOT EXISTS` con la estructura del diccionario, para que este módulo funcione aunque esos módulos aún no estén integrados.
