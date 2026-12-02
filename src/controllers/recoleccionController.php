<?php
//MODULO 2: Recoleccion, Boleta Digital y Firma (CU05, CU06, CU07, CU08)
//Controlador: valida el JWT, el rol, el endpoint y los datos; luego llama al modelo
namespace App\controllers;

use App\config\responseHTTP;
use App\config\Security;
use App\models\recoleccionModel;

class recoleccionController{
    private $method;
    private $route;
    private $params;
    private $data;
    private $headers;
    private $usuario; //datos del JWT: usuario_id, rol_id, cliente_id, conductor_id...

    //roles (tabla roles)
    const ADMIN = 1, CONDUCTOR = 2, PLANTA = 3, SUPERVISOR = 4, FACTURACION = 5, CLIENTE = 6;

    //expresiones regulares para validar los datos
    private static $validar_numero = '/^[0-9]+$/';
    private static $validar_decimal = '/^[0-9]+(\.[0-9]{1,2})?$/';
    private static $validar_fecha = '/^\d{4}-\d{2}-\d{2}$/';
    private static $validar_texto = '/^[a-zA-ZáéíóúÁÉÍÓÚñÑüÜ.,\- ]+$/u';
    private static $estados = ['Pendiente de firma', 'Firmada', 'Anulada'];
    private static $maxFirmaBytes = 2097152; //2 MB

    public function __construct($method, $route, $params, $data, $headers){
        $this->method = $method;
        $this->route = $route;
        $this->params = $params;
        $this->data = $data ?? [];
        $this->headers = $headers;
        //todas las rutas del modulo estan protegidas con JWT
        Security::validateTokenJwt(Security::secretKey(), $headers);
        $this->usuario = Security::getDataJwt();
    }

    /*-----------------------------------------------------------------
      Despachador: compara metodo + forma de la ruta
      recolecciones/                       GET lista | POST registrar (CU05+CU06)
      recolecciones/prendas/               GET catalogo para el conteo
      recolecciones/paradas/?fecha=        GET paradas de recoleccion del conductor
      recolecciones/{id}/                  GET boleta (P06)
      recolecciones/{id}/firma/            POST firmar (CU07)
      recolecciones/{id}/corregir/         POST corregir conteo (CU07 2a)
      recolecciones/{id}/rechazo/          POST cliente se niega a firmar (CU06 3a)
      recolecciones/{id}/anular/           PUT anular boleta pendiente
      recolecciones/{id}/imprimir/         GET formato de impresion 1 (CU08)
    -----------------------------------------------------------------*/
    final public function dispatch(){
        $p = array_values(array_filter($this->params, fn($x) => $x !== ''));
        $seg1 = $p[1] ?? null;
        $seg2 = $p[2] ?? null;
        $m = $this->method;

        if(count($p) > 3){ $this->responder(responseHTTP::status404()); }

        if($seg1 === null){
            if($m == 'get'){ $this->listar(); }
            if($m == 'post'){ $this->registrar(); }
        }else if($seg1 === 'prendas' && $seg2 === null && $m == 'get'){
            $this->prendas();
        }else if($seg1 === 'paradas' && $seg2 === null && $m == 'get'){
            $this->paradas();
        }else if(preg_match(self::$validar_numero, $seg1)){
            $id = (int)$seg1;
            if($seg2 === null && $m == 'get'){ $this->obtener($id); }
            if($seg2 === 'firma' && $m == 'post'){ $this->firmar($id); }
            if($seg2 === 'corregir' && $m == 'post'){ $this->corregir($id); }
            if($seg2 === 'rechazo' && $m == 'post'){ $this->rechazo($id); }
            if($seg2 === 'anular' && $m == 'put'){ $this->anular($id); }
            if($seg2 === 'imprimir' && $m == 'get'){ $this->imprimir($id); }
        }
        $this->responder(responseHTTP::status404('No existe el recurso solicitado o el metodo no esta permitido!'));
    }

    /*-----------------------------------------------------------------
      Endpoints
    -----------------------------------------------------------------*/
    private function prendas(){
        $this->permitir([self::CONDUCTOR, self::SUPERVISOR, self::ADMIN]);
        $this->responder(recoleccionModel::listarPrendas());
    }

    private function paradas(){
        $this->permitir([self::CONDUCTOR]);
        $fecha = $_GET['fecha'] ?? date('Y-m-d');
        if(!$this->fechaValida($fecha)){
            $this->responder(responseHTTP::status400('La fecha debe tener el formato AAAA-MM-DD.'));
        }
        $this->responder(recoleccionModel::paradasConductor($this->conductorId(), $fecha));
    }

    private function listar(){
        $this->permitir([self::CONDUCTOR, self::SUPERVISOR, self::ADMIN, self::CLIENTE]);
        $estado = $_GET['estado'] ?? null;
        $cliente = $_GET['cliente_id'] ?? null;
        $fecha = $_GET['fecha'] ?? null;

        if($estado !== null && !in_array($estado, self::$estados, true)){
            $this->responder(responseHTTP::status400('Estado invalido. Use: '.implode(', ', self::$estados)));
        }
        if($cliente !== null && !preg_match(self::$validar_numero, $cliente)){
            $this->responder(responseHTTP::status400('cliente_id debe ser numerico.'));
        }
        if($fecha !== null && !$this->fechaValida($fecha)){
            $this->responder(responseHTTP::status400('La fecha debe tener el formato AAAA-MM-DD.'));
        }

        $conductor = null;
        $rol = $this->rol();
        if($rol == self::CONDUCTOR){ $conductor = $this->conductorId(); } //el conductor solo ve sus boletas
        if($rol == self::CLIENTE){ $cliente = $this->usuario['cliente_id']; } //el cliente solo ve las suyas

        $this->responder(recoleccionModel::listar($estado, $cliente !== null ? (int)$cliente : null, $conductor, $fecha));
    }

    private function obtener(int $id){
        $this->permitir([self::CONDUCTOR, self::SUPERVISOR, self::ADMIN, self::CLIENTE]);
        $boleta = $this->boletaConAcceso($id);
        $this->responder(recoleccionModel::obtener($id, $boleta));
    }

    //CU05 + CU06
    private function registrar(){
        $this->permitir([self::CONDUCTOR]);
        $d = $this->data;
        if(empty($d['cliente_id']) || !preg_match(self::$validar_numero, (string)$d['cliente_id'])){
            $this->responder(responseHTTP::status400('El cliente es obligatorio (cliente_id numerico).'));
        }
        if(isset($d['parada_id']) && $d['parada_id'] !== '' && !preg_match(self::$validar_numero, (string)$d['parada_id'])){
            $this->responder(responseHTTP::status400('parada_id debe ser numerico.'));
        }
        $detalle = $this->validarDetalle($d['detalle'] ?? null);
        $obs = $this->validarObservaciones($d['observaciones'] ?? null);
        $parada = (isset($d['parada_id']) && $d['parada_id'] !== '') ? (int)$d['parada_id'] : null;

        $this->responder(recoleccionModel::registrar((int)$d['cliente_id'], $parada, $this->conductorId(), $obs, $detalle));
    }

    //CU07
    private function firmar(int $id){
        $this->permitir([self::CONDUCTOR, self::CLIENTE]);
        $boleta = $this->boletaConAcceso($id);

        $nombre = trim($this->data['nombre_firmante'] ?? '');
        if($nombre === '' || mb_strlen($nombre) > 100 || !preg_match(self::$validar_texto, $nombre)){
            $this->responder(responseHTTP::status400('Ingrese el nombre de quien firma (solo texto, maximo 100 caracteres).'));
        }
        $firma = $this->decodificarFirma($this->data['firma'] ?? '');
        $this->responder(recoleccionModel::firmar($boleta, $firma, $nombre, (int)$this->usuario['usuario_id']));
    }

    //CU07 2a
    private function corregir(int $id){
        $this->permitir([self::CONDUCTOR, self::SUPERVISOR]);
        $boleta = $this->boletaConAcceso($id);
        $detalle = $this->validarDetalle($this->data['detalle'] ?? null);
        $obs = array_key_exists('observaciones', $this->data) ? $this->validarObservaciones($this->data['observaciones']) : null;
        $this->responder(recoleccionModel::corregir($boleta, $detalle, $obs, (int)$this->usuario['usuario_id']));
    }

    //CU06 3a
    private function rechazo(int $id){
        $this->permitir([self::CONDUCTOR]);
        $boleta = $this->boletaConAcceso($id);
        if($boleta['estado'] !== 'Pendiente de firma'){
            $this->responder(responseHTTP::status400('La boleta no esta pendiente de firma.'));
        }
        $motivo = trim($this->data['motivo'] ?? 'Sin motivo');
        $this->responder(recoleccionModel::registrarRechazo($id, (int)$this->usuario['usuario_id'], mb_substr($motivo, 0, 60)));
    }

    private function anular(int $id){
        $this->permitir([self::CONDUCTOR, self::SUPERVISOR]);
        $this->boletaConAcceso($id);
        $motivo = trim($this->data['motivo'] ?? '');
        if($motivo === ''){
            $this->responder(responseHTTP::status400('El motivo de anulacion es obligatorio.'));
        }
        $this->responder(recoleccionModel::anular($id, (int)$this->usuario['usuario_id'], mb_substr($motivo, 0, 60)));
    }

    //CU08: devuelve el Formato de impresion 1 en HTML (Imprimir o Guardar como PDF desde el navegador)
    private function imprimir(int $id){
        $this->permitir([self::CONDUCTOR, self::SUPERVISOR]);
        $boleta = $this->boletaConAcceso($id);
        if($boleta['estado'] === 'Anulada'){
            $this->responder(responseHTTP::status400('No se puede imprimir una boleta anulada.'));
        }
        $boleta['numero'] = recoleccionModel::numeroBoleta($boleta['boleta_rec_id'], $boleta['fecha_hora']);
        $detalle = recoleccionModel::detalle($id);
        $firma = recoleccionModel::firma($id);
        header('Content-Type: text/html; charset=utf-8');
        http_response_code(200);
        require dirname(__DIR__).'/views/boleta_recoleccion.php';
        exit;
    }

    /*-----------------------------------------------------------------
      Utilidades
    -----------------------------------------------------------------*/
    private function responder($respuesta){
        echo json_encode($respuesta);
        exit;
    }

    private function rol(){ return (int)($this->usuario['rol_id'] ?? 0); }

    private function permitir(array $roles){
        if(!in_array($this->rol(), $roles, true)){
            $this->responder(responseHTTP::status401('Su rol no tiene acceso a esta opcion.'));
        }
    }

    private function conductorId(){
        if(empty($this->usuario['conductor_id'])){
            $this->responder(responseHTTP::status401('El usuario no esta registrado como conductor.'));
        }
        return (int)$this->usuario['conductor_id'];
    }

    //busca la boleta y verifica que el conductor/cliente sea el dueño
    private function boletaConAcceso(int $id){
        $boleta = recoleccionModel::encabezado($id);
        if(!$boleta){ $this->responder(responseHTTP::status404('La boleta no existe')); }
        $rol = $this->rol();
        if($rol == self::CONDUCTOR && (int)$boleta['conductor_id'] !== (int)($this->usuario['conductor_id'] ?? 0)){
            $this->responder(responseHTTP::status401('La boleta pertenece a otro conductor.'));
        }
        if($rol == self::CLIENTE && (int)$boleta['cliente_id'] !== (int)($this->usuario['cliente_id'] ?? 0)){
            $this->responder(responseHTTP::status401('La boleta no pertenece a su cuenta.'));
        }
        return $boleta;
    }

    //detalle: [{"tipo_prenda_id":1,"cantidad":150,"peso_kg":112.5}, ...]
    private function validarDetalle($detalle){
        if(!is_array($detalle) || count($detalle) == 0){
            $this->responder(responseHTTP::status400('Agregue al menos una prenda al detalle.'));
        }
        if(count($detalle) > 50){
            $this->responder(responseHTTP::status400('El detalle admite maximo 50 lineas.'));
        }
        $limpio = [];
        foreach($detalle as $i => $l){
            $n = $i + 1;
            if(!is_array($l) || !isset($l['tipo_prenda_id'], $l['cantidad'], $l['peso_kg'])){
                $this->responder(responseHTTP::status400("Linea $n: tipo_prenda_id, cantidad y peso_kg son requeridos."));
            }
            if(!preg_match(self::$validar_numero, (string)$l['tipo_prenda_id'])){
                $this->responder(responseHTTP::status400("Linea $n: tipo_prenda_id debe ser numerico."));
            }
            if(!preg_match(self::$validar_numero, (string)$l['cantidad']) || (int)$l['cantidad'] <= 0){
                $this->responder(responseHTTP::status400("Linea $n: la cantidad de piezas debe ser un entero mayor que cero."));
            }
            if(!preg_match(self::$validar_decimal, (string)$l['peso_kg']) || (float)$l['peso_kg'] <= 0){
                $this->responder(responseHTTP::status400("Linea $n: el peso debe ser mayor que cero (maximo 2 decimales)."));
            }
            $limpio[] = [
                'tipo_prenda_id' => (int)$l['tipo_prenda_id'],
                'cantidad' => (int)$l['cantidad'],
                'peso_kg' => number_format((float)$l['peso_kg'], 2, '.', '')
            ];
        }
        return $limpio;
    }

    private function validarObservaciones($obs){
        if($obs === null || trim((string)$obs) === ''){ return null; }
        $obs = trim(strip_tags((string)$obs));
        if(mb_strlen($obs) > 255){
            $this->responder(responseHTTP::status400('Las observaciones admiten maximo 255 caracteres.'));
        }
        return $obs;
    }

    private function fechaValida($fecha){
        if(!preg_match(self::$validar_fecha, $fecha)){ return false; }
        [$a, $m, $d] = array_map('intval', explode('-', $fecha));
        return checkdate($m, $d, $a);
    }

    //recibe "data:image/png;base64,...." (canvas.toDataURL) o solo el base64
    private function decodificarFirma($firma){
        if(!is_string($firma) || $firma === ''){
            $this->responder(responseHTTP::status400('No se puede confirmar sin firma.'));
        }
        if(str_starts_with($firma, 'data:')){
            $firma = substr($firma, strpos($firma, ',') + 1);
        }
        $bin = base64_decode($firma, true);
        if($bin === false || strlen($bin) < 100){
            $this->responder(responseHTTP::status400('La firma no es una imagen valida.'));
        }
        if(strlen($bin) > self::$maxFirmaBytes){
            $this->responder(responseHTTP::status400('La imagen de la firma supera 2 MB.'));
        }
        $esPng = substr($bin, 0, 8) === "\x89PNG\r\n\x1a\n";
        $esJpg = substr($bin, 0, 3) === "\xFF\xD8\xFF";
        if(!$esPng && !$esJpg){
            $this->responder(responseHTTP::status400('La firma debe ser una imagen PNG o JPG.'));
        }
        return $bin;
    }
}
