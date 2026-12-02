<?php
//RECURSO RECOLECCIONES - MODULO 2: Recoleccion, Boleta Digital y Firma
//Los endpoints se listan en recoleccionController::dispatch()
use App\controllers\recoleccionController;

$method = strtolower($_SERVER['REQUEST_METHOD']); //metodo de la peticion en minusculas
$data = json_decode(file_get_contents('php://input'), true); //body JSON
$route = $_GET['route']; //ruta de la peticion
$params = explode('/', $_GET['route']); //recolecciones/{id}/{accion}/
$headers = getallheaders(); //cabeceras (Authorization: Bearer <token>)

$recoleccion = new recoleccionController($method, $route, $params, $data, $headers); //valida el JWT
$recoleccion->dispatch();
