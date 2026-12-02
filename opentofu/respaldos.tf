
resource "terraform_data" "respaldo_antes_destruir" {

  depends_on = [
    libvirt_domain.dominio_bd,
    libvirt_domain.dominio_docker,
    libvirt_domain.dominio_web
  ]

  provisioner "local-exec" {
    when       = destroy
    command    = "/bin/bash ../ansible/scripts/sincronizar-respaldos.sh"
    on_failure = fail
  }
}
