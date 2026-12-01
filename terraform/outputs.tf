output "resource_group_name" {
  value = azurerm_resource_group.lab.name
}

output "aks_cluster_name" {
  value = azurerm_kubernetes_cluster.lab.name
}

output "location" {
  value = azurerm_kubernetes_cluster.lab.location
}

output "node_vm_size" {
  value = var.node_vm_size
}
