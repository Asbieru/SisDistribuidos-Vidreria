Imports System.Data
Imports System.Globalization

Partial Class wfListadoVentas
    Inherits System.Web.UI.Page

    Private ReadOnly objVenta As New Venta()
    Private autorizado As Boolean

    Protected Sub Page_Load(sender As Object, e As EventArgs) Handles Me.Load
        Dim idUsuario As Integer
        If Session("idUsuario") Is Nothing OrElse Not Integer.TryParse(Session("idUsuario").ToString(), idUsuario) OrElse idUsuario <= 0 Then
            Response.Redirect("~/wfLogin.aspx")
            Return
        End If

        Try
            Dim permisos = New Permiso().codigosPermisoUsuario(idUsuario)
            autorizado = permisos IsNot Nothing AndAlso permisos.Contains("PEDIDOS") AndAlso permisos.Contains("PAGOS")
        Catch ex As Exception
            lblMensaje.Text = "No se pudieron verificar los permisos."
        End Try

        If Not autorizado Then
            pnlListado.Visible = False
            If lblMensaje.Text = "" Then lblMensaje.Text = "No tiene permiso para consultar ventas."
            Return
        End If

        If Not IsPostBack Then
            Dim primerDia As New Date(Today.Year, Today.Month, 1)
            txtDesde.Text = primerDia.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
            txtHasta.Text = Today.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)
            ' Se carga el mismo rango que muestran los filtros (antes cargaba todas las ventas)
            CargarListado("", primerDia, Today)
        End If
    End Sub

    Protected Sub btnBuscar_Click(sender As Object, e As EventArgs)
        If Not autorizado Then Return
        grvVentas.PageIndex = 0
        AplicarFiltros()
    End Sub

    Protected Sub grvVentas_PageIndexChanging(sender As Object, e As GridViewPageEventArgs)
        If Not autorizado Then Return
        grvVentas.PageIndex = e.NewPageIndex
        AplicarFiltros()   ' mantiene los filtros que estaban elegidos
    End Sub

    ' Valida los filtros y carga el listado (lo usan el boton Buscar y el paginador)
    Private Sub AplicarFiltros()
        lblMensaje.Text = ""
        Dim desde As Date
        Dim hasta As Date
        If txtDesde.Text = "" AndAlso txtHasta.Text = "" Then
            CargarListado(txtCliente.Text.Trim(), Nothing, Nothing)
        ElseIf Not Date.TryParseExact(txtDesde.Text, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, desde) OrElse
               Not Date.TryParseExact(txtHasta.Text, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, hasta) Then
            lblMensaje.Text = "Ingrese ambas fechas o deje las dos en blanco para buscar solo por cliente."
        ElseIf desde > hasta Then
            lblMensaje.Text = "La fecha Desde no puede ser posterior a Hasta."
        Else
            CargarListado(txtCliente.Text.Trim(), desde, hasta)
        End If
    End Sub

    Protected Sub btnVerTodas_Click(sender As Object, e As EventArgs)
        If Not autorizado Then Return
        txtCliente.Text = ""
        ddlEstado.SelectedValue = "TODOS"
        txtDesde.Text = ""
        txtHasta.Text = ""
        grvVentas.PageIndex = 0
        CargarListado("", Nothing, Nothing)
    End Sub

    Private Sub CargarListado(cliente As String, desde As Date?, hasta As Date?)
        lblMensaje.Text = ""
        Try
            Dim datos As DataTable = objVenta.Listar(desde, hasta, cliente, ddlEstado.SelectedValue)
            Dim importe As Decimal = 0D
            Dim cobrado As Decimal = 0D
            Dim deuda As Decimal = 0D
            Dim excedentes As Decimal = 0D
            For Each fila As DataRow In datos.Rows
                importe += CDec(fila("total"))
                cobrado += CDec(fila("pagado"))
                Dim saldo As Decimal = CDec(fila("saldo"))
                If saldo > 0D Then deuda += saldo
                If saldo < 0D Then excedentes -= saldo
            Next

            ' Paginacion: si la pagina actual ya no existe (por ejemplo tras una busqueda), se ajusta
            Dim totalPaginas As Integer = Math.Max(1, CInt(Math.Ceiling(datos.Rows.Count / grvVentas.PageSize)))
            If grvVentas.PageIndex >= totalPaginas Then grvVentas.PageIndex = totalPaginas - 1

            grvVentas.DataSource = datos
            grvVentas.DataBind()

            If datos.Rows.Count = 0 Then
                lblResultados.CssClass = "mensaje-info"
                lblResultados.Text = "No se encontraron ventas."
            Else
                Dim primera As Integer = grvVentas.PageIndex * grvVentas.PageSize + 1
                Dim ultima As Integer = Math.Min(primera + grvVentas.PageSize - 1, datos.Rows.Count)
                lblResultados.CssClass = ""
                lblResultados.Text = "Mostrando " & primera & " - " & ultima & " de " & datos.Rows.Count &
                                     " venta(s). P&aacute;gina " & (grvVentas.PageIndex + 1) & " de " & totalPaginas & "."
            End If
            lblResumen.Text = "Importe: S/ " & importe.ToString("N2") &
                " | Cobrado: S/ " & cobrado.ToString("N2") &
                " | Deuda pendiente: S/ " & deuda.ToString("N2") &
                " | Excedentes: S/ " & excedentes.ToString("N2")
        Catch ex As Exception
            grvVentas.DataSource = Nothing
            grvVentas.DataBind()
            lblResultados.Text = ""
            lblResumen.Text = ""
            lblMensaje.Text = "No se pudo cargar el listado de ventas."
        End Try
    End Sub
End Class
