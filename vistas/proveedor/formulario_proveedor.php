<?php
/* =========================================================================
   Este archivo es un fragmento: lo incluye vistas/proveedor/index.php.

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

/* Los dos combos salen de modelos/Catalogos.php, que conexion/conexion.php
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
     QUE SE REHIZO DE ESTE ARCHIVO, Y POR QUE

     1. EL COMBO "CIUDAD" LISTABA ESTADOS.

        Estaba asi:

            label  ->  "Ciudad"
            select id="codciu" name="codciu" required
              option ->  "Seleccione estado"
              y adentro, la llamada a  opciones( ... ->estados() )

        Es el bloque del combo Estado de al lado, copiado y con la etiqueta
        cambiada. La lista mostraba Pendiente / Procesando / Enviado, y como
        el campo es required, al guardar se escribia un CODIGO DE ESTADO en
        Proveedores.codciu. Ahora usa el catalogo de ciudades, que se agrego
        a modelos/Catalogos.php.

     2. FALTABAN DOS </div> Y EL PIE ESTABA ADENTRO DE LA PRIMERA PESTANA.

        El </form> y el <div class="modal-footer"> cerraban DENTRO del panel
        "Informacion General", antes de que ese panel cerrara. El navegador
        acomoda lo que puede, y por eso se veia mas o menos bien, pero el
        panel de Auditoria quedaba FUERA del <form> y fuera de .modal-content.
        Contando etiquetas, el archivo terminaba con dos <div> sin cerrar.

     3. EL CODIGO NO SE VEIA.

        #codprov era <input type="hidden">. Ahora es un campo visible y
        readonly, como #codigo_marca en Marcas y el codigo en Compras: es lo
        que se dice por telefono y lo que se busca en el listado.

        readonly y NO disabled: un campo disabled no viaja en el POST, y este
        valor es justamente lo que le dice al controlador si esto es un alta o
        una edicion.

     4. EL ID DEL SITIO WEB ESTABA EN MINUSCULA Y EL JS LO BUSCABA EN
        MAYUSCULA.

            <input id="sitioWeb" ...>      pero      $('#SitioWeb').val(...)

        En HTML el id distingue mayusculas, asi que el selector no encontraba
        nada y el Sitio Web nunca se cargaba al editar. El name se deja en
        sitioWeb, que es lo que lee el controlador.

     5. EL RESTO ES EL ESQUELETO DE MARCAS/COMPRAS: encabezado, pestanas,
        grilla de campos, auditoria y pie con Eliminar / Cancelar / Guardar.

     data-firmas-catalogos: la firma de los catalogos en el momento en que se
     armo esta pagina. El modal se arma UNA vez; si alguien da de alta una
     ciudad mientras tenes Proveedores abierto, no aparece hasta recargar. Al
     abrir el modal, funciones_proveedor.js pide las firmas -UNA consulta- y
     solo rearma el combo cuya firma cambio.
     ========================================================================= -->
<div id="modalprov" class="modal fade" tabindex="-1" aria-labelledby="lbltitulo" aria-hidden="true"
     data-firmas-catalogos='<?php echo htmlspecialchars(json_encode($cat->firmas()), ENT_QUOTES, "UTF-8"); ?>'>

  <!-- El ancho.

       Compras usa 95vw porque abajo lleva la grilla del detalle de la compra;
       para doce campos eso queda gigante y vacio. 5xl son 64rem: con la
       grilla de cuatro columnas de abajo, los doce campos entran en cuatro
       renglones y cada recuadro queda de un ancho comodo, sin que sobre
       pantalla a los costados.

       tw-mx-4 deja aire a los lados en pantallas chicas; sin eso el modal
       toca los bordes. -->
  <div class="modal-dialog tw-w-full tw-max-w-5xl tw-mx-4 sm:tw-mx-auto m-auto">
    <div class="modal-content">

      <div class="modal-header">
        <h5 class="modal-title" id="lbltitulo"></h5>
        <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
      </div>

      <!-- autocomplete="off": el navegador ofrecia valores de otros
           formularios en campos donde no tienen sentido. -->
      <form method="post" id="prov_form" autocomplete="off">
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
                  Detalle del Proveedor
                </h2>
                <p class="tw-text-sm tw-text-black dark:tw-text-[#9da9b5]">
                  Datos de contacto, ubicación y estado del proveedor.
                </p>
              </div>

              <!-- ===========================================================
                   PESTANAS

                   Son <button type="button">, no <a href="#seccion">.

                   type="button" no es opcional: dentro de un <form>, un
                   <button> sin type es SUBMIT. Sin eso, cambiar de pestana
                   GUARDARIA el proveedor.

                   La clase .tab-compras sale de assets/css/compras.css, que
                   ya no es solo de Compras. Cual esta activa lo decide
                   funciones_proveedor.js con la clase 'activa'; aca solo se
                   marca cual arranca.
                   =========================================================== -->
              <nav class="tw-flex tw-space-x-4 -tw-mb-px" id="nav_proveedor">
                <button type="button" class="tab-compras activa" data-panel="proveedor-general">
                  <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
                  <span>Información General</span>
                </button>
                <button type="button" class="tab-compras" data-panel="proveedor-auditoria">
                  <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
                  <span>Auditoría</span>
                </button>
              </nav>
            </div>
          </div>

          <div class="tw-p-6">

            <div class="tw-space-y-6" id="proveedor-general">
              <header>
                <!-- El titulo "Información General" se saco: la pestana de arriba ya lo dice.
                     Dos veces el mismo texto a diez pixeles de distancia no agrega
                     nada y empuja los campos hacia abajo. -->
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
              <input type="hidden" id="codprov" name="codprov"/>

              <div class="grilla-campos">

                <!-- ===== Nombre ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="nomprov">
                    Nombre <span class="tw-text-red-500">*</span>
                  </label>
                  <!-- maxlength segun la columna real: Proveedores.nomprov es
                       nvarchar(100). Sin el, SQL Server corta sin avisar y el
                       usuario ve "Guardado correctamente" sobre un nombre a
                       medias. Lo mismo vale para todos los de abajo. -->
                  <input
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="nomprov" name="nomprov" maxlength="100" required/>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Escribí el nombre del proveedor.</div>
                </div>

                <!-- ===== Contacto ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="contacto">
                    Contacto
                  </label>
                  <input
                    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="contacto" name="contacto" maxlength="100"/>
                </div>

                <!-- ===== Telefono ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="telefono">
                    Teléfono
                  </label>
                  <input
                    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="tel" id="telefono" name="telefono" maxlength="20"/>
                </div>

                <!-- ===== Email =====
                     type="email" y no type="text": asi el navegador rechaza
                     "casa" antes de que viaje, y en el telefono muestra el
                     teclado con la arroba. -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="email">
                    Email
                  </label>
                  <input
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="email" id="email" name="email" maxlength="100"/>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Revisá el email.</div>
                </div>

                <!-- ===== RUC ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="ruc">
                    RUC <span class="tw-text-red-500">*</span>
                  </label>
                  <input
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="ruc" name="ruc" maxlength="20" required/>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Escribí el RUC.</div>
                </div>

                <!-- ===== Direccion ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="direccion">
                    Dirección
                  </label>
                  <input
                    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="direccion" name="direccion" maxlength="200"/>
                </div>

                <!-- ===== Ciudad =====
                     ESTE es el combo que listaba estados. Ver el encabezado
                     del archivo. -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codciu">
                    Ciudad <span class="tw-text-red-500">*</span>
                  </label>
                  <select
                    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    id="codciu" name="codciu" required>
                    <option selected disabled value="">Seleccione una ciudad</option>
                    <?php opciones($cat->ciudades()); ?>
                  </select>
                  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
                    Seleccione una ciudad.</div>
                </div>

                <!-- ===== Codigo Postal ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="CodigoPostal">
                    Código Postal
                  </label>
                  <input
                    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="CodigoPostal" name="CodigoPostal" maxlength="20"/>
                </div>

                <!-- ===== Pais ===== -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="pais">
                    País
                  </label>
                  <input
                    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="pais" name="pais" maxlength="50"/>
                </div>

                <!-- ===== Sitio Web =====
                     id="sitioWeb", igual que el name. Antes el id estaba en
                     minuscula y el JS buscaba "#SitioWeb": en HTML el id
                     distingue mayusculas, asi que el campo nunca se llenaba. -->
                <div class="tw-flex tw-flex-col">
                  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="sitioWeb">
                    Sitio Web
                  </label>
                  <input
                    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
                    type="text" id="sitioWeb" name="sitioWeb" maxlength="100"/>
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
            <div id="proveedor-auditoria" class="tw-mt-8" style="display:none">
              <div class="tw-space-y-6">
                <header>
                  <!-- El titulo "Auditoría" se saco: la pestana de arriba ya lo dice.
                       Dos veces el mismo texto a diez pixeles de distancia no agrega
                       nada y empuja los campos hacia abajo. -->
                  <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
                    Historial de creación y modificaciones del proveedor.
                  </p>
                </header>

                <div class="grilla-auditoria">

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_alta">
                      Fecha de Alta
                    </label>
                    <input type="text" id="aud_fecha_alta" disabled
                      class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_creada_por">
                      Creado por
                    </label>
                    <input type="text" id="aud_creada_por" disabled
                      class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_modificacion">
                      Última Modificación
                    </label>
                    <input type="text" id="aud_fecha_modificacion" disabled
                      class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_modificada_por">
                      Modificado por
                    </label>
                    <input type="text" id="aud_modificada_por" disabled
                      class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                  <div class="tw-flex tw-flex-col">
                    <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="aud_fecha_baja">
                      Fecha de Baja
                    </label>
                    <input type="text" id="aud_fecha_baja" disabled
                      class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
                  </div>

                </div>
              </div>
            </div>

          </div>
        </div>

        <!-- Pie, con el mismo aspecto que el de Compras y Marcas. -->
        <div class="tw-flex tw-items-center tw-px-6 tw-py-4 tw-border-t tw-border-white dark:tw-border-white tw-space-x-3 tw-shrink-0">

          <!-- EL AVISO DE CAMPOS OBLIGATORIOS, EN UN SOLO LUGAR.

               Estaba arriba, adentro del panel "Informacion General": al
               pasar a Auditoria desaparecia y los asteriscos quedaban sin
               explicacion. Y en el resto del sistema ya vivia en el pie.
               Aca se ve siempre, en cualquier pestana, y al lado de Guardar.

               El tw-justify-end de arriba se saco: ahora lo que empuja los
               botones a la derecha es el tw-flex-grow de este parrafo. -->
          <p class="tw-flex-grow tw-text-xs tw-text-gray-500 dark:tw-text-gray-400 tw-m-0">
            <span class="tw-text-red-500">*</span> Campo obligatorio
          </p>

          <!-- ===============================================================
               ELIMINAR

               type="button" y NO submit: dentro de un <form>, un <button>
               sin type -o con type="submit"- envia el formulario. Un boton
               de borrar que ademas guarda seria lo peor de los dos mundos.

               Arranca oculto: en un alta no hay nada que borrar. Lo muestra
               actualizarBotonEliminarProv() en funciones_proveedor.js, cuando
               #codprov tiene valor.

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
