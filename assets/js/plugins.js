/* ===========================================================================
   plugins.js - CARGADOR DE TRES LIBRERIAS OPCIONALES

   QUE HACIA ANTES Y POR QUE ESTABA MAL. El archivo original de la plantilla
   Velzon tenia una sola linea, y tenia DOS fallas:

   1) LA CONDICION ERA SIEMPRE VERDADERA.
      Decia, en resumen:
          (document.querySelectorAll("[toast-list]") || ...) && (cargar las tres)
      document.querySelectorAll NUNCA devuelve null: cuando no encuentra nada
      devuelve una lista VACIA, y una lista vacia en JavaScript es "verdadera".
      Asi que la condicion daba verdadero SIEMPRE y las tres librerias se
      pedian en las 49 pantallas, usaran o no esas etiquetas. Ninguna las usa.

   2) LAS RUTAS NO LLEVABAN ../../
      Pedia 'assets/libs/choices.js/...' y 'assets/libs/flatpickr/...'. Eso es
      una ruta RELATIVA A LA PAGINA. La plantilla original vivia en la raiz del
      sitio, pero aca las pantallas estan dos carpetas mas abajo, en
      vistas/<pantalla>/, asi que el navegador buscaba
          /Veterinaria2/vistas/libros_fiscales/assets/libs/...
      que no existe. De ahi los DOS 404 que salian en la consola de todas las
      pantallas, uno por cada una de esas dos librerias.

   3) ADEMAS LAS CARGABA CON document.write.
      document.write de un script de otro dominio frena el analisis de la
      pagina, y por eso el navegador avisaba
      "A parser-blocking, cross site script is invoked via document.write".
      Ese aviso tambien sale de aca.

   COMO QUEDA AHORA. Se mira de verdad si la pantalla usa cada etiqueta, y solo
   entonces se carga la libreria correspondiente, desde la copia que ya esta en
   assets/libs (no desde internet), y con la ruta armada a partir de la
   direccion de este mismo archivo, asi funciona este a la profundidad que este
   la pantalla.

   SI ALGUNA PANTALLA LLEGA A USAR ESTAS ETIQUETAS: hoy ninguna lo hace. El
   dia que una use data-provider="flatpickr", data-choices o toast-list,
   conviene poner el <script> de esa libreria directamente en
   vistas/html/js.php ANTES de app.js, porque app.js la usa apenas arranca y
   una carga pedida desde aca puede llegar un instante tarde.
   =========================================================================== */
(function () {
    "use strict";

    // Raiz del sitio, deducida de la direccion de este mismo archivo.
    // .src siempre viene completo, ya resuelto por el navegador.
    var yo = document.currentScript;
    if (!yo) {
        var todos = document.getElementsByTagName("script");
        for (var i = todos.length - 1; i >= 0; i--) {
            if ((todos[i].src || "").indexOf("assets/js/plugins.js") !== -1) {
                yo = todos[i];
                break;
            }
        }
    }
    if (!yo) { return; }
    var raiz = yo.src.replace(/assets\/js\/plugins\.js.*$/, "");

    function cargar(ruta) {
        var url = raiz + ruta;
        if (document.querySelector('script[src="' + url + '"]')) { return; }
        var e = document.createElement("script");
        e.src = url;
        e.async = false;   // conserva el orden entre las que se carguen
        document.head.appendChild(e);
    }

    if (document.querySelector("[toast-list]")) {
        cargar("assets/libs/toastify-js/src/toastify.js");
    }
    if (document.querySelector("[data-choices]")) {
        cargar("assets/libs/choices.js/public/assets/scripts/choices.min.js");
    }
    if (document.querySelector("[data-provider]")) {
        cargar("assets/libs/flatpickr/flatpickr.min.js");
    }
})();
