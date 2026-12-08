async function cargarMenu() {
  try {
    const response = await fetch("navbarsql.php"); // Cambia por la ruta del backend
    const menuItems = await response.json();
    const navbarContainer = document.getElementById("menu"); // Contenedor del menú

    // Generar el menú dinámico
    renderMenu(menuItems, navbarContainer);
  } catch (error) {
    console.error("Error al cargar el menú:", error);
  }
}

function renderMenu(items, container) {
  items.forEach(item => {
    const hasSubmenus = item.submenus && item.submenus.length > 0;

    // Crear el elemento principal del menú
    const menuItem = document.createElement("li");
    menuItem.classList.add("nav-item");

    menuItem.innerHTML = `
      <a class="nav-link menu-link" href="${item.url_menu || '#'}" ${
      hasSubmenus
        ? `data-bs-toggle="collapse" role="button" aria-expanded="false" aria-controls="submenu-${item.id_menu}"`
        : ""
    }>
        <i class="${item.icono_menu || ""}"></i> 
        <span>${item.nombre_menu}</span>
        ${hasSubmenus ? '<span class="toggle">▶</span>' : ""}
      </a>
    `;

    // Si tiene submenús, crear el contenedor y llamar recursivamente
    if (hasSubmenus) {
      const submenuContainer = document.createElement("div");
      submenuContainer.classList.add("collapse", "menu-dropdown");
      submenuContainer.id = `submenu-${item.id_menu}`;

      const submenuList = document.createElement("ul");
      submenuList.classList.add("nav", "nav-sm", "flex-column");
      renderMenu(item.submenus, submenuList);

      submenuContainer.appendChild(submenuList);
      menuItem.appendChild(submenuContainer);
    }

    container.appendChild(menuItem);
  });
}

// Llamar a la función de carga
cargarMenu();

