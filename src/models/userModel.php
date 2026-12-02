<?php
namespace App\models;
use App\db\connectionDB;
use App\db\sql;
use App\config\responseHTTP;
use App\config\Security;

class userModel extends connectionDB{
    //atributos segun la tabla usuarios del diccionario de datos
    private static $nombre_usuario;
    private static $nombre_completo;
    private static $correo;
    private static $rol;
    private static $cliente_id;
    private static $clave;
    private static $confirmaClave;
    private static $fecha;
    private static $usuario_id;

    //constructor
    public function __construct(array $data){
        self::$usuario_id = $data['usuario_id'] ?? null;
        self::$nombre_usuario = $data['nombre_usuario'];
        self::$nombre_completo = $data['nombre_completo'];
        self::$correo = $data['correo'];
        self::$rol = $data['rol'];
        self::$cliente_id = $data['cliente_id'] ?? null; //solo aplica si el usuario es de tipo cliente
        self::$clave = $data['clave'];
        self::$confirmaClave = $data['confirmaClave'];
    }
    //metodos gets
    final public static function getUsuarioId(){return self::$usuario_id;}
    final public static function getNombreUsuario(){return self::$nombre_usuario;}
    final public static function getNombreCompleto(){return self::$nombre_completo;}
    final public static function getCorreo(){return self::$correo;}
    final public static function getRol(){return self::$rol;}
    final public static function getClienteId(){return self::$cliente_id;}
    final public static function getClave(){return self::$clave;}
    final public static function getConfirmaClave(){return self::$confirmaClave;}
    final public static function getFecha(){return self::$fecha;}
    //metodos set
    final public static function setUsuarioId($usuario_id){self::$usuario_id = $usuario_id;}
    final public static function setNombreUsuario($nombre_usuario){self::$nombre_usuario = $nombre_usuario;}
    final public static function setNombreCompleto($nombre_completo){self::$nombre_completo = $nombre_completo;}
    final public static function setCorreo($correo){self::$correo = $correo;}
    final public static function setRol($rol){self::$rol = $rol;}
    final public static function setClienteId($cliente_id){self::$cliente_id = $cliente_id;}
    final public static function setClave($clave){self::$clave = $clave;}
    final public static function setConfirmaClave($confirmaClave){self::$confirmaClave = $confirmaClave;}
    final public static function setFecha($fecha){self::$fecha = $fecha;}

    //metodo para registrar un usuario (forma recomendada: procedimientos almacenados)
    final public static function post(){
        //validamos que el registro no se encuentre en nuestra BD, doble validación por nombre de usuario o correo
        if(sql::verificarRegistro('CALL sp_consultar_usuario_nombre(:nombre_usuario)',':nombre_usuario', self::getNombreUsuario())){
            return responseHTTP::status400('El nombre de usuario esta registrado en la BD');
        }else if(sql::verificarRegistro('CALL sp_consultar_usuario_correo(:correo)', ':correo',self::getCorreo())){
            return responseHTTP::status400('El correo esta registrado en la BD');
        }else{
            //si no esta registrado procedemos a insertar el registro
            self::setFecha(date("Y-m-d H:i:s")); //fecha de creacion (formato DATETIME de MySQL)

            try {
                $con = self::getConnection();
                //$query = "INSERT INTO usuarios (rol_id, cliente_id, nombre_usuario, nombre_completo, correo, contrasena_hash, fecha_creacion)
                //VALUES (:rol, :cliente_id, :nombre_usuario, :nombre_completo, :correo, :clave, :fecha)";
                $query = "CALL sp_registrar_usuario(:rol, :cliente_id, :nombre_usuario, :nombre_completo, :correo, :clave, :fecha)";
                $stmt = $con->prepare($query);
                $stmt->execute([
                    ':rol' => self::getRol(),
                    ':cliente_id' => self::getClienteId(),
                    ':nombre_usuario' => self::getNombreUsuario(),
                    ':nombre_completo' => self::getNombreCompleto(),
                    ':correo' => self::getCorreo(),
                    ':clave' => password_hash(self::getClave(), PASSWORD_DEFAULT), //guardamos la contraseña cifrada
                    ':fecha' => self::getFecha()
                ]);

                if($stmt->rowCount() > 0){
                    return responseHTTP::status200('Se ha registrado el usuario exitosamente!!!');
                }else{
                    return responseHTTP::status500('Error al registrar el usuario!!!');
                }
            } catch (\PDOException $e) {
                error_log('userModel::post -> '.$e);
                die(json_encode(responseHTTP::status500()));
            }
        }
    }
    //CU01 - login: valida usuario/clave y devuelve el JWT con los datos del rol
    final public static function login(string $usuario, string $clave){
        $maxIntentos = 5; //bloqueo de cuenta (campo intentos_fallidos del diccionario)
        try {
            $con = self::getConnection();
            $stmt = $con->prepare("CALL sp_login_usuario(:usuario)");
            $stmt->execute([':usuario' => $usuario]);
            $row = $stmt->fetch();
            $stmt->closeCursor();

            if(!$row){
                return responseHTTP::status400('Usuario o contraseña incorrectos');
            }
            if(!$row['activo']){
                return responseHTTP::status401('La cuenta esta inactiva, comuniquese con el administrador.');
            }
            if($row['intentos_fallidos'] >= $maxIntentos){
                return responseHTTP::status401('La cuenta esta bloqueada por intentos fallidos.');
            }

            $ok = Security::validatePassword($clave, $row['contrasena_hash']);
            $upd = $con->prepare("CALL sp_login_resultado(:id, :ok)");
            $upd->execute([':id' => $row['usuario_id'], ':ok' => $ok ? 1 : 0]);
            $upd->closeCursor();

            if(!$ok){
                return responseHTTP::status400('Usuario o contraseña incorrectos');
            }

            //datos que viajan dentro del token (los usan los demas modulos para validar el rol)
            $payload = [
                'usuario_id' => (int)$row['usuario_id'],
                'nombre_usuario' => $row['nombre_usuario'],
                'nombre_completo' => $row['nombre_completo'],
                'rol_id' => (int)$row['rol_id'],
                'rol' => $row['rol'],
                'cliente_id' => $row['cliente_id'] !== null ? (int)$row['cliente_id'] : null,
                'conductor_id' => $row['conductor_id'] !== null ? (int)$row['conductor_id'] : null
            ];
            $res = responseHTTP::status200('Autenticacion exitosa');
            $res['data'] = [
                'token' => Security::createTokenJwt(Security::secretKey(), $payload),
                'usuario' => $payload
            ];
            return $res;
        } catch (\PDOException $e) {
            error_log('userModel::login -> '.$e);
            die(json_encode(responseHTTP::status500()));
        }
    }

        //metodo para eliminar un usuario
    final public static function UserDelete(){
        try{
            $con = self::getConnection();
            $query = "CALL sp_eliminar_usuario(:usuario_id)";
            $stmt = $con->prepare($query);
            $stmt->execute([
                ':usuario_id' => self::getUsuarioId()
            ]);

            if($stmt->rowCount() > 0){ //resp SGBD = 1
                return responseHTTP::status201("El usuario fue registrado exitosamente!");
            }else{
                return responseHTTP::status200("El usuario no se registro por favor verifique!");
            }
        }catch(\PDOException $e){
            error_log('Error en el userModel: '.$e);
            die(json_encode(responseHTTP::status500("Hubo un error al almacenar el registro verificar!")));
        }
    }
}
