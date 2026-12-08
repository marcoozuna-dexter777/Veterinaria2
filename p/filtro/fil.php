<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Mostrar/Ocultar Input</title>
    <style>
        #extraInputContainer {
            display: none; /* Inicialmente oculto */
        }
    </style>
</head>
<body>
    <label for="filter">Seleccione un filtro:</label>
    <select id="filter" name="filter">
        <option value="">-- Seleccione --</option>
        <option value="igual">Igual</option>
        <option value="mayor">Mayor</option>
        <option value="menor">Menor</option>
        <option value="entre">Entre</option>
    </select>

    <div id="extraInputContainer">
        <label for="extraInput">Ingrese un rango:</label>
        <input type="text" id="extraInput" name="extraInput" placeholder="Ingrese un valor">
    </div>

    <script>
        // Obtener los elementos del DOM
        const filterSelect = document.getElementById('filter');
        const extraInputContainer = document.getElementById('extraInputContainer');

        // Escuchar cambios en el select
        filterSelect.addEventListener('change', function () {
            // Si el valor seleccionado es "entre", mostramos el contenedor del input
            if (filterSelect.value === 'entre') {
                extraInputContainer.style.display = 'block';
            } else {
                // Si no, lo ocultamos
                extraInputContainer.style.display = 'none';
            }
        });
    </script>
</body>
</html>
