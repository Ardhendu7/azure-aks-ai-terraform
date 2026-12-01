resource "azurerm_resource_group" "lab" {
  name     = "${var.project_name}-rg"
  location = var.location

  tags = {
    project     = "azure-ai-learning"
    environment = "temporary-lab"
    managed_by  = "terraform"
  }
}

resource "azurerm_kubernetes_cluster" "lab" {
  name                = "${var.project_name}-aks"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  dns_prefix          = "${var.project_name}-dns"

  sku_tier                  = "Free"
  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  kubernetes_version = var.kubernetes_version

  default_node_pool {
    name                        = "system"
    node_count                  = var.node_count
    vm_size                     = var.node_vm_size
    type                        = "VirtualMachineScaleSets"
    os_sku                      = "Ubuntu"
    os_disk_size_gb             = 64
    temporary_name_for_rotation = "tempsys"
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin    = "azure"
    load_balancer_sku = "standard"
    network_policy    = "azure"
  }

  local_account_disabled = false

  tags = {
    project     = "azure-ai-learning"
    environment = "temporary-lab"
  }
}
