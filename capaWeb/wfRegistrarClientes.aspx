<%@ Page Title="Clientes" Language="VB" MasterPageFile="~/plantilla.master" AutoEventWireup="false" CodeFile="wfRegistrarClientes.aspx.vb" Inherits="wfRegistrarClientes" %>

<asp:Content ID="Content1" ContentPlaceHolderID="head" Runat="Server">
    <script type="text/javascript">
        // Quita al escribir o pegar los caracteres que no corresponden a cada campo
        // (atributo data-filtro). El servidor vuelve a validar todo al guardar.
        (function () {
            var letras = 'A-Za-zÁÉÍÓÚÜÑáéíóúüñ';
            var noPermitidos = {
                digitos: /[^0-9]/g,
                persona: new RegExp('[^' + letras + ' ]', 'g'),
                comercial: new RegExp('[^' + letras + '0-9 .,;:&\'"()/#°º\\-]', 'g')
            };

            function filtroDe(caja) {
                var filtro = caja.getAttribute('data-filtro');
                if (filtro !== 'nombre') return filtro;
                var tipo = document.querySelector('[data-tipo-persona]');
                return tipo && tipo.value === 'JURIDICA' ? 'comercial' : 'persona';
            }

            document.addEventListener('input', function (e) {
                var caja = e.target;
                if (!caja || !caja.getAttribute || !caja.getAttribute('data-filtro')) return;
                var patron = noPermitidos[filtroDe(caja)];
                if (!patron) return;
                var limpio = caja.value.replace(patron, '').replace(/^\s+/, '').replace(/\s{2,}/g, ' ');
                if (limpio === caja.value) return;
                var posicion = Math.max(0, caja.selectionStart - (caja.value.length - limpio.length));
                caja.value = limpio;
                if (caja.setSelectionRange) caja.setSelectionRange(posicion, posicion);
            });
        })();
    </script>
</asp:Content>

<asp:Content ID="Content2" ContentPlaceHolderID="ContentPlaceHolder1" Runat="Server">
    <h1 class="titulo-pagina">Clientes</h1>
    <p class="subtitulo-pagina">Registre un cliente nuevo, modifique sus datos o abra su ficha comercial.</p>

    <asp:Panel ID="pnlFormulario" runat="server" CssClass="panel" DefaultButton="btnGuardar">
        <h2 class="panel-titulo"><asp:Label ID="lblModo" runat="server" Text="NUEVO CLIENTE"></asp:Label></h2>

        <table class="tabla-formulario" cellpadding="0" cellspacing="0">
            <tr>
                <td class="etiqueta">ID :</td>
                <td class="dato">
                    <asp:TextBox ID="txtId" runat="server" CssClass="campo campo-corto"
                        ReadOnly="True" Enabled="False"></asp:TextBox>
                </td>
            </tr>
            <tr>
                <td class="etiqueta">Tipo de persona * :</td>
                <td class="dato">
                    <asp:DropDownList ID="ddlTipoPersona" runat="server" CssClass="campo campo-corto"
                        data-tipo-persona="1"
                        AutoPostBack="True" OnSelectedIndexChanged="ddlIdentificacion_SelectedIndexChanged">
                        <asp:ListItem Text="Natural" Value="NATURAL"></asp:ListItem>
                        <asp:ListItem Text="Jurídica" Value="JURIDICA"></asp:ListItem>
                    </asp:DropDownList>
                </td>
            </tr>
            <tr>
                <td class="etiqueta">Tipo de documento * :</td>
                <td class="dato">
                    <asp:DropDownList ID="ddlTipoDocumento" runat="server" CssClass="campo campo-corto"
                        AutoPostBack="True" OnSelectedIndexChanged="ddlIdentificacion_SelectedIndexChanged">
                        <asp:ListItem Text="DNI" Value="DNI"></asp:ListItem>
                        <asp:ListItem Text="RUC" Value="RUC"></asp:ListItem>
                        <asp:ListItem Text="Sin documento" Value="SIN DOCUMENTO"></asp:ListItem>
                    </asp:DropDownList>
                </td>
            </tr>
            <tr>
                <td class="etiqueta"><asp:Label ID="lblNombreCampo" runat="server" AssociatedControlID="txtNombre"
                    Text="Nombres y apellidos * :"></asp:Label></td>
                <td class="dato">
                    <asp:TextBox ID="txtNombre" runat="server" CssClass="campo campo-largo"
                        MaxLength="150" data-filtro="nombre" autocomplete="off"></asp:TextBox>
                </td>
            </tr>
            <tr>
                <td class="etiqueta"><asp:Label ID="lblDocumentoCampo" runat="server" AssociatedControlID="txtDocumento"
                    Text="Número de documento * :"></asp:Label></td>
                <td class="dato">
                    <asp:TextBox ID="txtDocumento" runat="server" CssClass="campo campo-corto"
                        MaxLength="8" data-filtro="digitos" inputmode="numeric" autocomplete="off"></asp:TextBox>
                </td>
            </tr>
            <tr>
                <td class="etiqueta"><asp:Label ID="lblTelefonoCampo" runat="server" AssociatedControlID="txtTelefono"
                    Text="Teléfono / celular :"></asp:Label></td>
                <td class="dato">
                    <asp:TextBox ID="txtTelefono" runat="server" CssClass="campo campo-corto"
                        MaxLength="9" data-filtro="digitos" inputmode="numeric" autocomplete="off"></asp:TextBox>
                </td>
            </tr>
            <tr>
                <td class="etiqueta"><asp:Label ID="lblDireccionCampo" runat="server" AssociatedControlID="txtDireccion"
                    Text="Dirección :"></asp:Label></td>
                <td class="dato">
                    <asp:TextBox ID="txtDireccion" runat="server" CssClass="campo campo-largo"
                        MaxLength="255" data-filtro="comercial"></asp:TextBox>
                </td>
            </tr>
            <tr>
                <td class="etiqueta">Ayuda :</td>
                <td class="dato">
                    <asp:Label ID="lblAyuda" runat="server" CssClass="texto-ayuda"></asp:Label>
                </td>
            </tr>
        </table>

        <div class="acciones">
            <%-- UseSubmitBehavior=False + deshabilitar al hacer clic: evita el doble envío (ME-01). --%>
            <asp:Button ID="btnGuardar" runat="server" CssClass="boton boton-primario"
                Text="Guardar" OnClick="btnGuardar_Click" UseSubmitBehavior="False"
                OnClientClick="this.disabled = true; this.value = 'Guardando...';" />
            <asp:Button ID="btnNuevo" runat="server" CssClass="boton boton-secundario"
                Text="Nuevo cliente" OnClick="btnNuevo_Click" CausesValidation="False" />
            <asp:Button ID="btnRecargar" runat="server" CssClass="boton boton-secundario"
                Text="Recargar" OnClick="btnRecargar_Click" CausesValidation="False" Visible="False" />
            <asp:Button ID="btnLimpiar" runat="server" CssClass="boton boton-secundario"
                Text="Limpiar" OnClick="btnNuevo_Click" CausesValidation="False" />
        </div>
        <p role="status"><asp:Label ID="lblMensaje" runat="server"></asp:Label></p>
    </asp:Panel>

    <asp:Panel ID="pnlListado" runat="server" CssClass="panel">
        <h2 class="panel-titulo">Clientes registrados</h2>

        <asp:Panel ID="pnlBusqueda" runat="server" DefaultButton="btnBuscar">
            <table class="tabla-formulario" cellpadding="0" cellspacing="0">
                <tr>
                    <td class="etiqueta">Búsqueda :</td>
                    <td class="dato">
                        <asp:TextBox ID="txtBuscar" runat="server" CssClass="campo campo-largo"
                            MaxLength="150" placeholder="Nombre, razón social, documento o teléfono"></asp:TextBox>
                    </td>
                </tr>
            </table>
            <div class="acciones">
                <asp:Button ID="btnBuscar" runat="server" CssClass="boton boton-primario"
                    Text="Buscar" OnClick="btnBuscar_Click" CausesValidation="False" />
                <asp:Button ID="btnVerTodos" runat="server" CssClass="boton boton-secundario"
                    Text="Ver todos" OnClick="btnVerTodos_Click" CausesValidation="False" />
            </div>
        </asp:Panel>

        <p><asp:Label ID="lblMensajeLista" runat="server"></asp:Label></p>
        <div class="tabla-scroll">
            <asp:GridView ID="grvClientes" runat="server" AutoGenerateColumns="False"
                CssClass="tabla-datos" GridLines="None" DataKeyNames="id_cliente"
                OnRowCommand="grvClientes_RowCommand" EmptyDataText="No se encontraron clientes."
                AllowPaging="True" PageSize="10" OnPageIndexChanging="grvClientes_PageIndexChanging">
                <PagerSettings Mode="NumericFirstLast" PageButtonCount="5"
                    FirstPageText="« Primera" LastPageText="Última »" Position="Bottom" />
                <PagerStyle CssClass="paginacion" />
                <Columns>
                    <asp:BoundField DataField="id_cliente" HeaderText="ID" />
                    <asp:BoundField DataField="nombre" HeaderText="Nombre / Razón social" />
                    <asp:BoundField DataField="tipo_persona" HeaderText="Persona" />
                    <asp:TemplateField HeaderText="Tipo de documento">
                        <ItemTemplate><%# Server.HtmlEncode(TextoTipoDocumento(Eval("tipo_documento"))) %></ItemTemplate>
                    </asp:TemplateField>
                    <asp:BoundField DataField="documento" HeaderText="N° documento" NullDisplayText="-" />
                    <asp:BoundField DataField="telefono" HeaderText="Teléfono" NullDisplayText="-" />
                    <asp:BoundField DataField="direccion" HeaderText="Dirección" NullDisplayText="-" />
                    <asp:TemplateField HeaderText="Acciones">
                        <ItemTemplate>
                            <asp:LinkButton ID="lnkEditar" runat="server"
                                CssClass="boton boton-mini boton-secundario"
                                CommandName="EditarCliente"
                                CommandArgument='<%# Eval("id_cliente") %>'
                                Text="Editar" CausesValidation="False" />
                            <asp:HyperLink ID="lnkFicha" runat="server"
                                CssClass="boton boton-mini boton-secundario"
                                NavigateUrl='<%# Eval("id_cliente", "~/wfFichaCliente.aspx?id={0}") %>'
                                Text="Ficha comercial" />
                            <asp:LinkButton ID="lnkEliminar" runat="server"
                                CssClass="boton boton-mini boton-peligro"
                                CommandName="EliminarCliente"
                                CommandArgument='<%# Eval("id_cliente") %>'
                                Text="Eliminar" CausesValidation="False"
                                OnClientClick="return confirm('¿Eliminar este cliente? Esta acción no se puede deshacer.');" />
                        </ItemTemplate>
                    </asp:TemplateField>
                </Columns>
            </asp:GridView>
        </div>
    </asp:Panel>
</asp:Content>
