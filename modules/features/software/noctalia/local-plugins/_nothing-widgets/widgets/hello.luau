-- Temporary scaffold check; removed once the first real widget exists.
function update()
  desktopWidget.render(ui.column({ padding = 16, radius = 24, fill = "surface_container",
    align = "center", justify = "center" }, {
    ui.label({ text = "HELLO", fontSize = 32, color = "primary" }),
  }))
end
update()
