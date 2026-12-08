/* =====================================================================
   ESTADOS CONTABLES: BALANCE GENERAL Y ESTADO DE RESULTADOS

   No suma nada: TODOS los totales vienen calculados del servidor. Sumar
   aca los importes de la grilla daria otro numero que el del balance en
   cuanto haya decimales (0.1 + 0.2 da 0.30000000000000004 en JavaScript)
   y nadie sabria cual de los dos creer.
   ===================================================================== */
(function () {
    "use strict";

    var URL = "../../controladores/estados_contables.php";

    var $ = function (id) { return document.getElementById(id); };

    /* Guaraníes sin decimales; cualquier otra cosa con dos. El balance de
       una veterinaria paraguaya se lee en guaraníes, y los centimos de
       guarani son ruido visual. Los decimales igual se muestran si hay. */
    function imp(v) {
        var n = parseFloat(v);
        if (isNaN(n)) { return "—"; }
        var dec = Math.abs(n - Math.round(n)) > 0.004 ? 2 : 0;
        return n.toLocaleString("es-PY", { minimumFractionDigits: dec,
                                          maximumFractionDigits: dec });
    }

    function aviso(texto, clase) {
        var a = $("ec_aviso");
        if (!a) { return; }
        if (!texto) { a.className = "alert d-none"; a.textContent = ""; return; }
        a.className = "alert alert-" + (clase || "danger");
        a.textContent = texto;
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

    function vacio(cuerpo, texto, cols) {
        cuerpo.textContent = "";
        var tr = cuerpo.insertRow();
        var td = celda(tr, texto, "text-muted");
        td.colSpan = cols || 3;
    }

    /* ---------------- pintar una grilla jerarquica ---------------- */
    function pintar(idCuerpo, lineas, soloImputables, extras) {
        var cuerpo = $(idCuerpo);
        if (!cuerpo) { return; }
        cuerpo.textContent = "";

        var hay = false, i, l, tr, seccion = null;

        for (i = 0; i < lineas.length; i++) {
            l = lineas[i];
            if (soloImputables && l.imputable !== "SI") { continue; }

            /* Cabecera de sección: ACTIVO / PASIVO / PATRIMONIO NETO, o
               INGRESOS / COSTOS / GASTOS. Sin esto son 40 lineas seguidas
               y no se ve donde termina una cosa y empieza la otra. */
            if (l.seccion !== seccion) {
                seccion = l.seccion;
                tr = cuerpo.insertRow();
                tr.className = "table-light";
                celda(tr, "");
                celda(tr, seccion, "fw-bold text-uppercase");
                celda(tr, "", "ec-imp");
            }

            hay = true;
            tr = cuerpo.insertRow();
            if (!soloImputables) { tr.className = "n" + l.nivel; }
            celda(tr, l.codigo, "ec-cod");
            celda(tr, l.nombre);
            celda(tr, imp(l.importe), "ec-imp");
        }

        /* Las lineas que no salen de ninguna cuenta: el resultado y, si
           hubiera, el arrastre de un ejercicio sin cerrar. */
        if (extras) {
            for (i = 0; i < extras.length; i++) {
                hay = true;
                tr = cuerpo.insertRow();
                tr.className = "calc";
                celda(tr, "");
                celda(tr, extras[i][0]);
                celda(tr, imp(extras[i][1]), "ec-imp");
            }
        }

        if (!hay) {
            vacio(cuerpo, "No hay movimientos en el período elegido.");
        }
    }

    /* ---------------- el veredicto ---------------- */
    function veredicto(bal, res) {
        var t = bal || {}, r = res || {};

        $("ec_activo").textContent  = imp(t.activo);
        $("ec_pas_pat").textContent = imp(t.total_pasivo_y_patrimonio);
        $("ec_result").textContent  = imp(t.resultado_ejercicio);
        $("ec_foto").textContent    = t.fecha ? String(t.fecha).substring(0, 10) : "—";

        var c = $("ec_cuadra");
        var cuadra = String(t.cuadra) === "1";
        c.textContent = cuadra ? "sí" : "NO";
        c.className   = "valor " + (cuadra ? "ec-ok" : "ec-mal");

        var v = $("ec_veredicto"), msg = [];

        if (!cuadra) {
            msg.push("El activo no iguala al pasivo más el patrimonio. "
                   + "Diferencia: " + imp(t.diferencia) + ". "
                   + "Esto no se arregla desde acá: significa que algún asiento "
                   + "entró mal. Revisá el Balance de Sumas y Saldos.");
        }
        if (String(t.sin_ejercicio) === "1") {
            msg.push("La fecha elegida no cae en ningún ejercicio abierto, así que el "
                   + "resultado se calculó sobre TODO lo asentado hasta esa fecha. "
                   + "Creá el ejercicio en Asientos para que el corte sea el correcto.");
        }
        if (parseFloat(t.resultado_anterior_sin_cerrar || 0) !== 0) {
            msg.push("Hay " + imp(t.resultado_anterior_sin_cerrar) + " de resultados de "
                   + "ejercicios anteriores que quedaron sin cerrar. Están en el balance "
                   + "en su propia línea para que cuadre, pero lo que corresponde es "
                   + "cerrar ese ejercicio.");
        }
        /* Esta es la que de verdad importa hoy */
        if (parseFloat(r.costos || 0) === 0 && parseFloat(r.ingresos || 0) !== 0) {
            msg.push("El Estado de Resultados muestra ingresos pero NINGÚN costo de "
                   + "mercadería vendida, así que el resultado está inflado. Falta "
                   + "mapear los tipos de producto en Correspondencias y asentar el "
                   + "costo de las ventas.");
        }

        if (msg.length) {
            v.className = "alert mt-3 mb-0 alert-" + (cuadra ? "warning" : "danger");
            v.textContent = msg.join("  ");
        } else {
            v.className = "alert mt-3 mb-0 d-none";
            v.textContent = "";
        }
    }

    /* ---------------- CSV ---------------- */
    function csv(nombre, lineas, extras) {
        var f = ['"Codigo";"Cuenta";"Seccion";"Importe"'], i, l;
        for (i = 0; i < lineas.length; i++) {
            l = lineas[i];
            f.push('"' + l.codigo + '";"' + String(l.nombre).replace(/"/g, '""')
                 + '";"' + l.seccion + '";' + String(l.importe).replace('.', ','));
        }
        if (extras) {
            for (i = 0; i < extras.length; i++) {
                f.push('"";"' + extras[i][0] + '";"CALCULADO";'
                     + String(extras[i][1]).replace('.', ','));
            }
        }
        /* El BOM es lo unico que hace que Excel en Windows abra el acento
           bien. Sin el, "Código" sale "CÃ³digo". */
        var b = new Blob(["﻿" + f.join("\r\n")],
                         { type: "text/csv;charset=utf-8;" });
        var a = document.createElement("a");
        a.href = window.URL.createObjectURL(b);
        a.download = nombre + "_" + new Date().toISOString().substring(0, 10) + ".csv";
        document.body.appendChild(a);
        a.click();
        document.body.removeChild(a);
        setTimeout(function () { window.URL.revokeObjectURL(a.href); }, 1000);
    }

    /* ---------------- estado de la pantalla ---------------- */
    var datos = { resultados: [], balance: [], res_totales: {}, bal_totales: [] };

    function extrasBalance() {
        var t = datos.bal_totales || {}, e = [];
        if (parseFloat(t.resultado_anterior_sin_cerrar || 0) !== 0) {
            e.push(["Resultados de ejercicios anteriores sin cerrar",
                    t.resultado_anterior_sin_cerrar]);
        }
        e.push(["Resultado del ejercicio (todavía sin asentar)", t.resultado_ejercicio]);
        e.push(["TOTAL PASIVO + PATRIMONIO NETO", t.total_pasivo_y_patrimonio]);
        e.push(["TOTAL ACTIVO", t.activo]);
        return e;
    }

    function extrasResultados() {
        var r = datos.res_totales || {};
        return [["RESULTADO DEL EJERCICIO", r.resultado]];
    }

    function repintar() {
        pintar("ec_bal_cuerpo", datos.balance,
               $("ec_bal_imp").checked, extrasBalance());
        pintar("ec_res_cuerpo", datos.resultados,
               $("ec_res_imp").checked, extrasResultados());
        veredicto(datos.bal_totales, datos.res_totales);
    }

    function pedir(op) {
        var q = URL + "?op=" + op
              + "&desde=" + encodeURIComponent($("ec_desde").value)
              + "&hasta=" + encodeURIComponent($("ec_hasta").value);

        fetch(q, { credentials: "same-origin" })
            .then(function (r) {
                if (r.status === 401) { throw new Error("sesion"); }
                return r.json().catch(function () {
                    throw new Error("El servidor no contestó en JSON.");
                });
            })
            .then(function (d) {
                if (!d.success) { throw new Error(d.error || "No se pudo leer."); }
                aviso("");
                if (d.ejercicios) { combo(d.ejercicios); }
                datos.resultados  = d.resultados  || [];
                datos.balance     = d.balance     || [];
                datos.res_totales = d.res_totales || {};
                datos.bal_totales = d.bal_totales || {};
                repintar();
            })
            .catch(function (e) {
                if (e.message === "sesion") { return; }   /* lo avisa sesion_vencida.js */
                aviso(e.message, "danger");
                vacio($("ec_bal_cuerpo"), "No se pudo cargar.");
                vacio($("ec_res_cuerpo"), "No se pudo cargar.");
            });
    }

    var ejercicios = [];

    function combo(lista) {
        ejercicios = lista;
        var s = $("ec_ejercicio");
        while (s.options.length > 1) { s.remove(1); }
        for (var i = 0; i < lista.length; i++) {
            var o = document.createElement("option");
            o.value = lista[i].codigo_ejercicio;
            o.textContent = lista[i].nombre
                          + (lista[i].estado === "CERRADO" ? " (cerrado)" : "");
            s.appendChild(o);
        }
        /* Si no se eligio nada todavia, se arranca con el ejercicio mas
           nuevo: es lo que casi siempre se quiere ver. */
        if (!$("ec_desde").value && !$("ec_hasta").value && lista.length) {
            s.value = lista[0].codigo_ejercicio;
            aplicarEjercicio();
            pedir("estados");
        }
    }

    function aplicarEjercicio() {
        var v = $("ec_ejercicio").value, i;
        if (!v) { return; }
        for (i = 0; i < ejercicios.length; i++) {
            if (String(ejercicios[i].codigo_ejercicio) === String(v)) {
                $("ec_desde").value = String(ejercicios[i].fecha_desde).substring(0, 10);
                $("ec_hasta").value = String(ejercicios[i].fecha_hasta).substring(0, 10);
                return;
            }
        }
    }

    document.addEventListener("DOMContentLoaded", function () {
        if (!$("ec_bal_cuerpo")) { return; }   /* no es esta pantalla */

        $("ec_ejercicio").addEventListener("change", function () {
            aplicarEjercicio();
            pedir("estados");
        });
        $("ec_desde").addEventListener("change", function () {
            $("ec_ejercicio").value = "";
            pedir("estados");
        });
        $("ec_hasta").addEventListener("change", function () {
            $("ec_ejercicio").value = "";
            pedir("estados");
        });
        $("ec_bal_imp").addEventListener("change", repintar);
        $("ec_res_imp").addEventListener("change", repintar);

        $("ec_bal_csv").addEventListener("click", function () {
            csv("balance_general", datos.balance, extrasBalance());
        });
        $("ec_res_csv").addEventListener("click", function () {
            csv("estado_resultados", datos.resultados, extrasResultados());
        });

        pedir("inicio");
    });
})();
