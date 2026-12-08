<?php
/* =========================================================================
   INFORMES DE COMPRAS

   Un modelo aparte de modelos/Compras.php a proposito. Compras.php es el
   modelo de ALTA Y EDICION: guarda, borra, recalcula. Esto es solo lectura y
   solo para mostrar. Mezclarlos termina en un archivo donde no se sabe que
   metodo escribe y cual no.

   Los tres informes salen de aca. El primero es el que esta hecho; los otros
   dos van a vivir en este mismo archivo, como dos metodos mas.
   ========================================================================= */
class InformesCompras extends Conectar {

    /* Los textos vienen de SQL Server en Windows-1252 (la conexion no fija
       CharacterSet=UTF-8). Sin convertir, un proveedor con tilde llega al
       informe como caracter de reemplazo. Es el mismo arreglo que ya hacen
       Catalogos::lista() y Compras::get_cabeceras(). */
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

    /* ------------------------------------------------------------------
       INFORME 1 - COMPROBANTE DE UNA COMPRA

       La cabecera sale de buscar_comp, el mismo procedimiento que usa el
       modal al abrir una compra. No se escribe una consulta nueva a
       proposito: si manana cambia como se arma una compra, el comprobante
       cambia con ella en vez de quedar mostrando otra cosa.

       El detalle sale de get_detalle_x_compra(), en modelos/Compras.php,
       por el mismo motivo.
       ------------------------------------------------------------------ */
    public function comprobante($codigo_compra){
        require_once(__DIR__ . "/Compras.php");
        $comp = new Compras();

        $cabecera = $comp->get_comp_x_id($codigo_compra);
        if (!is_array($cabecera) || count($cabecera) === 0) {
            return null;   // la compra no existe: lo decide quien llama
        }

        return array(
            "cabecera" => $this->a_utf8_fila($cabecera[0]),
            "detalle"  => $this->filas_utf8($comp->get_detalle_x_compra($codigo_compra))
        );
    }

    private function a_utf8_fila($fila){
        foreach ($fila as $k => $v) { $fila[$k] = $this->a_utf8($v); }
        return $fila;
    }

    /* ------------------------------------------------------------------
       INFORME 2 - COMPRAS POR PERIODO
       INFORME 3 - PRODUCTOS COMPRADOS

       Pendientes: necesito confirmar los nombres reales de las columnas de
       la tabla Compras -sobre todo cual guarda el usuario- antes de escribir
       los JOIN. Ver el mensaje donde te pido la definicion de la tabla.
       ------------------------------------------------------------------ */
}
?>
