<?php
/* =========================================================================
   Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar, y una pagina de otro sitio no puede leerlo. El
   controlador rechaza guardar y eliminar sin el.

   Se genera con el mismo nombre en todos los modulos, asi que si ya lo puso
   otra pagina de la sesion se reusa.
   ========================================================================= */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
   
    <style>
        .form-element {
            margin-bottom: 10px; /* Ajusta el valor según el espacio deseado */
        }
    </style>
</head>
<div id="modaldis" class="modal fade" tabindex="-1" aria-labelledby="myModalLabel" aria-hidden="true" style="display: none;">
    <div class="modal-dialog">
        <div class="modal-content">
            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo"></h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>
            <!-- TODO:Formulario de Mantenimiento -->
            
            <form method="post" id="dis_form">
                <div class="modal-body">
                <!-- =========================================================
                     PESTANAS

                     <button type="button">, no <a href="#seccion">: dentro de
                     un <form> un boton sin type es SUBMIT, o sea que cambiar
                     de pestana guardaria el registro. Y con <a href> el
                     navegador escribe "#auditoria" en la URL y deja la barra
                     de direcciones sucia.

                     La clase .tab-compras sale de assets/css/compras.css, que
                     ya no es solo de Compras. Cual esta activa lo decide el js
                     del modulo con la clase 'activa'.
                     ========================================================= -->
                <nav class="tw-flex tw-space-x-4 -tw-mb-px" id="nav_distritos">
                    <button type="button" class="tab-compras activa" data-panel="distritos-general">
                        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
                        <span>Información General</span>
                    </button>
                    <button type="button" class="tab-compras" data-panel="distritos-auditoria">
                        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
                        <span>Auditoría</span>
                    </button>
                </nav>

                <div id="distritos-general" class="pt-3">

                <input type="hidden" name="csrf" value="<?php echo $_SESSION['csrf']; ?>"/>
               <input type="hidden" name="coddis" id="coddis"/>
                <!-- Aca iba un hidden "codususe" con el id de sesion. Se quito:
                     el controlador toma el usuario de $_SESSION, porque un campo
                     del formulario es editable desde el navegador y permitia
                     guardar a nombre de otra persona. -->
                    <div class="row gy-2">
                        <div class="col-md-12">
                             <div>
                                <label for="valueInput" class="form-element">Nombre del Distrito</label>
                               
                            </div>
                            <div>
                                 <input type="text" class="form-element" id="nomdis" name="nomdis" required/>
                                
                            </div>


                        </div>
                    </div>

     <div class="col-md-3">
  <label class="form-label">Departamento</label>
  <select class="form-select" id="coddep" name="coddep" required>
    <option selected disabled value="">Seleccione estado</option>
    <?php
    /* Este combo abria SU PROPIA conexion con sqlsrv_connect() y escribia
       "SELECT codesta, nomesta FROM estados" a mano. Esa misma consulta estaba
       repetida en 15 archivos del proyecto.

       Y no convertia el texto: los nombres vienen de SQL Server en
       Windows-1252 y la pagina es UTF-8, asi que en pantalla se leia
       "En Evaluaci?n", "En Negociaci?n", "Pendiente de Documentaci?n".
       Catalogos::estados() convierte, ademas de reusar la conexion. */
    if (!isset($cat_estados)) { $cat_estados = new Catalogos(); }
    opciones($cat_estados->estados());
    ?>
  </select>
  <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
</div>          
              
                <div class="col-md-3">
  <label class="form-label">Estado</label>
  <select class="form-select" id="codesta" name="codesta" required>
    <option selected disabled value="">Seleccione estado</option>
    <?php
    /* Este combo abria SU PROPIA conexion con sqlsrv_connect() y escribia
       "SELECT codesta, nomesta FROM estados" a mano. Esa misma consulta estaba
       repetida en 15 archivos del proyecto.

       Y no convertia el texto: los nombres vienen de SQL Server en
       Windows-1252 y la pagina es UTF-8, asi que en pantalla se leia
       "En Evaluaci?n", "En Negociaci?n", "Pendiente de Documentaci?n".
       Catalogos::estados() convierte, ademas de reusar la conexion. */
    if (!isset($cat_estados)) { $cat_estados = new Catalogos(); }
    opciones($cat_estados->estados());
    ?>
  </select>
  <div class="invalid-feedback">Por favor seleccione un estado válido.</div>
</div>
              
              
              
              
              
              
                
                </div><!-- /distritos-general -->

                <!-- =========================================================
                     AUDITORIA

                     Los cinco campos son de SOLO LECTURA y los llena el
                     servidor: son el registro de lo que paso, no datos que
                     alguien cargue. No llevan name=, asi que no viajan en el
                     POST ni aunque alguien les saque el disabled desde el
                     navegador.

                     El orden es el que pediste: alta y quien creo juntos,
                     despues modificacion y quien modifico, y la baja al final.

                     Arranca oculta porque la pestana activa es "Informacion
                     General"; el js la muestra al cambiar de pestana, y
                     esconde la solapa entera en un alta -donde los cinco
                     estarian vacios-.
                     ========================================================= -->
                <div id="distritos-auditoria" class="pt-3" style="display:none">
                    <!-- El titulo "Auditoría" se saco: la pestana de arriba ya lo dice.
                         Dos veces el mismo texto a diez pixeles de distancia no agrega
                         nada y empuja los campos hacia abajo. -->
                    <p class="text-muted small mb-3">Historial de creación y modificaciones del registro.</p>
                    <div class="row gy-3">
                        <div class="col-md-6">
                            <label class="form-label" for="aud_fecha_alta">Fecha de Alta</label>
                            <input type="text" class="form-control" id="aud_fecha_alta" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_creada_por">Creado por</label>
                            <input type="text" class="form-control" id="aud_creada_por" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_fecha_modificacion">Última Modificación</label>
                            <input type="text" class="form-control" id="aud_fecha_modificacion" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_modificada_por">Modificado por</label>
                            <input type="text" class="form-control" id="aud_modificada_por" disabled/>
                        </div>
                        <div class="col-md-6">
                            <label class="form-label" for="aud_fecha_baja">Fecha de Baja</label>
                            <input type="text" class="form-control" id="aud_fecha_baja" disabled/>
                        </div>
                    </div>
                </div>
</div>
                <div class="modal-footer">
                    <!-- =============================================================
                         ELIMINAR
                
                         type="button" y NO submit: dentro de un <form>, un <button>
                         sin type -o con type="submit"- envia el formulario. Un boton
                         de borrar que ademas guarda seria lo peor de los dos mundos.
                
                         Arranca oculto: en un alta no hay nada que borrar. Lo muestra
                         actualizarBotonEliminar() en el js del modulo, cuando
                         #coddis tiene valor.
                
                         me-auto lo deja a la IZQUIERDA del pie, lejos de Cerrar y
                         Guardar: es la unica accion irreversible del formulario y no
                         tiene que estar pegada a la que se aprieta siempre.
                         ============================================================= -->
                    <button type="button" id="btneliminar" class="btn btn-danger me-auto" style="display:none">Eliminar</button>

                    <button type="reset" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
                    <button type="submit" name="action" value="add" class="btn btn-primary ">Guardar</button>
                </div>
            </form>
        </div>
    </div>
</div>



