<?php
/* =========================================================================
   Este archivo es un fragmento: lo incluye vistas/marcas/index.php.

   Pedido directo por URL no tiene conexion.php cargado, asi que moria con un
   fatal que XAMPP imprime en pantalla CON LA RUTA ABSOLUTA del archivo: le
   regala a cualquiera la estructura de carpetas del servidor. Y el dia que
   ese require exista por otro camino, la respuesta seria el catalogo de
   estados servido a alguien sin sesion.

   SCRIPT_FILENAME es el archivo que el servidor eligio ejecutar. Si coincide
   con este, es que lo pidieron directo. realpath() en las dos puntas porque
   en Windows la misma ruta llega a veces con \ y a veces con /, y con
   distinta caja.
   ========================================================================= */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* Segunda barrera, por si lo incluye una pagina que no exige login. El
   index ya lo hace, pero el fragmento no deberia depender de que quien lo
   incluya se acuerde. */
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* El combo de estados se llena desde modelos/Catalogos.php, que
   conexion/conexion.php ya dejo cargado.

   Antes este formulario abria SU PROPIA conexion con sqlsrv_connect() y
   escribia "SELECT codesta, nomesta FROM estados" a mano, con la password
   al lado. Esa misma consulta estaba repetida en 15 archivos. */
$cat = new Catalogos();

/* Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar, y una pagina de otro sitio no puede leerlo. Se genera
   aca y no en conexion.php porque por ahora solo lo validan Compras y
   Marcas; cuando se migren los demas modulos convendra subirlo. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- Este archivo es un fragmento: index.php lo incluye dentro de su <body>.
     Tailwind, las fuentes y compras.css estan en el <head> de
     vistas/marcas/index.php. -->

<!-- =========================================================================
     ESTILO DEL MODAL - el mismo que Unidades de Medida.

     TODO ESTA COLGADO DE #modalmarcas A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema (.modal-header, .form-control,
     .btn-primary), asi que una regla suelta cambiaria los veinte modulos de
     golpe. Con el id adelante, esto solo pinta este modal.

     El dia que esto este en varios formularios conviene sacarlo a
     assets/css/compras.css con una clase -.modal-mant, por ejemplo- en vez
     de repetir el bloque. Por ahora son dos.
     ========================================================================= -->
<style>
  #modalmarcas .modal-dialog { max-width: 560px; }
  #modalmarcas .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  /* ---- Encabezado: franja del azul que ya usa el sistema ---- */
  #modalmarcas .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalmarcas .mar-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalmarcas .mar-icono .material-symbols-outlined { font-size: 20px; }
  #modalmarcas .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  #modalmarcas .mar-ruta { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); }

  /* ---- Cuerpo ---- */
  #modalmarcas .modal-body { padding: .75rem 1.5rem 1.5rem; }
  #modalmarcas .nav-compras { margin-bottom: 0; }
  #modalmarcas .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalmarcas .form-control,
  #modalmarcas .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalmarcas .form-control:focus,
  #modalmarcas .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }
  #modalmarcas .form-control:disabled { background-color: #f2f4f7; color: #667085; }
  #modalmarcas .mar-req { color: #b42318; }
  #modalmarcas .mar-error { display: none; margin-top: .25rem; font-size: .75rem;
      color: #b42318; }
  #modalmarcas .tw-peer:invalid ~ .mar-error { display: block; }

  /* ---- El pie ---- */
  #modalmarcas .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalmarcas .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalmarcas .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
  #modalmarcas .mar-obligatorio { flex: 1 1 auto; font-size: .75rem; color: #667085;
      margin: 0; text-align: left; }
</style>

<!-- data-firmas-catalogos: la firma del catalogo de estados en el momento en
     que se armo esta pagina.

     El modal se arma UNA vez, cuando carga el index. Si alguien agrega un
     estado mientras vos tenes Marcas abierto, ese estado no aparece por mas
     que abras y cierres el modal: el HTML ya esta en la pagina. La unica
     salida era F5, y nada lo explicaba; parecia que el alta no se habia
     guardado.

     Al abrir el modal, funciones_marcas.js pide las firmas actuales -UNA
     consulta- y solo rearma el combo cuya firma cambio. En el uso normal,
     que es que no cambio nada, no rearma nada.

     Va como JSON dentro de un data-, no como <script>, para no depender del
     orden de carga: cuando el JS corre, el atributo ya esta en el DOM. -->
<div id="modalmarcas" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true"
     data-firmas-catalogos='<?php echo htmlspecialchars(json_encode($cat->firmas()), ENT_QUOTES, "UTF-8"); ?>'>

  <div class="modal-dialog modal-dialog-centered">
    <div class="modal-content">

      <div class="modal-header">
        <span class="mar-icono" aria-hidden="true">
          <span class="material-symbols-outlined">sell</span>
        </span>
        <div class="flex-grow-1" style="min-width:0">
          <h5 class="modal-title" id="lbltitulo"></h5>
          <p class="mar-ruta">Mantenimiento · Marcas</p>
        </div>
        <!-- btn-close-white: la X de Bootstrap es negra y sobre el azul no se
             veria. Es la unica clase agregada; data-bs-dismiss queda igual. -->
        <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>

      <!-- autocomplete="off": el navegador ofrecia valores de otros
           formularios en campos donde no tienen sentido. -->
      <form method="post" id="marcas_form" autocomplete="off">
        <div class="modal-body">

          <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

          <!-- EL CODIGO VUELVE A SER OCULTO.

               Estaba como campo visible readonly, con la idea de que es lo
               que se dice por telefono. En Marcas no sirve para eso: el
               codigo lo pone la base sola y nadie lo busca por numero, se
               busca por nombre. Lo unico que hacia era ocupar un tercio de
               la fila con una caja gris que en un alta decia "(nuevo)".

               PERO SIGUE EXISTIENDO, no se borro. Es el valor que le dice al
               controlador si esto es un alta o una edicion, y
               funciones_marcas.js lo lee y lo escribe en cinco lugares
               -lineas 270, 283, 340, 491 y 561-. Un hidden viaja en el POST
               igual que un readonly; lo que no viaja es un disabled.

               Mismo tratamiento que #codigo_unidad en Unidades de Medida.

               Aca iba tambien un hidden "codususe" con el id de sesion. Ese
               si se quito: el controlador toma el usuario de $_SESSION,
               porque un campo del formulario se edita desde el navegador y
               permitia guardar la marca a nombre de otra persona. No lo
               repongas: el JS no lo lee. -->
          <input type="hidden" id="codigo_marca" name="codigo_marca"/>

          <!-- ===============================================================
               PESTANAS

               Son <button type="button">, no <a href="#seccion">.

               Con <a href> el navegador escribe "#auditoria" en la URL y
               salta al ancla: adentro de un modal no mueve nada, pero deja
               la barra de direcciones sucia y al recargar vuelve a esa
               posicion sin el modal abierto.

               type="button" no es opcional: dentro de un <form>, un <button>
               sin type es SUBMIT. Sin eso, cambiar de pestana GUARDARIA la
               marca.

               La clase .tab-compras sale de assets/css/compras.css, que ya
               no es solo de Compras. Cual esta activa lo decide
               funciones_marcas.js con la clase 'activa'; aca solo se marca
               cual arranca.
               =============================================================== -->
          <nav class="nav-compras tw-flex tw-space-x-4 -tw-mb-px" id="nav_marcas">
            <button type="button" class="tab-compras activa" data-panel="marca-general">
              <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
              <span>Información General</span>
            </button>
            <button type="button" class="tab-compras" data-panel="marca-auditoria">
              <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
              <span>Auditoría</span>
            </button>
          </nav>

          <div id="marca-general" class="pt-4">
            <div class="row gy-3">

              <div class="col-12">
                <label class="form-label" for="nombre_marca">
                  Nombre de la Marca <span class="mar-req">*</span>
                </label>
                <!-- maxlength="50", no 100.

                     La columna es varchar(50) y el parametro del
                     procedimiento es NVARCHAR(50). Con 100 el formulario
                     dejaba escribir el doble y SQL Server se quedaba con la
                     primera mitad SIN AVISAR: el usuario apretaba Guardar,
                     veia "Guardada correctamente", y el nombre volvia
                     cortado. Ahora el navegador no deja pasar de 50, y el
                     controlador lo vuelve a verificar del lado del servidor:
                     maxlength solo vale si el POST viene del formulario. -->
                <input type="text" class="form-control tw-peer" id="nombre_marca" name="nombre_marca"
                       maxlength="50" required/>
                <div class="mar-error">Escribí el nombre de la marca.</div>
              </div>

              <div class="col-12">
                <label class="form-label" for="codesta">
                  Estado <span class="mar-req">*</span>
                </label>
                <select class="form-select tw-peer" id="codesta" name="codesta" required>
                  <option selected disabled value="">Seleccione un estado</option>
                  <?php opciones($cat->estados()); ?>
                </select>
                <div class="mar-error">Seleccione un estado.</div>
              </div>

            </div>
          </div><!-- /marca-general -->

          <!-- ===============================================================
               AUDITORIA

               Los cinco campos van DESHABILITADOS. Son el registro de lo que
               paso, no datos que alguien cargue: los llena el servidor y no
               se pueden tocar. Tampoco llevan name=, asi que no viajan en el
               POST ni aunque alguien les saque el disabled desde el
               navegador.

               Arranca oculta porque la pestana activa es "Informacion
               General"; el JS la muestra al cambiar de pestana. En un alta
               se ve vacia.
               =============================================================== -->
          <div id="marca-auditoria" class="pt-4" style="display:none">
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
          </div><!-- /marca-auditoria -->

        </div><!-- /modal-body -->

        <!-- =================================================================
             PIE

             ELIMINAR

             type="button" y NO submit: dentro de un <form>, un <button> sin
             type -o con type="submit"- envia el formulario. Un boton de
             borrar que ademas guarda seria lo peor de los dos mundos.

             Arranca oculto: en un alta no hay nada que borrar. Lo muestra
             actualizarBotonEliminarMarca() en funciones_marcas.js, cuando
             #codigo_marca tiene valor.

             Queda a la IZQUIERDA del pie, lejos de Cancelar y Guardar: es la
             unica accion irreversible del formulario y no tiene que estar
             pegada a la que se aprieta siempre. Antes eso lo hacia
             tw-mr-auto; ahora lo hace el flex-grow del aviso que sigue, que
             ademas aprovecha ese hueco para decir algo util.
             ================================================================= -->
        <div class="modal-footer">
          <button type="button" id="btneliminar" class="btn btn-danger" style="display:none">Eliminar</button>

          <p class="mar-obligatorio"><span class="mar-req">*</span> Campo obligatorio</p>

          <button type="button" id="btncancelar" class="btn btn-light" data-bs-dismiss="modal">Cancelar</button>
          <button type="submit" id="btnguardar" class="btn btn-primary">Guardar Cambios</button>
        </div>

      </form>
    </div><!-- /modal-content -->
  </div><!-- /modal-dialog -->
</div><!-- /modalmarcas -->
