<?php
    /* =====================================================================
       TIPOS DE PAGO - como le paga la veterinaria a sus proveedores

       Es lo que se elige al registrar un pago a proveedor, y queda guardado
       en Pagos_Proveedor.

       TENIA DOS PROBLEMAS DISTINTOS:

       1. Este archivo era, igual que el de tipos de cobro, una copia del de
          Ciudad: guardar llamaba a GuardarActualizarCiudad y eliminar a
          EliminarCiudad. Guardar un tipo de pago creaba una CIUDAD.

       2. El controlador llamaba a $ciu->get_tpa(), un metodo que no existe
          -el que estaba escrito aca se llamaba get_tpag()-. O sea que la
          pantalla ni siquiera llegaba a listar: moria con un fatal error de
          PHP. Daba igual, porque ademas no habia ninguna vista ni entrada de
          menu que llevara hasta ella.

       Los procedimientos GuardarActualizarTipoPago y EliminarTipoPago si
       existian, pero el segundo hacia DELETE fisico sobre una tabla a la que
       apunta Pagos_Proveedor, con un comentario que decia "deberias validar
       aqui" y no validaba nada. conexion/mantenimiento.sql los reemplaza.
       ===================================================================== */
    class Tipospagos extends Conectar{


        private function db(){
            $conectar = parent::Conexion();
            $conectar->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
            return $conectar;
        }

        private function a_utf8($v){
            if (!is_string($v)) { return $v; }
            if (function_exists('mb_check_encoding') && !mb_check_encoding($v, 'UTF-8')) {
                return mb_convert_encoding($v, 'UTF-8', 'Windows-1252');
            }
            return $v;
        }

        private function filas_utf8($filas){
            foreach ($filas as $i => $fila) {
                foreach ($fila as $k => $v) { $filas[$i][$k] = $this->a_utf8($v); }
            }
            return $filas;
        }

        public function get_tpa(){
            $query = $this->db()->prepare("exec listar 'tipo_pagos'");
            $query->execute();
            return $query->fetchAll(PDO::FETCH_NUM);
        }

        public function get_x_id($codigo){
            $query = $this->db()->prepare("exec buscar_tipo_pago ?");
            $query->bindValue(1, $codigo, PDO::PARAM_INT);
            $query->execute();
            $filas = $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
            return $filas ? $filas[0] : null;
        }

        public function guardar($UsuarioID, $codigo, $nombre, $codesta){
            $query = $this->db()->prepare("exec GuardarActualizarTipoPago ?,?,?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codigo, $codigo === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->bindValue(3, $nombre, PDO::PARAM_STR);
            $query->bindValue(4, $codesta, $codesta === null ? PDO::PARAM_NULL : PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        public function eliminar($UsuarioID, $codigo){
            $query = $this->db()->prepare("exec EliminarTipoPago ?,?");
            $query->bindValue(1, $UsuarioID, PDO::PARAM_INT);
            $query->bindValue(2, $codigo, PDO::PARAM_INT);
            $query->execute();
            return $query->fetch(PDO::FETCH_ASSOC);
        }

        /* Activo (6) e Inactivo (7). Se filtra por CODIGO y no por nombre
           porque en dbo.estados los nombres estan repetidos: hay dos filas
           'Inactivo', la 7 y la 17. Filtrando por nombre el combo mostraba la
           misma palabra dos veces. */
        public function get_estados(){
            $query = $this->db()->prepare(
                "SELECT codesta, nomesta FROM dbo.estados
                 WHERE codesta IN (6, 7)
                 ORDER BY codesta");
            $query->execute();
            return $this->filas_utf8($query->fetchAll(PDO::FETCH_ASSOC));
        }
    }
?>
