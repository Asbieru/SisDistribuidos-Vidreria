Imports System.Data
Imports System.Globalization

' FICHA COMERCIAL: pedidos y pagos de un cliente (versión web de frmHistorialClientes).
' El acceso (sesión y permiso CLIENTES) lo valida plantilla.master.
Partial Class wfFichaCliente
    Inherits System.Web.UI.Page

    Private ReadOnly objCliente As New Cliente()

    ' Cliente de la ficha: se fija en la primera carga y viaja en ViewState.
    Private Property IdCliente As Integer
        Get
            If ViewState("idCliente") Is Nothing Then Return 0
            Return Convert.ToInt32(ViewState("idCliente"))
        End Get
        Set(value As Integer)
            ViewState("idCliente") = value
        End Set
    End Property

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        ' Los datos del cliente solo se leen al abrir: filtrar o paginar no vuelve a pedirlos.
        If IsPostBack Then Return

        Dim id As Integer
        If Not Integer.TryParse(Request.QueryString("id"), id) OrElse id <= 0 Then
            MostrarMensaje("Seleccione un cliente desde el listado.", "mensaje-info")
            Return
        End If

        Try
            Dim cliente As DataTable = objCliente.Obtener(id)
            If cliente Is Nothing OrElse cliente.Rows.Count = 0 Then
                MostrarMensaje("El cliente ya no existe. Vuelva al listado.", "mensaje-error")
                Return
            End If

            Dim fila As DataRow = cliente.Rows(0)
            IdCliente = id
            litCliente.Text = DescripcionCliente(fila)
            pnlFicha.Visible = True
            CargarPedidos()
        Catch ex As Exception
            MostrarMensaje("No se pudo abrir la ficha. Vuelva al listado e inténtelo nuevamente. Detalle: " & ex.Message, "mensaje-error")
        End Try
    End Sub

    ' "Nombre | Persona natural | DNI 12345678 | Tel. 987654321"
    Private Shared Function DescripcionCliente(fila As DataRow) As String
        Dim persona As String
        Select Case Convert.ToString(fila("tipo_persona"))
            Case "NATURAL" : persona = "Persona natural"
            Case "JURIDICA" : persona = "Persona jurídica"
            Case Else : persona = "Tipo por clasificar"
        End Select

        Dim tipoDoc As String = Convert.ToString(fila("tipo_documento"))
        Dim documento As String = Convert.ToString(fila("documento"))
        Dim textoDocumento As String
        If tipoDoc = "SIN DOCUMENTO" OrElse (tipoDoc = "" AndAlso documento = "") Then
            textoDocumento = "Sin documento"
        Else
            textoDocumento = (If(tipoDoc = "", "Documento", tipoDoc) & " " & documento).Trim()
        End If

        Dim texto As String = Convert.ToString(fila("nombre")) & " | " & persona & " | " & textoDocumento
        Dim telefono As String = Convert.ToString(fila("telefono"))
        If telefono <> "" Then texto &= " | Tel. " & telefono
        Return texto
    End Function

    ' ------------------------- Pedidos -------------------------

    Private Sub CargarPedidos()
        If IdCliente <= 0 Then Return
        MostrarMensaje("", "")
        CerrarPagos()

        Dim desde As Date? = LeerFecha(txtDesde.Text)
        Dim hasta As Date? = LeerFecha(txtHasta.Text)
        If (txtDesde.Text.Trim() <> "" AndAlso Not desde.HasValue) OrElse
           (txtHasta.Text.Trim() <> "" AndAlso Not hasta.HasValue) Then
            MostrarMensaje("Ingrese fechas válidas.", "mensaje-error")
            Return
        End If
        If desde.HasValue AndAlso hasta.HasValue AndAlso desde.Value > hasta.Value Then
            MostrarMensaje("La fecha Desde no puede ser posterior a Hasta.", "mensaje-error")
            Return
        End If

        Try
            Dim pedidos As DataTable = objCliente.Historial(IdCliente, ddlEstado.SelectedValue, desde, hasta)
            If pedidos Is Nothing Then pedidos = New DataTable()
            Dim cantidad As Integer = pedidos.Rows.Count

            Dim totalPaginas As Integer = Math.Max(1, CInt(Math.Ceiling(cantidad / grvPedidos.PageSize)))
            If grvPedidos.PageIndex >= totalPaginas Then grvPedidos.PageIndex = totalPaginas - 1
            grvPedidos.DataSource = pedidos
            grvPedidos.DataBind()

            ' Los totales suman todos los pedidos del filtro, no solo los de la página visible.
            Dim total As Decimal = 0D, pagado As Decimal = 0D, saldo As Decimal = 0D, aFavor As Decimal = 0D
            Dim cancelados As Integer = 0
            For Each fila As DataRow In pedidos.Rows
                If Convert.ToString(fila("estado")) = "CANCELADO" Then
                    ' Lo cobrado en un pedido cancelado y aún no devuelto queda a favor del cliente.
                    cancelados += 1
                    aFavor += Math.Max(0D, Convert.ToDecimal(fila("pagado")))
                    Continue For
                End If
                total += Convert.ToDecimal(fila("total"))
                pagado += Convert.ToDecimal(fila("pagado"))
                saldo += Convert.ToDecimal(fila("saldo"))
                aFavor += Convert.ToDecimal(fila("excedente"))
            Next

            lblCantidadPedidos.Text = cantidad.ToString()
            lblDetalleCantidad.Text = If(cancelados = 0, "Ninguno cancelado", cancelados.ToString() & " cancelado(s)")
            lblTotalComprado.Text = Soles(total)
            lblTotalPagado.Text = Soles(pagado)
            lblTotalSaldo.Text = Soles(saldo)

            If cantidad = 0 Then
                MostrarResumen("Este cliente no tiene pedidos para los filtros seleccionados.", "mensaje-info")
            Else
                Dim primero As Integer = grvPedidos.PageIndex * grvPedidos.PageSize + 1
                Dim ultimo As Integer = Math.Min(primero + grvPedidos.PageSize - 1, cantidad)
                Dim texto As String = "Mostrando " & primero & " - " & ultimo & " de " & cantidad &
                                      " pedido(s). Página " & (grvPedidos.PageIndex + 1) & " de " & totalPaginas & "."
                If aFavor > 0D Then texto &= " Saldo a favor del cliente: " & Soles(aFavor) & "."
                MostrarResumen(texto, "")
            End If
        Catch ex As Exception
            MostrarMensaje("No se pudieron cargar los pedidos. Vuelva a intentar. Detalle: " & ex.Message, "mensaje-error")
        End Try
    End Sub

    ' Fecha de un TextBox type="date" (yyyy-MM-dd); Nothing si está vacía o no es válida.
    Private Shared Function LeerFecha(texto As String) As Date?
        Dim fecha As Date
        If Date.TryParseExact(If(texto, "").Trim(), "yyyy-MM-dd", CultureInfo.InvariantCulture,
                              DateTimeStyles.None, fecha) Then Return fecha
        Return Nothing
    End Function

    Protected Sub btnFiltrar_Click(sender As Object, e As EventArgs)
        grvPedidos.PageIndex = 0   ' un filtro nuevo empieza en la página 1
        CargarPedidos()
    End Sub

    Protected Sub btnVerTodos_Click(sender As Object, e As EventArgs)
        ddlEstado.SelectedIndex = 0
        txtDesde.Text = ""
        txtHasta.Text = ""
        grvPedidos.PageIndex = 0
        CargarPedidos()
    End Sub

    Protected Sub grvPedidos_PageIndexChanging(sender As Object, e As GridViewPageEventArgs)
        grvPedidos.PageIndex = e.NewPageIndex
        CargarPedidos()   ' mantiene los filtros que estaban escritos
    End Sub

    ' ------------------------- Pagos de un pedido -------------------------

    Protected Sub grvPedidos_RowCommand(sender As Object, e As GridViewCommandEventArgs)
        If IdCliente <= 0 OrElse e.CommandName <> "VerPagos" Then Return
        Dim idPedido As Integer
        If Not Integer.TryParse(Convert.ToString(e.CommandArgument), idPedido) OrElse idPedido <= 0 Then Return

        MostrarMensaje("", "")
        Try
            Dim pagos As DataTable = objCliente.PagosDePedido(IdCliente, idPedido)
            grvPagos.DataSource = pagos
            grvPagos.DataBind()
            lblPagosTitulo.Text = "Pagos del pedido N° " & idPedido.ToString()
            If pagos Is Nothing OrElse pagos.Rows.Count = 0 Then
                lblPagos.CssClass = "mensaje-info"
                lblPagos.Text = "Este pedido todavía no registra pagos."
            Else
                lblPagos.CssClass = ""
                lblPagos.Text = "Una fila por método de pago. Los vueltos y devoluciones se resaltan y restan del total pagado."
            End If
            pnlPagos.Visible = True
        Catch ex As Exception
            CerrarPagos()
            MostrarMensaje("No se pudieron cargar los pagos. Vuelva a seleccionar el pedido. Detalle: " & ex.Message, "mensaje-error")
        End Try
    End Sub

    Protected Sub grvPagos_RowDataBound(sender As Object, e As GridViewRowEventArgs)
        If e.Row.RowType <> DataControlRowType.DataRow Then Return
        Dim fila As DataRowView = TryCast(e.Row.DataItem, DataRowView)
        If fila Is Nothing Then Return
        ' Vuelto y devolución se guardan en negativo: se pintan igual que en Pagos.
        If TipoMovimiento(fila("metodo")) <> "Pago" Then
            e.Row.CssClass = (e.Row.CssClass & " fila-negativa").Trim()
        End If
    End Sub

    Protected Sub btnCerrarPagos_Click(sender As Object, e As EventArgs)
        CerrarPagos()
    End Sub

    Private Sub CerrarPagos()
        pnlPagos.Visible = False
        grvPagos.DataSource = Nothing
        grvPagos.DataBind()
    End Sub

    ' ------------------------- Formato -------------------------

    Protected Function ClaseEstado(estado As Object) As String
        Select Case Convert.ToString(estado)
            Case "PAGADO" : Return "estado-pagado"
            Case "PARCIAL" : Return "estado-parcial"
            Case "PENDIENTE" : Return "estado-pendiente"
            Case "CANCELADO" : Return "estado-cancelado"
            Case Else : Return ""
        End Select
    End Function

    Protected Function TextoEstado(estado As Object) As String
        Select Case Convert.ToString(estado)
            Case "PAGADO" : Return "Pagado"
            Case "PARCIAL" : Return "Pago parcial"
            Case "PENDIENTE" : Return "Pendiente de pago"
            Case "CANCELADO" : Return "Cancelado"
            Case Else : Return Server.HtmlEncode(Convert.ToString(estado))
        End Select
    End Function

    ' sp_cli_pagos_pedido devuelve el método con el sufijo " / vuelto" o " / devolución".
    Protected Function TipoMovimiento(metodo As Object) As String
        Dim texto As String = Convert.ToString(metodo)
        If texto.EndsWith(" / vuelto", StringComparison.OrdinalIgnoreCase) Then Return "Vuelto"
        If texto.EndsWith(" / devolución", StringComparison.OrdinalIgnoreCase) Then Return "Devolución"
        Return "Pago"
    End Function

    Protected Function MetodoPago(metodo As Object) As String
        Dim texto As String = Convert.ToString(metodo)
        Dim corte As Integer = texto.LastIndexOf(" / ", StringComparison.Ordinal)
        Return If(TipoMovimiento(texto) = "Pago" OrElse corte < 0, texto, texto.Substring(0, corte))
    End Function

    Private Shared Function Soles(monto As Decimal) As String
        Return "S/ " & monto.ToString("N2", CultureInfo.InvariantCulture)
    End Function

    ' Codificado y solo la primera línea: no se pinta HTML ni el detalle SQL técnico.
    Private Sub MostrarMensaje(texto As String, clase As String)
        Dim lineas As String() = If(texto, "").Split(New Char() {ControlChars.Cr, ControlChars.Lf}, StringSplitOptions.RemoveEmptyEntries)
        lblMensaje.CssClass = clase
        lblMensaje.Text = Server.HtmlEncode(If(lineas.Length = 0, "", lineas(0)))
    End Sub

    Private Sub MostrarResumen(texto As String, clase As String)
        lblResumen.CssClass = clase
        lblResumen.Text = Server.HtmlEncode(texto)
    End Sub
End Class
