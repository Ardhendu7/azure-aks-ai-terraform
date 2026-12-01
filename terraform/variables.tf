variable "location" {
  description = "Azure region"
  type        = string
  default     = "swedencentral"
}

variable "project_name" {
  description = "Short project prefix"
  type        = string
  default     = "aks-ai-lab"
}

variable "node_vm_size" {
  description = "Check price, regional availability and quota before choosing."
  type        = string
  default     = "Standard_B2s_v2"
}

variable "node_count" {
  description = "Single-node learning cluster"
  type        = number
  default     = 1
  validation {
    condition     = var.node_count == 1
    error_message = "This low-cost lab intentionally supports exactly one node."
  }
}

variable "kubernetes_version" {
  description = "Leave null to let AKS choose a supported default version."
  type        = string
  default     = null
}
