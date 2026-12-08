/* =====================================================================
   CIERRE DE EJERCICIO

   El boton de cerrar arranca DESHABILITADO y solo se habilita cuando el
   control del servidor contesta que no hay impedimentos. Igual el
   procedimiento vuelve a controlar todo: esta pantalla se puede saltear
   llamando al controlador a mano, el procedimiento no.
   ===================================================================== */
(function () {
    "use strict";

    var URL = "../../controladores/cierre.php";
    var $ = function (id) { return document.getElementById(id); };

    function imp(v) {
        var n = parseFloat(v);
        if (isNaN(n)) { return "—"; }
        var dec = Math.abs(n - Math.round(n)) > 0.004 ? 2 : 0;
        return n.toLocaleString("es-PY", { minimumFractionDigits: dec,
                                          maximumFractionDigits: dec });
    }

    function aviso(texto, clase) {
        var a = $("ci_aviso");
        if (!texto) { a.className = "alert d-none"; a.textContent = ""; return; }
        a.className = "alert alert-" + (clase || "danger");
        a.textContent = texto;
        a.scrollIntoView({ block: "nearest" });
    }

    /* innerHTML con datos de la base abre la puerta a que un nombre de
       cuenta con < o & rompa la tabla. Se arma con nodos. */
    function celda(fila, texto, clase) {
        var td = document.createElement("td");
        if (clase) { td.className = clase; }
        td.textContent = texto;
        fila.appendChild(td);
        return td;
    }

    function pedir(op, datos) {
        var opciones = { credentials: "same-origin" };
        var url = URL + "?op=" + op;

        if (datos) {
            var f = new FormData();
            f.append("csrf", $("ci_csrf").value);
            for (var k in datos) {
                if (Object.prototype.hasOwnProperty.call(datos, k)) { f.append(k, datos[k]); }
            }
            opciones.method = "POST";
            opciones.body = f;
        }

        return fetch(url, opciones).then(function (r) {
            if (r.status === 401) { throw new Error("sesion"); }
            return r.json().catch(function () {
                throw new Error("El servidor no contestó en JSON.");
            }).then(function (d) {
                if (!d.success) { throw new Error(d.error || "No se pudo."); }
                return d;
            });
        });
    }

    function fallo(e) {
        if (e.message === "sesion") { return; }   /* lo avisa sesion_vencida.js */
        aviso(e.message, "danger");
    }

    /* ---------------- la lista de ejercicios ---------------- */
    var ejercicios = [], elegido = null;

    function pintarEjercicios() {
        var c = $("ci_ejer_cuerpo");
        c.textContent = "";
        if (!ejercicios.length) {
            var tr0 = c.insertRow();
            celda(tr0, "No hay ningún ejercicio. Crealo en Asientos.", "text-muted").colSpan = 6;
            return;
        }
        for (var i = 0; i < ejercicios.length; i++) {
            var e = ejercicios[i];
            var tr = c.insertRow();
            tr.dataset.id = e.codigo_ejercicio;
            if (elegido && String(elegido.codigo_ejercicio) === String(e.codigo_ejercicio)) {
                tr.className = "elegido";
            }
            celda(tr, e.nombre);
            celda(tr, String(e.fecha_desde).substring(0, 10), "ci-cod");
            celda(tr, String(e.fecha_hasta).substring(0, 10), "ci-cod");
            celda(tr, e.estado, e.estado === "CERRADO" ? "ci-mal" : "ci-ok");
            celda(tr, e.asientos, "text-end");
            celda(tr, e.fecha_cierre ? String(e.fecha_cierre).substring(0, 16).replace("T", " ") : "—",
                  "ci-cod");
        }
    }

    function elegir(id) {
        for (var i = 0; i < ejercicios.length; i++) {
            if (String(ejercicios[i].codigo_ejercicio) === String(id)) { elegido = ejercicios[i]; }
        }
        if (!elegido) { return; }
        pintarEjercicios();
        $("ci_panel").classList.remove("d-none");
        $("ci_card_sim").classList.add("d-none");
        controlar();
    }

    /* ---------------- el control ---------------- */
    function controlar() {
        $("ci_bcerrar").disabled = true;
        $("ci_problemas").textContent = "Controlando…";

        pedir("control&codigo_ejercicio=" + encodeURIComponent(elegido.codigo_ejercicio))
            .then(function (d) {
                aviso("");
                var r = d.resumen || {};
                $("ci_ing").textContent = imp(r.ingresos);
                $("ci_cos").textContent = imp(r.costos);
                $("ci_gas").textContent = imp(r.gastos);
                $("ci_res").textContent = imp(r.resultado);
                $("ci_cta").textContent = r.cuenta_resultado || "—";

                var res = parseFloat(r.resultado || 0);
                $("ci_res_lbl").textContent =
                    res > 0 ? "ganancia" : (res < 0 ? "pérdida" : "resultado");
                $("ci_res").className = "valor ci-imp " + (res < 0 ? "ci-mal" : "");

                pintarProblemas(d.problemas || []);

                var cerrado = elegido.estado === "CERRADO";
                var impedimentos = parseInt(r.impedimentos, 10) || 0;
                $("ci_bcerrar").disabled = cerrado || impedimentos > 0;
                $("ci_bsim").disabled    = cerrado || impedimentos > 0;
                $("ci_breabrir").classList.toggle("d-none", !cerrado);
            })
            .catch(function (e) {
                $("ci_problemas").textContent = "";
                fallo(e);
            });
    }

    function pintarProblemas(lista) {
        var cont = $("ci_problemas");
        cont.textContent = "";
        if (!lista.length) {
            var ok = document.createElement("p");
            ok.className = "ci-ok mb-0";
            ok.textContent = "No hay nada que impida cerrar.";
            cont.appendChild(ok);
            return;
        }
        for (var i = 0; i < lista.length; i++) {
            var d = document.createElement("div");
            d.className = "alert ci-prob mb-2 alert-"
                        + (lista[i].gravedad === "IMPIDE" ? "danger" : "warning");
            d.textContent = (lista[i].gravedad === "IMPIDE" ? "Impide cerrar: " : "Aviso: ")
                          + lista[i].problema;
            cont.appendChild(d);
        }
    }

    /* ---------------- la simulación ---------------- */
    function pintarSimulacion(lineas, resumen) {
        var c = $("ci_sim_cuerpo"), p = $("ci_sim_pie");
        c.textContent = ""; p.textContent = "";
        for (var i = 0; i < lineas.length; i++) {
            var l = lineas[i], tr = c.insertRow();
            celda(tr, l.codigo, "ci-cod");
            celda(tr, l.nombre);
            celda(tr, parseFloat(l.debe)  ? imp(l.debe)  : "", "ci-imp");
            celda(tr, parseFloat(l.haber) ? imp(l.haber) : "", "ci-imp");
        }
        var r = resumen || {};
        var tf = p.insertRow();
        tf.className = "table-light fw-bold";
        celda(tf, "");
        celda(tf, "TOTALES");
        celda(tf, imp(r.total_debe),  "ci-imp");
        celda(tf, imp(r.total_haber), "ci-imp");
        $("ci_card_sim").classList.remove("d-none");
        $("ci_card_sim").scrollIntoView({ behavior: "smooth", block: "nearest" });
    }

    /* ---------------- acciones ----------------
       El guard va ACA y no dentro del DOMContentLoaded: estos
       addEventListener corren al cargar el archivo, antes que el evento, y
       si la pantalla fuera otra reventarian sobre un null. */
    if (!$("ci_ejer_cuerpo")) { return; }

    $("ci_ejer_cuerpo").addEventListener("click", function (ev) {
        var tr = ev.target.closest("tr[data-id]");
        if (tr) { elegir(tr.dataset.id); }
    });

    $("ci_bsim").addEventListener("click", function () {
        pedir("simular&codigo_ejercicio=" + encodeURIComponent(elegido.codigo_ejercicio))
            .then(function (d) { aviso(""); pintarSimulacion(d.lineas || [], d.resumen); })
            .catch(fallo);
    });

    $("ci_bcerrar").addEventListener("click", function () {
        /* Deshacer esto cuesta otro asiento, asi que se pregunta con el
           importe a la vista y no con un "¿está seguro?" pelado. */
        var r = $("ci_res").textContent;
        if (!window.confirm(
            "Cerrar " + elegido.nombre + " con un resultado de " + r + ".\n\n"
          + "Después del cierre no se van a poder cargar más asientos con fecha "
          + "hasta el " + String(elegido.fecha_hasta).substring(0, 10) + ".\n\n"
          + "Se puede deshacer con «Reabrir», pero eso genera el asiento contrario.")) { return; }

        $("ci_bcerrar").disabled = true;
        pedir("cerrar", { codigo_ejercicio: elegido.codigo_ejercicio })
            .then(function (d) {
                var r2 = d.resumen || {};
                aviso("Ejercicio cerrado. Asiento N° " + r2.numero + ", "
                    + (r2.que_es || "").toLowerCase() + " de " + imp(r2.resultado) + ".", "success");
                $("ci_card_sim").classList.add("d-none");
                cargar();
            })
            .catch(function (e) { fallo(e); controlar(); });
    });

    $("ci_breabrir").addEventListener("click", function () {
        var motivo = window.prompt(
            "¿Por qué se reabre " + elegido.nombre + "?\n\n"
          + "El motivo queda escrito en el asiento contrario, que no se borra nunca.");
        if (motivo === null) { return; }
        if (!motivo.trim()) { aviso("Hay que escribir el motivo.", "warning"); return; }

        pedir("reabrir", { codigo_ejercicio: elegido.codigo_ejercicio, motivo: motivo.trim() })
            .then(function () {
                aviso("Ejercicio reabierto. El cierre quedó revertido con el asiento contrario.",
                      "success");
                cargar();
            })
            .catch(fallo);
    });

    /* ---------------- pasar el resultado ---------------- */
    function pintarDistribucion(lineas, resumen, grabado) {
        var cont = $("ci_dist");
        cont.textContent = "";
        if (grabado) {
            var ok = document.createElement("p");
            ok.className = "ci-ok mb-0";
            ok.textContent = "Pasado: " + imp(resumen.importe)
                           + " a Resultados Acumulados (asiento " + resumen.codigo_asiento + ").";
            cont.appendChild(ok);
            return;
        }
        var t = document.createElement("table");
        t.className = "table table-sm mb-0";
        var tb = t.createTBody();
        for (var i = 0; i < lineas.length; i++) {
            var l = lineas[i], tr = tb.insertRow();
            celda(tr, l.codigo, "ci-cod");
            celda(tr, l.nombre);
            celda(tr, parseFloat(l.debe)  ? imp(l.debe)  : "", "ci-imp");
            celda(tr, parseFloat(l.haber) ? imp(l.haber) : "", "ci-imp");
        }
        cont.appendChild(t);
    }

    $("ci_bdsim").addEventListener("click", function () {
        pedir("simular_distribuir&fecha=" + encodeURIComponent($("ci_fdist").value))
            .then(function (d) { aviso(""); pintarDistribucion(d.lineas || [], d.resumen, false); })
            .catch(fallo);
    });

    $("ci_bdist").addEventListener("click", function () {
        if (!window.confirm("Pasar el saldo de «Resultado del Ejercicio» a «Resultados "
                          + "Acumulados» con fecha " + $("ci_fdist").value + ".")) { return; }
        pedir("distribuir", { fecha: $("ci_fdist").value })
            .then(function (d) {
                aviso("Listo.", "success");
                pintarDistribucion([], d.resumen || {}, true);
            })
            .catch(fallo);
    });

    /* ---------------- arranque ---------------- */
    function cargar() {
        pedir("listar")
            .then(function (d) {
                ejercicios = d.ejercicios || [];
                /* Si habia uno elegido, se vuelve a tomar el de la lista
                   nueva: el viejo tiene el estado de antes de cerrar. */
                var id = elegido ? elegido.codigo_ejercicio : null;
                elegido = null;
                pintarEjercicios();
                if (id) { elegir(id); }
            })
            .catch(function (e) {
                $("ci_ejer_cuerpo").textContent = "";
                var tr = $("ci_ejer_cuerpo").insertRow();
                celda(tr, "No se pudo cargar.", "text-muted").colSpan = 6;
                fallo(e);
            });
    }

    document.addEventListener("DOMContentLoaded", function () {
        $("ci_fdist").value = new Date().toISOString().substring(0, 10);
        cargar();
    });
})();
