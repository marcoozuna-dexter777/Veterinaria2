<?php
/* Este archivo es un fragmento: lo incluye vistas/Compras/index.php. No se
   sirve solo, pero estaba en el docroot y nada impedia pedirlo por URL
   (http://localhost/Veterinaria2/vistas/Compras/formulario_compras.php).

   Pedido asi no tiene conexion.php cargado, asi que moria con un fatal
   "Class Catalogos not found"... que XAMPP imprime en pantalla con la ruta
   absoluta del archivo: le regala a cualquiera la estructura de carpetas
   del servidor. Y el dia que ese require exista por otro camino, la
   respuesta serian los combos completos -proveedores, almacenes,
   depositos- servidos a alguien sin sesion.

   SCRIPT_FILENAME es el archivo que el servidor eligio ejecutar. Si
   coincide con este, es que lo pidieron directo. realpath() en las dos
   puntas porque en Windows la misma ruta puede llegar con \ o / y con
   distinta caja. */
if (realpath(__FILE__) === realpath($_SERVER["SCRIPT_FILENAME"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* Segunda barrera, para el caso de que lo incluya una pagina que no exige
   login. index.php ya lo hace, pero el fragmento no deberia depender de que
   quien lo incluya se acuerde. */
if (!isset($_SESSION["codusu"])) {
    http_response_code(403);
    exit("Acceso denegado.");
}

/* Los <select> de abajo se llenan desde modelos/Catalogos.php, que
   conexion/conexion.php ya dejo cargado. Una sola instancia para los 6
   combos: Conectar reusa su PDO, asi que es una sola conexion por request.
   Antes cada combo abria la suya con la password escrita al lado. */
$cat = new Catalogos();

/* Token anti-CSRF.

   Se genera ACA y no en conexion.php a proposito: conexion.php lo comparte
   todo el sistema y por ahora solo Compras valida el token. Cuando se migren
   los demas modulos convendra subirlo, pero mientras tanto este cambio no
   toca a nadie mas.

   random_bytes() es un generador criptografico: el valor no se puede adivinar
   ni deducir. Una pagina de otro sitio no puede leerlo (no tiene acceso al
   HTML de esta) ni reproducirlo, y sin el las escrituras se rechazan. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!-- Este archivo es un fragmento: index.php lo incluye dentro de su <body>.
     Por eso ya no carga nada aca.

     Lo que estaba en este lugar (dos bloques <style>, las dos fuentes de
     Google y el script de Tailwind) se movio al <head> de
     vistas/Compras/index.php y a assets/css/compras.css. Un <link>, un
     <script> o un <style> escritos en medio del <body> igual funcionan,
     pero llegan cuando el navegador ya empezo a pintar y lo obligan a
     rehacer el calculo de estilos; ademas el CSS embebido en el HTML no se
     puede cachear, porque viaja de nuevo en cada request.

     Si algun estilo nuevo hace falta para este formulario, va en
     assets/css/compras.css, no aca. -->

<!-- Firmas de los catalogos en el momento en que se armo esta pagina.

     Al abrir el modal, funciones_compras.js le pregunta al servidor las
     firmas actuales y las compara con estas. Solo vuelve a pedir el catalogo
     cuya firma cambio, asi que en el uso normal -que es que no cambio nada-
     el costo es una sola consulta y ningun combo se rearma.

     Va como JSON dentro de un data-, no como <script>, para no depender del
     orden de carga: cuando el JS corre, el atributo ya esta en el DOM. -->

<div id="modalcomp" class="modal fade" tabindex="-1"
     data-firmas-catalogos='<?php echo htmlspecialchars(json_encode($cat->firmas()), ENT_QUOTES, "UTF-8"); ?>'>
<div class="modal-dialog tw-w-full tw-max-w-[95vw] tw-h-[95vh] m-auto">     
    <div class="modal-content tw-h-full">

            <div class="modal-header">
                <h5 class="modal-title" id="lbltitulo"></h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>
            <!-- TODO:Formulario de Mantenimiento -->
         <!-- autocomplete="off": el navegador ofrecia valores de otros formularios en
     campos como fecha o total, que aca no tienen sentido. -->
         <form method="post" id="comp_form" class="tw-h-full" autocomplete="off">
       <div class="modal-body tw-h-[calc(95vh-100px)] tw-overflow-y-auto">                
                <input type="hidden" name="csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                <!-- De que solicitud de compra sale esta orden. Lo carga el JS
                     cuando se entra con ?desde_solicitud=<codigo>, y viaja en el
                     POST del alta. Vacio = compra suelta, que es lo normal.

                     Que venga del navegador no lo hace peligroso: el
                     procedimiento comprueba que la solicitud exista, este
                     APROBADA y no haya generado otra orden, y hay un indice
                     unico filtrado que lo garantiza. -->
                <input type="hidden" id="codigo_solicitud" name="codigo_solicitud" value=""/>

                <!-- El aviso de origen. Lo muestra el JS; en una compra suelta
                     no se ve. -->
                <div id="aviso_origen_sc" style="display:none"
                     class="tw-mx-6 tw-mt-4 tw-rounded-lg tw-border tw-border-blue-300 tw-bg-blue-50 dark:tw-bg-blue-950 tw-px-4 tw-py-2 tw-text-sm tw-text-blue-800 dark:tw-text-blue-200">
                </div>

                    <div>
<div class="tw-flex tw-flex-col tw-flex-grow tw-overflow-hidden">
  <div class="tw-border-b tw-px-6 tw-shrink-0">
    <div class="tw-flex tw-flex-col">
      <h2 class="tw-text-xl tw-font-bold tw-text-black dark:tw-text-white">
        Detalle de la Compra
      </h2>
      <p class="tw-text-sm tw-text-black dark:tw-text-[#9da9b5]">
        Complete la cabecera y cargue los productos de la compra.
      </p>
    </div>

    <nav class="tw-flex tw-space-x-4 -tw-mb-px" id="nav_compras">

      <button type="button" class="tab-compras activa" data-panel="informacion-general">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">description</span>
        <span>Información General</span>
      </button>

      <button type="button" class="tab-compras" data-panel="bloque_aprobaciones">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">approval</span>
        <span>Aprobaciones</span>
      </button>

      <button type="button" class="tab-compras" data-panel="bloque_auditoria">
        <span class="material-symbols-outlined tw-mr-2 tw-text-lg">history</span>
        <span>Auditoría</span>
      </button>

    </nav>
  </div>
</div>
<!-- Un solo contenedor para el cuerpo, antes eran dos.

     El de afuera llevaba tw-flex-grow tw-overflow-y-auto. tw-flex-grow no
     hacia nada (su padre no es flex) y el scroll ya lo maneja .modal-body,
     que es el unico con alto fijo. Como este div no tiene alto propio nunca
     llegaba a scrollear, pero el dia que lo hiciera quedaban dos barras
     verticales, una dentro de la otra.

     tw-p-6 en vez de tw-p-8: alinea el contenido con el encabezado de
     arriba, que usa tw-px-6, y con el pie. -->
  <div class="tw-p-6">

    <div class="tw-space-y-6" id="informacion-general">
      <header>
              <!-- El <h3> que decia "Información General" se saco: la pestana de
                   arriba ya lo dice. Dos veces el mismo titulo a diez pixeles
                   de distancia no agrega nada y empuja los campos hacia abajo. -->
        <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
          Datos de la cabecera: fecha, proveedor, almacén y condiciones.
        </p>
      </header>

<!-- tw-grid-cols-2 lg:tw-grid-cols-4: de 1024px para arriba son las
     mismas 4 columnas de siempre; por debajo pasan a 2 en vez de
     espicharse. Antes eran 4 fijas a cualquier ancho. -->
<!-- EL CODIGO VA OCULTO, Y VA FUERA DE LA GRILLA.

     Lo pone la base sola y nadie busca por numero: se busca por nombre.
     Visible solo ocupaba una columna con una caja gris que en un alta
     decia "(nuevo)".

     Estaba envuelto en un <div class="tw-flex tw-flex-col"> ADENTRO del
     grid. Un input hidden no se ve, pero su div contenedor si cuenta como
     celda: el grid le reservaba la primera de las cuatro columnas y la
     fila de la cabecera arrancaba con un hueco, con Fecha corrida un
     lugar. Sacado de la grilla, las cuatro columnas quedan para los
     campos que de verdad se ven.

     PERO EL CAMPO SIGUE EXISTIENDO. Es el valor que le dice al
     controlador si esto es un alta o una edicion, y el js del modulo lo
     lee y lo escribe. Un hidden viaja en el POST igual que un readonly;
     el que NO viaja es un disabled. No lo vuelvas a poner visible. -->
<input type="hidden" id="codigo_compras" name="codigo_compras"/>

<div class="tw-grid tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-4">

    <div class="tw-flex tw-flex-col">
  <label 
    class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" 
    for="fecha">
    Fecha
  </label>
  <!-- required: el servidor ya la exige (ver $campos_requeridos en el
       controlador); esto hace que el navegador avise antes de mandar.
       min/max son tope de cordura contra errores de tipeo: un año de 3 o 5
       digitos, o el 1900-01-01 que quedaba cuando la fecha llegaba vacia.
       NO acotan a "no futuro" a proposito: una compra puede fecharse
       adelante y eso es decision del negocio, no del formulario. -->
  <input
    type="date"
    class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
    id="fecha"
    name="fecha"
    min="2000-01-01"
    max="2100-12-31"
    required
  />
  <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
    Indique una fecha valida.</div>
</div>

        <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="estado_txt">
            Estado
          </label>
          <!-- 2026-09-20: era un <select>. El estado NO se elige: lo escribe el
               circuito de aprobacion (Borrador -> En aprobacion -> Aprobado o
               Rechazado), igual que en Solicitud de Compra. Dejarlo elegible
               permitia poner "Aprobado" a mano y saltarse los niveles enteros.

               Sigue siendo un codesta de dbo.estados; lo que se muestra es su
               nombre. El <input> es disabled y NO tiene name, asi que no viaja
               en el POST. El controlador ya no lo pide y el procedimiento lo
               ignora. -->
          <input type="text" id="estado_txt" disabled value="Borrador"
            class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"/>
        </div>

            <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codprov">
            Proveedor <span class="tw-text-red-500">*</span>
          </label>
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codprov"
            name="codprov"
            required
>
            <option selected disabled value="">Seleccione un proveedor</option>
            <?php opciones($cat->proveedores()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione un proveedor.</div>
        </div>

      </div>

<div class="tw-grid tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-4">
      
    
     <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codigo_almacen">
            Almacen <span class="tw-text-red-500">*</span>
          </label>
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codigo_almacen"
            name="codigo_almacen"
            required
>
            <option selected disabled value="">Seleccione un almacén</option>
            <?php opciones($cat->almacenes()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione un almacén.</div>
         </div>   
 <div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codigo_tipo_de_monedas">
            Moneda <span class="tw-text-red-500">*</span>
          </label>
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codigo_tipo_de_monedas"
            name="codigo_tipo_de_monedas"
            required
>
            <option selected disabled value="">Seleccione una moneda</option>
            <?php opciones($cat->monedas()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione una moneda.</div>
   </div>         
<div class="tw-flex tw-flex-col">
          <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="codigo_centro_costo">
            Centro de Costo <span class="tw-text-red-500">*</span>
          </label>
          <select
            class="tw-peer tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
            id="codigo_centro_costo"
            name="codigo_centro_costo"
            required
>
            <option selected disabled value="">Seleccione un centro de costo</option>
            <?php opciones($cat->centros_costo()); ?>
          </select>
          <div class="tw-text-red-500 tw-text-xs tw-mt-1 tw-hidden peer-invalid:tw-block">
            Seleccione un centro de costo.</div>
        </div>

<!-- ===== Si los precios de esta compra llevan IVA =====

     POR QUE EXISTE: el mismo precio se usa para dos cosas que necesitan
     respuestas opuestas. El COSTO DE STOCK tiene que ser NETO, porque el
     IVA credito se recupera y no es costo de la mercaderia. El TOTAL
     PROPUESTO DE LA FACTURA tiene que ser CON IVA, porque el total del
     papel paraguayo lo incluye. Sin este dato uno de los dos esta mal
     siempre, y ninguno de los dos avisa.

     Depende del proveedor, asi que no se puede fijar una convencion de una
     vez: hay que decirlo en cada compra.

     EL HIDDEN NO SOBRA. Un checkbox sin marcar NO VIAJA en el POST, asi
     que al destildarlo el servidor no recibiria nada y no habria forma de
     distinguir "lo destildaron" de "no vino". El hidden viaja siempre con
     0 o 1 y es el que lee el controlador; el checkbox solo lo mueve. -->
<div class="tw-flex tw-flex-col">
  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="precios_con_iva_chk">
    Precios
  </label>
  <div class="tw-flex tw-items-center tw-h-11">
    <input type="hidden" id="precios_con_iva" name="precios_con_iva" value="0"/>
    <input type="checkbox" id="precios_con_iva_chk"
           class="tw-h-4 tw-w-4 tw-rounded tw-border-black tw-mr-2"/>
    <label class="tw-text-sm tw-text-black dark:tw-text-gray-300 tw-mb-0" for="precios_con_iva_chk">
      Con IVA incluido
    </label>
  </div>
  <div class="tw-text-xs tw-text-gray-500 tw-mt-1">
    Destildado = los precios son netos y el IVA se suma aparte.
  </div>
</div>

<!-- Aca estaba el combo Deposito.

     Se saco porque deposito y almacen eran la misma cosa duplicada: dos
     listas de lugares sin ninguna relacion declarada entre ellas -deposito
     tenia Asuncion y CDE, almacenes tiene San Lorenzo, San Antonio y Nemby-.
     Nada impedia guardar "Deposito: Ciudad del Este, Almacen: Nemby", una
     compra que dice dos cosas que no pueden ser ciertas a la vez.

     Queda solo Almacen, que es el nivel mas especifico. Si algun dia hace
     falta la zona, el camino correcto es que almacenes tenga su propia
     columna de zona y que se deduzca del almacen, no guardar las dos por
     separado y esperar que coincidan. -->

<div class="tw-flex tw-flex-col">
  <label class="tw-text-sm tw-font-medium tw-text-black dark:tw-text-gray-300 tw-pb-2" for="total_compras">
    Total
  </label>
  <!-- readonly y no disabled: un campo disabled no viaja en el POST, y aunque
       hoy el controlador ignora este valor (el total lo recalcula el
       procedimiento sumando el detalle), sacarlo del envio cambiaria el
       contrato sin necesidad. readonly deja el campo visible, seleccionable y
       copiable, pero no editable. -->
  <input
    class="tw-w-full tw-rounded-lg tw-text-black dark:tw-text-[#9da9b5] tw-border tw-border-black dark:tw-border-black dark:tw-bg-[#1a252f] tw-h-11 tw-px-4 tw-text-sm"
    id="total_compras"
    name="total_compras"
    readonly
  />
 
</div>
         </div>   
   <!-- El segundo bloque <style> estaba aca, entre el formulario y la tabla
        del detalle: la regla que oculta los avisos rojos hasta el primer
        intento de guardado, el resaltado de la fila seleccionada y los
        ajustes de DataTables para el hueco entre encabezado y filas.
        Todo eso vive ahora en assets/css/compras.css, con sus comentarios.
        Ninguna de esas reglas depende del orden de carga: la del formulario
        gana por especificidad (lleva #comp_form) y las de DataTables llevan
        id + !important. -->

<div>


<table id="tabla_datos_compras" class="table table-bordered">

    <thead>
        <tr>
        </tr>
    </thead>

</table>
</div>



        </div>

<!-- =====================================================================
     AUDITORIA

     Los cinco campos son de SOLO LECTURA y los llena el servidor: son el
     registro de lo que paso, no datos que alguien cargue. Por eso no llevan
     name= -no viajan en el POST- y son <div>, no <input> deshabilitado: un
     input, aunque este disabled, invita a escribir. Esto se lee y ya.

     En un alta se ven vacios, igual que en Productos: la seccion esta
     siempre, y son los datos los que todavia no existen.
     ===================================================================== -->
<!-- =====================================================================
     AUDITORIA

     Mismo aspecto que la pestana de Productos: label arriba, caja abajo, en
     una grilla de 4 columnas que baja a 2 y a 1 en pantallas chicas.

     Los cinco campos van DESHABILITADOS. Son el registro de lo que paso, no
     datos que alguien cargue: los llena el servidor y no se pueden tocar.
     Tampoco llevan name=, asi que no viajan en el POST ni aunque alguien les
     saque el disabled desde el navegador. El fondo gris que se ve sale de la
     regla input:disabled de assets/css/compras.css.

     Arranca oculta porque la pestana activa es "Informacion General"; el
     JS la muestra al cambiar de pestana. En un alta se ve vacia.
     ===================================================================== -->
<!-- =====================================================================
     APROBACIONES

     En que punto del circuito esta la orden y por donde paso. Se llena por
     ajax con lo que devuelve op=buscar_2: los niveles no estan escritos aca
     porque los configura la empresa y cambian.

     Es el MISMO circuito y los MISMOS niveles que las solicitudes: la tabla
     dbo.Aprobaciones distingue los dos documentos por (origen,
     codigo_origen), y dbo.Niveles_Aprobacion es una sola lista.

     En un alta esta pestana se esconde entera, igual que Auditoria: no hay
     circuito hasta que la compra existe.
     ===================================================================== -->
<div id="bloque_aprobaciones" class="tw-mt-8" style="display:none">

  <div class="tw-space-y-6">
    <header>
      <!-- El titulo "Aprobaciones" se saco: la pestana de arriba ya lo dice.
           Dos veces el mismo texto a diez pixeles de distancia no agrega
           nada y empuja los campos hacia abajo. -->
      <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
        Por dónde pasó la orden y quién respondió en cada nivel.
      </p>
    </header>

    <div id="aprob_estado" class="tw-text-sm"></div>

    <div class="tw-overflow-x-auto">
      <table class="table table-sm" id="tabla_aprobaciones">
        <thead>
          <tr>
            <th>Nivel</th>
            <th>Rol</th>
            <th>Resultado</th>
            <th>Respondió</th>
            <th>Fecha</th>
            <th>Comentario</th>
          </tr>
        </thead>
        <tbody></tbody>
      </table>
    </div>
  </div>
</div>

<div id="bloque_auditoria" class="tw-mt-8" style="display:none">

  <div class="tw-space-y-6" id="auditoria">
    <header>
      <!-- El titulo "Auditoría" se saco: la pestana de arriba ya lo dice.
           Dos veces el mismo texto a diez pixeles de distancia no agrega
           nada y empuja los campos hacia abajo. -->
      <p class="tw-text-sm tw-text-gray-500 dark:tw-text-gray-400">
        Historial de creación y modificaciones de la compra.
      </p>
    </header>

    <div class="tw-grid tw-grid-cols-1 md:tw-grid-cols-2 lg:tw-grid-cols-4 tw-gap-6">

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
<!-- Footer -->
<div class="tw-flex tw-items-center tw-justify-end tw-px-6 tw-py-4 tw-border-t tw-border-white dark:tw-border-white tw-space-x-3 tw-shrink-0">

  <!-- ===================================================================
       ELIMINAR

       type="button" y NO submit: dentro de un <form>, un <button> sin type
       -o con type="submit"- envia el formulario. Un boton de borrar que
       ademas guarda seria lo peor de los dos mundos.

       Arranca oculto: en un alta no hay nada que borrar. Lo muestra
       actualizarBotonEliminar() en funciones_compras.js, cuando
       #codigo_compras tiene valor.

       Va separado de los otros dos por tw-mr-auto: queda a la IZQUIERDA del
       pie, lejos de Cancelar y Guardar. Es la unica accion irreversible del
       formulario y no tiene que estar pegada a la que se aprieta siempre.
       =================================================================== -->
  <button type="button" id="btneliminar" style="display:none"
    class="tw-mr-auto tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-red-600 hover:tw-bg-red-700">
    Eliminar
  </button>

  <!-- Los tres botones del circuito. Arrancan ocultos y los muestra
       actualizarBotonesAprobacionCompra() segun lo que devuelve el servidor:
       "Enviar" solo a quien creo la orden, mientras este en borrador o
       rechazada, y "Aprobar"/"Rechazar" solo a quien tiene el rol del nivel
       en el que esta parada. Que esten escondidos no es la seguridad: el
       procedimiento vuelve a comprobar todo antes de escribir. -->
  <button type="button" id="btnenviar" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-blue-600 hover:tw-bg-blue-700">
    Enviar a aprobación
  </button>

  <button type="button" id="btnrechazar" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-amber-600 hover:tw-bg-amber-700">
    Rechazar
  </button>

  <button type="button" id="btnaprobar" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-green-600 hover:tw-bg-green-700">
    Aprobar
  </button>

  <!-- Solo con la orden APROBADA, mientras le falte algo por llegar, y a
       quien tiene Guardar sobre la pantalla de Recepcion. Lleva al alta de
       recepcion con esta OC ya elegida y sus renglones pendientes cargados.
       El procedimiento GuardarRecepcion vuelve a comprobar todo. -->
  <button type="button" id="btngenerarRM" style="display:none"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-indigo-600 hover:tw-bg-indigo-700">
    Generar recepción
  </button>

  <button type="button" id="btncancelar" data-bs-dismiss="modal"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-gray-700 dark:tw-text-gray-300 tw-bg-white dark:tw-bg-transparent tw-border hover:tw-bg-gray-50 dark:hover:tw-bg-gray-700">
    Cancelar
  </button>
  <button type="submit" id="btnguardar"
    class="tw-px-4 tw-py-2 tw-rounded-lg tw-text-sm tw-font-semibold tw-text-white tw-bg-primary hover:tw-bg-primary/90">
    Guardar Cambios
  </button>
</div>

</div>
</div>   

                        </div>
                    </div>               
                </div>

