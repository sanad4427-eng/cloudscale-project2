output "resource_group_name" {
  description = "Name of the resource group"
  value       = azurerm_resource_group.rg.name
}

output "public_ip" {
  description = "Public IP address of the container"
  value       = azurerm_container_group.aci.ip_address
}

output "fqdn" {
  description = "Full domain name of the container"
  value       = azurerm_container_group.aci.fqdn
}

output "app_url" {
  description = "URL to open the web app"
  value       = "http://${azurerm_container_group.aci.fqdn}"
}