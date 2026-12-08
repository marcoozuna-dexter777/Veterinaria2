let dropdownVisible = false;

function mostrarDropdown(thElement) {
    var dropdown = document.getElementById('dropdown');
    
    if (!dropdownVisible) {
        // Obtener la posición del encabezado
        var rect = thElement.getBoundingClientRect();

        // Ajustar la posición del dropdown
        dropdown.style.left = rect.left + 'px';
        dropdown.style.top = rect.bottom + 'px';

        // Mostrar el dropdown
        dropdown.style.display = 'block';
        dropdownVisible = true;
    } else {
        // Ocultar el dropdown
        dropdown.style.display = 'none';
        dropdownVisible = false;
    }
}

window.onclick = function(event) {
    var dropdown = document.getElementById('dropdown');
    if (dropdownVisible && !event.target.matches('th') && !event.target.closest('.dropdown-content')) {
        dropdown.style.display = 'none';
        dropdownVisible = false;
    }
}



