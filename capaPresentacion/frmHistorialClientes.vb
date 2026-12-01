Imports capaNegocio

Public Class frmHistorialClientes
    Implements IFormularioTema
    Public Property tema As String = "CLARO" Implements IFormularioTema.tema
    Public Property idCliente As Integer
    Private ReadOnly objCliente As New Cliente
    Private cargando As Boolean = True

    Private Sub frmHistorialClientes_Load(sender As Object, e As EventArgs) Handles MyBase.Load
        AplicarTema(Me, tema)
        Dim p As Paleta = Temas.Obtener(tema)
        Panel2.BackColor = p.Fondo
        lblTitulo.ForeColor = p.Titulo
        cmbEstado.Items.AddRange(New Object() {TODOS, "PENDIENTE", "PARCIAL", "PAGADO", "CANCELADO"})
        cmbEstado.SelectedIndex = 0
        dtpDesde.Value = New Date(Today.Year, Today.Month, 1)
        dtpHasta.Value = Today
        cargando = False
        cargarHistorial()
    End Sub

    Public Sub cargarHistorial()
        If chkFechas.Checked AndAlso dtpDesde.Value.Date > dtpHasta.Value.Date Then
            MessageBox.Show("La fecha Desde no puede ser posterior a Hasta.", "Historial de clientes",
                MessageBoxButtons.OK, MessageBoxIcon.Warning)
            dtpDesde.Focus()
            Return
        End If
        cargando = True
        Try
            Dim cliente As DataTable = objCliente.Obtener(idCliente)
            If cliente.Rows.Count = 0 Then Throw New Exception("El cliente ya no existe. Seleccione otro cliente.")
            lblCliente.Text = "Cliente: " & DescripcionCliente(cliente.Rows(0))
            Dim estado As String = If(cmbEstado.SelectedIndex <= 0, Nothing, cmbEstado.SelectedItem.ToString())
            Dim desde As Date? = Nothing
            Dim hasta As Date? = Nothing
            If chkFechas.Checked Then
                desde = dtpDesde.Value.Date
                hasta = dtpHasta.Value.Date
            End If
            Dim pedidos As DataTable = objCliente.Historial(idCliente, estado, desde, hasta)
            lblFiltro.Text = "Pedidos: " & If(estado, TODOS) & " | " &
                If(chkFechas.Checked, "Del " & dtpDesde.Value.ToString("dd/MM/yyyy") &
                   " al " & dtpHasta.Value.ToString("dd/MM/yyyy"), "Todas las fechas")
            dgvPedidos.DataSource = pedidos
            Encabezados(dgvPedidos, "id_pedido|Pedido N°", "fecha|Fecha", "estado|Estado",
                        "vendedor|Vendedor", "total|Total", "pagado|Pagado",
                        "saldo|Saldo", "excedente|Excedente")
            dgvPedidos.Columns("fecha").DefaultCellStyle.Format = "dd/MM/yyyy HH:mm"
            dgvPedidos.Columns("vendedor").FillWeight = 160
            FormatoSoles(dgvPedidos, "total", "pagado", "saldo", "excedente")
            If dgvPedidos.Rows.Count > 0 Then
                dgvPedidos.CurrentCell = dgvPedidos.Rows(0).Cells("id_pedido")
            End If
            Dim total As Decimal = 0D
            Dim pagado As Decimal = 0D
            Dim saldo As Decimal = 0D
            Dim aFavor As Decimal = 0D
            For Each fila As DataRow In pedidos.Rows
                If fila("estado").ToString() = "CANCELADO" Then
                    ' Lo cobrado en un pedido cancelado y aún no devuelto queda a favor del cliente.
                    aFavor += Math.Max(0D, CDec(fila("pagado")))
                Else
                    total += CDec(fila("total"))
                    pagado += CDec(fila("pagado"))
                    saldo += CDec(fila("saldo"))
                    aFavor += CDec(fila("excedente"))
                End If
            Next
            lblResumen.Text = "Resumen del filtro (sin cancelados):  Total " & Soles(total) &
                              "   |   Pagado " & Soles(pagado) & "   |   Saldo pendiente " & Soles(saldo) &
                              If(aFavor > 0D, "   |   A favor del cliente " & Soles(aFavor), "")
            lblCantidad.Text = If(pedidos.Rows.Count = 0, "Este cliente no tiene pedidos en el filtro seleccionado.",
                                  "Pedidos encontrados: " & pedidos.Rows.Count.ToString())
        Catch ex As Exception
            dgvPedidos.DataSource = Nothing
            dgvPagos.DataSource = Nothing
            lblCliente.Text = "No se pudo cargar el cliente."
            lblResumen.Text = "Resumen no disponible."
            lblCantidad.Text = "Presione Actualizar o seleccione otro cliente."
            MessageBox.Show(ex.Message, "Historial de clientes", MessageBoxButtons.OK, MessageBoxIcon.Error)
        Finally
            cargando = False
        End Try
        cargarPagos()
    End Sub

    Private Sub cargarPagos()
        dgvPagos.DataSource = Nothing
        lblPagos.Text = "PAGOS DEL PEDIDO: seleccione una fila del listado superior."
        If dgvPedidos.CurrentRow Is Nothing OrElse Not dgvPedidos.Columns.Contains("id_pedido") Then Return
        Try
            Dim idPedido As Integer = CInt(dgvPedidos.CurrentRow.Cells("id_pedido").Value)
            Dim pagos As DataTable = objCliente.PagosDePedido(idCliente, idPedido)
            ' El SP une método y tipo ("Efectivo / vuelto"): se separan para leerlos mejor.
            pagos.Columns.Add("tipo_movimiento", GetType(String))
            pagos.Columns.Add("metodo_pago", GetType(String))
            For Each fila As DataRow In pagos.Rows
                Dim metodo As String = fila("metodo").ToString()
                Dim corte As Integer = metodo.LastIndexOf(" / ", StringComparison.Ordinal)
                fila("tipo_movimiento") = "Pago"
                fila("metodo_pago") = metodo
                If metodo.EndsWith(" / vuelto", StringComparison.OrdinalIgnoreCase) Then fila("tipo_movimiento") = "Vuelto"
                If metodo.EndsWith(" / devolución", StringComparison.OrdinalIgnoreCase) Then fila("tipo_movimiento") = "Devolución"
                If fila("tipo_movimiento").ToString() <> "Pago" Then fila("metodo_pago") = metodo.Substring(0, corte)
            Next
            dgvPagos.DataSource = pagos
            Encabezados(dgvPagos, "id_pago|Movimiento N°", "fecha|Fecha", "tipo_movimiento|Tipo",
                        "metodo_pago|Método de pago", "monto_metodo|Importe del método",
                        "total_pago|Total del movimiento", "comprobante|Comprobante")
            dgvPagos.Columns("fecha").DefaultCellStyle.Format = "dd/MM/yyyy HH:mm"
            FormatoSoles(dgvPagos, "monto_metodo", "total_pago")
            dgvPagos.Columns("comprobante").FillWeight = 180
            lblPagos.Text = "PAGOS DEL PEDIDO N° " & idPedido.ToString() &
                            If(pagos.Rows.Count = 0, ": este pedido todavía no registra pagos.",
                               " (una fila por método; vueltos y devoluciones en rojo restan del total pagado).")
        Catch ex As Exception
            lblPagos.Text = "No se pudieron cargar los pagos del pedido."
            MessageBox.Show(ex.Message, "Pagos del cliente", MessageBoxButtons.OK, MessageBoxIcon.Error)
        End Try
    End Sub

    ' ---------------- Formato ----------------

    ' "Nombre  |  Persona natural  |  DNI 12345678"
    Private Shared Function DescripcionCliente(fila As DataRow) As String
        Dim persona As String
        Select Case fila("tipo_persona").ToString()
            Case "NATURAL" : persona = "Persona natural"
            Case "JURIDICA" : persona = "Persona jurídica"
            Case Else : persona = "Tipo por clasificar"
        End Select
        Dim tipoDoc As String = fila("tipo_documento").ToString()
        Dim documento As String = fila("documento").ToString()
        Dim textoDocumento As String = If(tipoDoc = "SIN DOCUMENTO" OrElse (tipoDoc = "" AndAlso documento = ""),
            "Sin documento", (If(tipoDoc = "", "Documento", tipoDoc) & " " & documento).Trim())
        Return fila("nombre").ToString() & "  |  " & persona & "  |  " & textoDocumento
    End Function

    Private Shared Function Soles(monto As Decimal) As String
        Return monto.ToString("'S/ '#,##0.00")
    End Function

    Private Shared Sub FormatoSoles(dgv As DataGridView, ParamArray columnas() As String)
        For Each columna As String In columnas
            dgv.Columns(columna).DefaultCellStyle.Format = "'S/ '#,##0.00"
            dgv.Columns(columna).DefaultCellStyle.Alignment = DataGridViewContentAlignment.MiddleRight
        Next
    End Sub

    ' Estados del pedido en texto legible; cancelado en el color de alerta del tema.
    Private Sub dgvPedidos_CellFormatting(sender As Object, e As DataGridViewCellFormattingEventArgs) Handles dgvPedidos.CellFormatting
        If e.RowIndex < 0 OrElse dgvPedidos.Columns(e.ColumnIndex).Name <> "estado" OrElse e.Value Is Nothing Then Return
        Select Case e.Value.ToString()
            Case "PENDIENTE" : e.Value = "Pendiente de pago"
            Case "PARCIAL" : e.Value = "Pago parcial"
            Case "PAGADO" : e.Value = "Pagado"
            Case "CANCELADO"
                e.Value = "Cancelado"
                e.CellStyle.ForeColor = ColorAlerta(tema)
            Case Else : Return
        End Select
        e.FormattingApplied = True
    End Sub

    ' Vueltos y devoluciones (montos negativos) en el color de alerta del tema.
    Private Sub dgvPagos_CellFormatting(sender As Object, e As DataGridViewCellFormattingEventArgs) Handles dgvPagos.CellFormatting
        If e.RowIndex < 0 OrElse Not dgvPagos.Columns.Contains("tipo_movimiento") Then Return
        If Convert.ToString(dgvPagos.Rows(e.RowIndex).Cells("tipo_movimiento").Value) <> "Pago" Then
            e.CellStyle.ForeColor = ColorAlerta(tema)
        End If
    End Sub

    Private Sub dgvPedidos_SelectionChanged(sender As Object, e As EventArgs) Handles dgvPedidos.SelectionChanged
        If Not cargando Then cargarPagos()
    End Sub

    Private Sub cmbEstado_SelectedIndexChanged(sender As Object, e As EventArgs) Handles cmbEstado.SelectedIndexChanged
        If Not cargando Then cargarHistorial()
    End Sub

    Private Sub btnActualizar_Click(sender As Object, e As EventArgs) Handles btnActualizar.Click
        cargarHistorial()
    End Sub

    Private Sub chkFechas_CheckedChanged(sender As Object, e As EventArgs) Handles chkFechas.CheckedChanged
        dtpDesde.Enabled = chkFechas.Checked
        dtpHasta.Enabled = chkFechas.Checked
        If Not cargando Then cargarHistorial()   ' igual que el filtro de estado
    End Sub

    Private Sub btnVerTodos_Click(sender As Object, e As EventArgs) Handles btnVerTodos.Click
        cargando = True
        chkFechas.Checked = False
        cmbEstado.SelectedIndex = 0
        cargando = False
        cargarHistorial()
    End Sub

    Private Sub btnCambiarCliente_Click(sender As Object, e As EventArgs) Handles btnCambiarCliente.Click
        Using formulario As New frmListadoClientes With {.tema = tema, .modoSeleccion = True}
            If formulario.ShowDialog(Me) = DialogResult.OK Then
                idCliente = formulario.idClienteSeleccionado
                cargando = True
                cmbEstado.SelectedIndex = 0
                chkFechas.Checked = False
                cargando = False
                cargarHistorial()
            End If
        End Using
    End Sub

    Private Sub btnCerrar_Click(sender As Object, e As EventArgs) Handles btnCerrar.Click
        Close()
    End Sub
End Class
