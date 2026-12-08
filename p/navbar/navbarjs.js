async function cargarMenu() {
    try {
        const response = await fetch("navbarsql.php"); // Cambia la ruta al archivo PHP
        const menuItems = await response.json();
        const menuContainer = document.getElementById("menu");

        // Renderizar el menú
        renderMenu(menuItems, menuContainer);
    } catch (error) {
        console.error("Error al cargar el menú:", error);
    }
}

function renderMenu(items, container) {
    items.forEach(item => {
        const menuItem = document.createElement("div");
        menuItem.classList.add("menu-item");

        // Crear el enlace principal
        menuItem.innerHTML = ` <li class="nav-item">
            <a href="${item.url_menu || '#'}">
                <i class="${item.icono_menu}"></i> ${item.nombre_menu}
                ${item.submenus && item.submenus.length > 0 ? '<span class="toggle">▶</span>' : ''}
            </a>
        </li>
        `;

        // Si tiene submenús
        if (item.submenus && item.submenus.length > 0) {
            const submenuContainer = document.createElement("div");
            submenuContainer.classList.add("submenu");
            renderMenu(item.submenus, submenuContainer);

            menuItem.appendChild(submenuContainer);

            // Agregar evento para desplegar/cerrar
            menuItem.querySelector("a").addEventListener("click", (e) => {
                e.preventDefault();
                menuItem.classList.toggle("open");
            });
        }

        container.appendChild(menuItem);
    });
}

// Llamar a la función de carga del menú
cargarMenu();




