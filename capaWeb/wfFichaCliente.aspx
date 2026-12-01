<%@ Page Title="Ficha comercial" Language="VB" MasterPageFile="~/plantilla.master" AutoEventWireup="false" CodeFile="wfFichaCliente.aspx.vb" Inherits="wfFichaCliente" %>

<asp:Content ID="Contenido" ContentPlaceHolderID="ContentPlaceHolder1" runat="server">
    <h1 class="titulo-pagina">Ficha comercial</h1>
    <p class="subtitulo-pagina"><asp:Literal ID="litCliente" runat="server" Mode="Encode" Text="Pedidos y pagos del cliente." /></p>
    <p role="status"><asp:Label ID="lblMensaje" runat="server" /></p>
    <asp:HyperLink ID="lnkVolver" runat="server" NavigateUrl="~/wfRegistrarClientes.aspx"
        CssClass="boton boton-secundario" Text="Volver a Clientes" />

    <asp:Panel ID="pnlFicha" runat="server" CssClass="panel" Visible="False">
        <h2 class="panel-titulo">Pedidos del cliente</h2>

        <asp:Panel ID="pnlFiltros" runat="server" DefaultButton="btnFiltrar">
            <table class="tabla-formulario">
                <tr>
                    <td class="etiqueta"><asp:Label runat="server" AssociatedControlID="ddlEstado" Text="Estado de pago :" /></td>
                    <td class="dato">
                        <asp:DropDownList ID="ddlEstado" runat="server" CssClass="campo campo-corto">
                            <asp:ListItem Value="">(Todos)</asp:ListItem>
                            <asp:ListItem Value="PENDIENTE">Pendiente</asp:ListItem>
                            <asp:ListItem Value="PARCIAL">Parcial</asp:ListItem>
                            <asp:ListItem Value="PAGADO">Pagado</asp:ListItem>
                            <asp:ListItem Value="CANCELADO">Cancelado</asp:ListItem>
                        </asp:DropDownList>
                    </td>
                </tr>
                <tr>
                    <td class="etiqueta"><asp:Label runat="server" AssociatedControlID="txtDesde" Text="Desde :" /></td>
                    <td class="dato"><asp:TextBox ID="txtDesde" runat="server" CssClass="campo campo-corto" TextMode="Date" /></td>
                </tr>
                <tr>
                    <td class="etiqueta"><asp:Label runat="server" AssociatedControlID="txtHasta" Text="Hasta :" /></td>
                    <td class="dato"><asp:TextBox ID="txtHasta" runat="server" CssClass="campo campo-corto" TextMode="Date" /></td>
                </tr>
            </table>
            <div class="acciones">
                <asp:Button ID="btnFiltrar" runat="server" Text="Filtrar" CssClass="boton boton-primario"
                    OnClick="btnFiltrar_Click" CausesValidation="False" />
                <asp:Button ID="btnVerTodos" runat="server" Text="Ver todos" CssClass="boton boton-secundario"
                    OnClick="btnVerTodos_Click" CausesValidation="False" />
            </div>
        </asp:Panel>

        <%-- Totales de todos los pedidos del filtro (sin cancelados), no solo de la página visible. --%>
        <div class="ingresos-tarjetas">
            <div class="ingresos-tarjeta">
                <span class="ingresos-tarjeta-titulo">Pedidos</span>
                <span class="ingresos-tarjeta-valor"><asp:Label ID="lblCantidadPedidos" runat="server" Text="0" /></span>
                <span class="ingresos-tarjeta-detalle"><asp:Label ID="lblDetalleCantidad" runat="server" /></span>
            </div>
            <div class="ingresos-tarjeta ingresos-tarjeta-utilidad">
                <span class="ingresos-tarjeta-titulo">Total comprado</span>
                <span class="ingresos-tarjeta-valor"><asp:Label ID="lblTotalComprado" runat="server" Text="S/ 0.00" /></span>
                <span class="ingresos-tarjeta-detalle">Sin pedidos cancelados</span>
            </div>
            <div class="ingresos-tarjeta ingresos-tarjeta-venta">
                <span class="ingresos-tarjeta-titulo">Pagado</span>
                <span class="ingresos-tarjeta-valor monto-venta"><asp:Label ID="lblTotalPagado" runat="server" Text="S/ 0.00" /></span>
                <span class="ingresos-tarjeta-detalle">Pagos menos vueltos y devoluciones</span>
            </div>
            <div class="ingresos-tarjeta ingresos-tarjeta-compra">
                <span class="ingresos-tarjeta-titulo">Saldo pendiente</span>
                <span class="ingresos-tarjeta-valor monto-compra"><asp:Label ID="lblTotalSaldo" runat="server" Text="S/ 0.00" /></span>
                <span class="ingresos-tarjeta-detalle">Por cobrar al cliente</span>
            </div>
        </div>

        <p><asp:Label ID="lblResumen" runat="server" /></p>
        <div class="tabla-scroll">
            <asp:GridView ID="grvPedidos" runat="server" AutoGenerateColumns="False" CssClass="tabla-datos"
                GridLines="None" DataKeyNames="id_pedido"
                EmptyDataText="Este cliente no tiene pedidos para los filtros seleccionados."
                OnRowCommand="grvPedidos_RowCommand"
                AllowPaging="True" PageSize="10" OnPageIndexChanging="grvPedidos_PageIndexChanging">
                <PagerSettings Mode="NumericFirstLast" PageButtonCount="5"
                    FirstPageText="« Primera" LastPageText="Última »" Position="Bottom" />
                <PagerStyle CssClass="paginacion" />
                <Columns>
                    <asp:BoundField DataField="id_pedido" HeaderText="Pedido N°" />
                    <asp:BoundField DataField="fecha" HeaderText="Fecha" DataFormatString="{0:dd/MM/yyyy HH:mm}" />
                    <asp:TemplateField HeaderText="Estado">
                        <ItemTemplate>
                            <span class='<%# ClaseEstado(Eval("estado")) %>'><%# TextoEstado(Eval("estado")) %></span>
                        </ItemTemplate>
                    </asp:TemplateField>
                    <asp:BoundField DataField="vendedor" HeaderText="Vendedor" />
                    <asp:BoundField DataField="total" HeaderText="Total" DataFormatString="S/ {0:N2}" ItemStyle-CssClass="texto-derecha" />
                    <asp:BoundField DataField="pagado" HeaderText="Pagado" DataFormatString="S/ {0:N2}" ItemStyle-CssClass="texto-derecha" />
                    <asp:BoundField DataField="saldo" HeaderText="Saldo" DataFormatString="S/ {0:N2}" ItemStyle-CssClass="texto-derecha" />
                    <asp:BoundField DataField="excedente" HeaderText="Excedente" DataFormatString="S/ {0:N2}" ItemStyle-CssClass="texto-derecha" />
                    <asp:TemplateField HeaderText="Acciones">
                        <ItemTemplate>
                            <asp:LinkButton ID="lnkPagos" runat="server" CommandName="VerPagos"
                                CommandArgument='<%# Eval("id_pedido") %>' Text="Ver pagos"
                                CssClass="boton boton-mini boton-secundario" CausesValidation="False" />
                        </ItemTemplate>
                    </asp:TemplateField>
                </Columns>
            </asp:GridView>
        </div>
    </asp:Panel>

    <asp:Panel ID="pnlPagos" runat="server" CssClass="panel" Visible="False">
        <h2 class="panel-titulo"><asp:Label ID="lblPagosTitulo" runat="server" /></h2>
        <p><asp:Label ID="lblPagos" runat="server" /></p>
        <div class="tabla-scroll">
            <asp:GridView ID="grvPagos" runat="server" AutoGenerateColumns="False" CssClass="tabla-datos"
                GridLines="None" EmptyDataText="Este pedido todavía no registra pagos."
                OnRowDataBound="grvPagos_RowDataBound">
                <Columns>
                    <asp:BoundField DataField="id_pago" HeaderText="Movimiento N°" />
                    <asp:BoundField DataField="fecha" HeaderText="Fecha" DataFormatString="{0:dd/MM/yyyy HH:mm}" />
                    <asp:TemplateField HeaderText="Tipo">
                        <ItemTemplate><%# TipoMovimiento(Eval("metodo")) %></ItemTemplate>
                    </asp:TemplateField>
                    <asp:TemplateField HeaderText="Método de pago">
                        <ItemTemplate><%# Server.HtmlEncode(MetodoPago(Eval("metodo"))) %></ItemTemplate>
                    </asp:TemplateField>
                    <asp:BoundField DataField="monto_metodo" HeaderText="Importe del método" DataFormatString="S/ {0:N2}" ItemStyle-CssClass="texto-derecha" />
                    <asp:BoundField DataField="total_pago" HeaderText="Total del movimiento" DataFormatString="S/ {0:N2}" ItemStyle-CssClass="texto-derecha" />
                    <asp:BoundField DataField="comprobante" HeaderText="Comprobante" />
                </Columns>
            </asp:GridView>
        </div>
        <div class="acciones">
            <asp:Button ID="btnCerrarPagos" runat="server" Text="Cerrar pagos" CssClass="boton boton-secundario"
                OnClick="btnCerrarPagos_Click" CausesValidation="False" />
        </div>
    </asp:Panel>
</asp:Content>
