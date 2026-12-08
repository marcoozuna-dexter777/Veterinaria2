<!DOCTYPE html>
<html>
<head>
    <title>Tabla Dinámica con Cabeceras desde BD</title>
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
    <table id="miTabla">
        <thead>
            <tr id="encabezados"></tr>
        </thead>
        <tbody>
            <tr id="filas"></tr>
        </tbody>
    </table>

    <br>

    <button onclick="agregarColumna()">Agregar Columna</button>
    <button onclick="quitarColumna()">Quitar Columna</button>

    <script>
        // Obtener nombres de las cabeceras desde la base de datos
        fetch('obtener_cabeceras.php')
            .then(response => response.json())
            .then(data => {
                var encabezados = document.getElementById('encabezados');
                data.forEach(nombre => {
                    var th = document.createElement('th');
                    th.innerText = nombre;
                    encabezados.appendChild(th);
                });

                var filas = document.getElementById('filas');
                data.forEach((nombre, index) => {
                    var td = document.createElement('td');
                    td.innerText = 'Dato 1-' + (index + 1);
                    filas.appendChild(td);
                });
            });

        function agregarColumna() {
            var tabla = document.getElementById('miTabla');
            var numCols = tabla.rows[0].cells.length + 1;
            
            // Agregar encabezado
            var encabezados = tabla.rows[0].insertCell();
            encabezados.outerHTML = "<th>Columna " + numCols + "</th>";
            
            // Agregar celdas en cada fila
            for (var i = 1; i < tabla.rows.length; i++) {
                var newCell = tabla.rows[i].insertCell();
                newCell.innerHTML = 'Dato ' + i + '-' + numCols;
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
    </script>

</body>
</html>


