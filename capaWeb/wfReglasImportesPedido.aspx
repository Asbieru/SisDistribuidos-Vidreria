<%@ Page Title="Importes recomendados para pedidos" Language="VB" MasterPageFile="~/plantilla.master" AutoEventWireup="false" CodeFile="wfReglasImportesPedido.aspx.vb" Inherits="wfReglasImportesPedido" %>

<asp:Content ID="Contenido" ContentPlaceHolderID="ContentPlaceHolder1" runat="server">
    <h1 class="titulo-pagina">Importes recomendados para pedidos</h1>
    <p class="subtitulo-pagina">
        Para cada tipo de ítem se usa el primer máximo que cubra el precio de los materiales.
    </p>
    <p role="status"><asp:Label ID="lblMensaje" runat="server" /></p>

    <asp:Repeater ID="rptSecciones" runat="server" OnItemDataBound="rptSecciones_ItemDataBound"
        OnItemCommand="rptSecciones_ItemCommand">
        <ItemTemplate>
            <asp:PlaceHolder ID="phTitulo" runat="server" Visible='<%# CBool(Eval("Primera")) %>'>
                <h2 class="panel-titulo"><%# Eval("Titulo") %></h2>
            </asp:PlaceHolder>
            <section class="panel">
                <h3 class="panel-subtitulo">
                    <asp:LinkButton ID="lnkAlternar" runat="server" CssClass="seccion-toggle"
                        CommandName="AlternarSeccion" CausesValidation="False"
                        CommandArgument='<%# Eval("Concepto").ToString() & "|" & Eval("Tipo").ToString() & "|" & Eval("Material").ToString() %>' />
                </h3>
                <asp:Panel ID="pnlContenido" runat="server">
                    <div class="tabla-scroll">
                        <asp:GridView ID="grvReglas" runat="server" CssClass="tabla-datos" GridLines="None"
                            AutoGenerateColumns="False" DataKeyNames="id_regla,version_fila,concepto,tipo"
                            EmptyDataText="Todavía no hay reglas para este tipo." OnRowCommand="grvReglas_RowCommand">
                            <Columns>
                                <asp:TemplateField HeaderText="Precio máximo de materiales (S/.)">
                                    <ItemTemplate>
                                        <asp:TextBox ID="txtMaximo" runat="server" CssClass="campo campo-corto importe"
                                            aria-label="Precio máximo de materiales" MaxLength="12" inputmode="decimal"
                                            Text='<%# Eval("maximo_material", "{0:0.00}") %>' />
                                    </ItemTemplate>
                                </asp:TemplateField>
                                <asp:TemplateField HeaderText="Precio recomendado (S/.)">
                                    <ItemTemplate>
                                        <asp:TextBox ID="txtImporte" runat="server" CssClass="campo campo-corto importe"
                                            aria-label="Precio recomendado" MaxLength="12" inputmode="decimal"
                                            Text='<%# Eval("importe", "{0:0.00}") %>' />
                                    </ItemTemplate>
                                </asp:TemplateField>
                                <asp:TemplateField HeaderText="Acciones">
                                    <ItemTemplate>
                                        <asp:Button ID="btnGuardar" runat="server" CssClass="boton boton-mini boton-primario"
                                            Text="Guardar" CommandName="GuardarRegla" CausesValidation="False" />
                                        <asp:Button ID="btnQuitar" runat="server" CssClass="boton boton-mini boton-peligro"
                                            Text="Quitar" CommandName="QuitarRegla" CausesValidation="False"
                                            OnClientClick="return confirm('¿Quitar esta regla?');" />
                                    </ItemTemplate>
                                </asp:TemplateField>
                            </Columns>
                        </asp:GridView>
                    </div>
                    <div class="acciones">
                        <asp:TextBox ID="txtNuevoMaximo" runat="server" CssClass="campo campo-corto importe"
                            aria-label="Nuevo precio máximo de materiales" MaxLength="12" inputmode="decimal"
                            placeholder="Precio máximo (S/.)" />
                        <asp:TextBox ID="txtNuevoImporte" runat="server" CssClass="campo campo-corto importe"
                            aria-label="Nuevo precio recomendado" MaxLength="12" inputmode="decimal"
                            placeholder="Precio recomendado (S/.)" />
                        <asp:Button ID="btnAgregar" runat="server" CssClass="boton boton-primario"
                            Text="+" ToolTip="Agregar regla" aria-label="Agregar regla" CommandName="AgregarRegla"
                            CommandArgument='<%# Eval("Concepto").ToString() & "|" & Eval("Tipo").ToString() %>'
                            CausesValidation="False" />
                    </div>
                </asp:Panel>
            </section>
        </ItemTemplate>
    </asp:Repeater>
</asp:Content>
