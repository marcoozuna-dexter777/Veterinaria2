<!DOCTYPE html>
<html>
<head>
    <title>Tabla Dinámica</title>
    <style>
        table, th, td {
            border: 1px solid black;
            border-collapse: collapse;
        }
        th, td {
            padding: 8px;
            text-align: left;
        }
    </style>
</head>
<body>

    <h2>Tabla Dinámica</h2>
    <form method="post" action="guardar_tabla.php" onsubmit="prepararEnvio()">
        <table id="miTabla">
            <thead>
                <tr>
                    <th>Columna 1</th>
                    <th>Columna 2</th>
                </tr>
            </thead>
            <tbody>
                <tr>
                    <td>Dato 1-1</td>
                    <td>Dato 1-2</td>
                </tr>
                <tr>
                    <td>Dato 2-1</td>
                    <td>Dato 2-2</td>
                </tr>
            </tbody>
        </table>
        <input type="hidden" name="tabla" id="tablaHidden">
        <br>
        <button type="button" onclick="agregarColumna()">Agregar Columna</button>
        <button type="button" onclick="quitarColumna()">Quitar Columna</button>
        <br><br>
        <button type="submit">Guardar Tabla</button>
    </form>

    <script>
        function agregarColumna() {
            var tabla = document.getElementById('miTabla');
            
            // Agregar encabezado
            var encabezados = tabla.rows[0].insertCell();
            encabezados.outerHTML = "<th>Nueva Columna</th>";
            
            // Agregar celdas en cada fila
            for (var i = 1; i < tabla.rows.length; i++) {
                var newCell = tabla.rows[i].insertCell();
                newCell.innerHTML = 'Dato ' + i + '-' + tabla.rows[0].cells.length;
            }
        }

        function quitarColumna() {
            var tabla = document.getElementById('miTabla');
            if (tabla.rows[0].cells.length > 0) {
                // Eliminar encabezado
                for (var i = 0; i < tabla.rows.length; i++) {
                    tabla.rows[i].deleteCell(-1);
                }
            }
        }

        function prepararEnvio() {
            var tabla = document.getElementById('miTabla');
            var tablaHidden = document.getElementById('tablaHidden');
            var filas = [];

            for (var i = 0; i < tabla.rows.length; i++) {
                var celdas = [];
                for (var j = 0; j < tabla.rows[i].cells.length; j++) {
                    celdas.push(tabla.rows[i].cells[j].innerHTML);
                }
                filas.push(celdas);
            }

            tablaHidden.value = JSON.stringify(filas);
        }
    </script>

</body>
</html>

