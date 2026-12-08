<?php
/* =========================================================================
   Este archivo es un fragmento: lo incluye vistas/impuestos/index.php.

   Pedido directo por URL no tiene conexion.php cargado, asi que moria con un
   fatal que XAMPP imprime en pantalla CON LA RUTA ABSOLUTA del archivo: le
   regala a cualquiera la estructura de carpetas del servidor. Misma barrera
   que en formulario_marcas.php.
   ========================================================================= */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* El combo de estados sale de modelos/Catalogos.php, que conexion/conexion.php
   ya dejo cargado. */
$cat = new Catalogos();

/* Token anti-CSRF. random_bytes() es un generador criptografico: el valor no
   se puede adivinar, y una pagina de otro sitio no puede leerlo. El
   controlador rechaza guardar y eliminar sin el. Mismo nombre en todos los
   modulos, asi que si ya lo puso otra pagina de la sesion se reusa. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- =========================================================================
     QUE SE REHIZO DE ESTE ARCHIVO

     1. EL HTML NO CERRABA. Contando etiquetas, el archivo terminaba con
        divs de mas: el </form> y el <div class="modal-footer"> cerraban
        DENTRO del panel "Informacion General", antes de que ese panel
        cerrara, con lo cual el panel de Auditoria quedaba FUERA del <form> y
        fuera de .modal-content. El navegador acomoda lo que puede y por eso
        se veia mas o menos bien, pero la pestaña Auditoria no pertenecia al
        formulario. Habia ademas un <div> suelto alrededor de cada etiqueta,
        cerrado en el lugar equivocado, que partia la fila de campos.

     2. EL CODIGO NO SE VEIA. #codigo_impuesto era <input type="hidden">. Ahora es
        un campo visible y readonly, como en Compras y Marcas: es lo que se
        dice por telefono y lo que se busca en el listado.

        readonly y NO disabled: un campo disabled no viaja en el POST, y este
        valor es justamente lo que le dice al controlador si esto es un alta
        o una edicion.

     3. LOS CAMPOS NO TENIAN LIMITE NI TIPO. Ver la nota de cada uno mas
        abajo; en los dos casos SQL Server estaba recortando o rechazando en
        silencio.

     4. EL RESTO ES EL ESQUELETO DE MARCAS/COMPRAS: encabezado, pestanas,
        grilla de campos, auditoria y pie con Eliminar / Cancelar / Guardar.

     data-firmas-catalogos: la firma de los catalogos en el momento en que se
     armo esta pagina. El modal se arma UNA vez; si alguien agrega un estado
     mientras tenes esta pantalla abierta, no aparece hasta recargar. Al abrir
     el modal, el js del modulo pide las firmas -UNA consulta- y solo rearma
     el combo cuya firma cambio.
     ========================================================================= -->
<div id="modalimp" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true"
     data-firmas-catalogos='<?php echo htmlspecialchars(json_encode($cat->firmas()), ENT_QUOTES, "UTF-8"); ?>'>

  <!-- El ancho.

       Cuatro campos entran comodos en 3xl (48rem) con la grilla de cuatro
       columnas de abajo: un renglon, cada recuadro de un ancho razonable.
       Compras usa 95vw porque abajo lleva la grilla del detalle de la compra;
       aca eso quedaria gigante y vacio.

       tw-mx-4 deja aire a los lados en pantallas chicas. -->
  <div class="modal-dialog tw-w-full tw-max-w-3xl tw-mx-4 sm:tw-mx-auto m-auto">
    <div class="modal-content">

      <div class="modal-header">
        <h5 class="modal-title" id="lbltitulo"></h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>

      <!-- autocomplete="off": el navegador ofrecia valores de otros
           formularios en campos donde no tienen sentido. -->
      <form method="post" id="imp_form" autocomplete="off">
        <div class="modal-body">

          <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

          <!-- Aca iba un hidden "codususe" con el id de sesion. Se quito: el
               controlador toma el usuario de $_SESSION, porque un campo del
               formulario se edita desde el navegador y permitia guardar a
               nombre de otra persona. No lo repongas: el JS no lo lee. -->

          <div class="tw-flex tw-flex-col tw-flex-grow tw-overflow-hidden">
            <div class="tw-border-b tw-px-6 tw-shrink-0">
              <div class="tw-flex tw-flex-col">
                <h2 class="tw-text-xl tw-font-bold tw-text-black dark:tw-text-white">
                  Detalle del Impuesto
                </h2>
                <p class="tw-text-sm tw-text-black dark:tw-text-[#9da9b5]">
                  Nombre del impuesto, su porcentaje y su estado.
                </p>
              </div>

              <!-- ===========================================================
                   PESTANAS

                   Son <button type="button">, no <a href="#seccion">.

                   type="button" no es opcional: dentro de un <form>, un
                   <button> sin type es SUBMIT. Sin eso, cambiar de pestana
                   GUARDARIA el registro.

                   La clase .tab-compras sale de assets/css/compras.css, que
                   ya no es solo de Compras. Cual esta activa lo decide el js
                   del modulo con la clase 'activa'.
                   =========================================================== -->
              <nav class="tw-flex tw-space-x-4 -tw-mb-px" id="nav_impuestos">
                <button type="button" class="tab-compras activa" data-panel="impuestos-general">
                  <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
                  <span>Información General</span>
                </button>
                <button type="button" class="tab-compras" data-panel="impuestos-auditoria">
                  <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
                  <span>Auditoría</span>
                </button>
              </nav>
            </div>
          </div>

          <div class="tw-p-6">

            <div class="tw-space-y-6" id="impuestos-general">
              <header>
              <!-- El <h3> que decia "Información General" se saco: la pestana de
                   arriba ya lo dice. Dos veces el mismo titulo a diez pixeles
                   de distancia no agrega nada y empuja los campos hacia abajo. -->
              </header>

              <!-- ===== Codigo ===== -->
              <!-- EL CODIGO VA OCULTO, Y VA FUERA DE LA GRILLA.

                   Lo pone la base sola y nadie busca por numero: se busca
                   por nombre. Visible solo ocupaba una columna con una caja
                   gris que en un alta decia "(nuevo)".

                   Estaba ADENTRO de .grilla-campos, que es display:grid con
                   repeat(auto-fit, minmax(210px, 1fr)). Un input hidden no se
                   ve, pero igual es un item del grid y se come una celda: la
                   primera columna quedaba vacia y los campos corridos un
                   lugar. Afuera del contenedor eso no pasa.

                   PERO EL CAMPO SIGUE EXISTIENDO. Es el valor que le dice al
                   controlador si esto es un alta o una edicion, y el js del
                   modulo lo lee y lo escribe. Un hidden viaja en el POST
                   igual que un readonly; el que NO viaja es un disabled.
                   No lo vuelvas a poner visible. -->
              <input type="hidden" id="codigo_impuesto" name="codigo_impuesto"/>

              <div class="grilla-campos">

                <!-- ===== Nombre del Impuesto =====
                     maxlength="50", que es el largo real de la columna
                       tipo_impuesto.nombre_impuesto y tambien el del parametro
                       @NombreImpuesto del procedimiento. Sin el, SQL Server
                       corta al pasarse y no avisa: el usuario ve "Guardada
                       correctamente" y el nombre vuelve a medias. -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="nombre_impuesto">
                    Nombre del Impuesto <span class="tw-text-red-500">*</span>
                  </label>
                  <input
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="nombre_impuesto" name="nombre_impuesto" maxlength="50" required/>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Escribí el nombre del impuesto.</div>
                </div>

                <!-- ===== Porcentaje =====
                     type="number" y no type="text". La columna es
                       decimal(18,2): escribir "cinco" mandaba texto a un
                       parametro numerico y el procedimiento reventaba con un
                       error de conversion, que sin dataType json llegaba como
                       HTML y no se veia. step="0.01" son los dos decimales de
                       la columna. -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="porcentaje_impuesto">
                    Porcentaje <span class="tw-text-red-500">*</span>
                  </label>
                  <input
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="number" id="porcentaje_impuesto" name="porcentaje_impuesto" step="0.01" min="0" max="100" required/>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Escribí el porcentaje, con hasta dos decimales.</div>
                </div>

                <!-- ===== Estado ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codesta">
                    Estado <span class="tw-text-red-500">*</span>
                  </label>
                  <select
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    id="codesta" name="codesta" required>
                    <option selected disabled value="">Seleccione un estado</option>
                    <?php opciones($cat->estados()); ?>
                  </select>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Seleccione un estado.</div>
                </div>

              </div>
            </div>

            <!-- =============================================================
                 AUDITORIA

                 Los cinco campos van DESHABILITADOS. Son el registro de lo
                 que paso, no datos que alguien cargue: los llena el servidor
                 y no se pueden tocar. Tampoco llevan name=, asi que no viajan
                 en el POST ni aunque alguien les saque el disabled desde el
                 navegador.

                 El orden es alta y quien creo juntos, despues modificacion y
                 quien modifico, y la baja al final.

                 Arranca oculta porque la pestana activa es "Informacion
                 General"; el JS la muestra al cambiar de pestana, y esconde
                 la solapa entera en un alta -donde los cinco estarian vacios-.
                 ============================================================= -->
            <div id="impuestos-auditoria" class="tw-mt-8" style="display:none">
              <div class="tw-space-y-6">
                <header>
                  <!-- El titulo "Auditoría" se saco: la pestana de arriba ya lo dice.
                       Dos veces el mismo texto a diez pixeles de distancia no agrega
                       nada y empuja los campos hacia abajo. -->
                  <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
                    Historial de creación y modificaciones del registro.
                  </p>
                </header>

                <div class="grilla-auditoria">

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_alta">
                      Fecha de Alta
                    </label>
                    <input type="text" id="aud_fecha_alta" disabled class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_creada_por">
                      Creado por
                    </label>
                    <input type="text" id="aud_creada_por" disabled class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_modificacion">
                      Última Modificación
                    </label>
                    <input type="text" id="aud_fecha_modificacion" disabled class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_modificada_por">
                      Modificado por
                    </label>
                    <input type="text" id="aud_modificada_por" disabled class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_baja">
                      Fecha de Baja
                    </label>
                    <input type="text" id="aud_fecha_baja" disabled class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                </div>
              </div>
            </div>

          </div>
        </div>

        <!-- Pie, con el mismo aspecto que el de Compras y Marcas. -->
        <div class="tw-flex tw-items-center tw-px-6 tw-py-4 tw-border-t tw-border-white dark:tw-border-white tw-space-x-3 tw-shrink-0">

          <!-- EL AVISO DE CAMPOS OBLIGATORIOS VA ACA, Y EN UN SOLO LUGAR.

               Estaba arriba de todo, adentro del panel "Informacion General",
               como "Los campos con * son obligatorios". Dos problemas:

               1. Al cambiar a la pestana Auditoria el aviso desaparecia, y
                  los asteriscos de la otra pestana quedaban sin explicacion.
               2. En el resto de los formularios -Unidades, Marcas, Almacenes,
                  Tipos, Niveles, Productos- el aviso ya estaba en el pie. Uno
                  arriba y otro abajo segun la pantalla es justo lo que hace
                  dudar de si dicen lo mismo.

               En el pie se ve siempre, en cualquier pestana, y al lado del
               boton de Guardar, que es cuando importa. El tw-justify-end de
               la linea de arriba se saco: con el aviso a la izquierda, lo que
               empuja los botones a la derecha es el tw-flex-grow de aca. -->
          <p class="tw-flex-grow tw-text-xs tw-text-gray-500 dark:tw-text-gray-400 tw-m-0">
            <span class="tw-text-red-500">*</span> Campo obligatorio
          </p>

          <!-- ===============================================================
               ELIMINAR

               type="button" y NO submit: dentro de un <form>, un <button>
               sin type -o con type="submit"- envia el formulario. Un boton
               de borrar que ademas guarda seria lo peor de los dos mundos.

               Arranca oculto: en un alta no hay nada que borrar. Lo muestra
               el js del modulo cuando #codigo_impuesto tiene valor.

               tw-mr-auto lo deja a la IZQUIERDA del pie, lejos de Cancelar y
               Guardar: es la unica accion irreversible del formulario y no
               tiene que estar pegada a la que se aprieta siempre.
               =============================================================== -->
          <button type="button" id="btneliminar" style="display:none"
            class="tw-mr-auto tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-red-600 hover:tw-bg-red-700">
            Eliminar
          </button>

          <button type="button" id="btncancelar" data-bs-dismiss="modal"
            class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-gray-700 dark:tw-text-gray-300 tw-bg-white dark:tw-bg-transparent tw-border hover:tw-bg-gray-50 dark:hover:tw-bg-gray-700">
            Cancelar
          </button>

          <button type="submit" id="btnguardar"
            class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-blue-600 hover:tw-bg-blue-700">
            Guardar
          </button>
        </div>

      </form>
    </div>
  </div>
</div>
