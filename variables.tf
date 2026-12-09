variable "student_name" {
  description = "Team name used in resource names and tags"
  type        = string
  default     = "sanad-zubair"
}

variable "location" {
  description = "Azure region allowed for Azure for Students"
  type        = string
  default     = "germanywestcentral"
}

variable "docker_image" {
  description = "Docker Hub image to run (placeholder until the app image is ready)"
  type        = string
  default     = "alzubairalojali/cloudscale-app:v1"
}

variable "dns_label" {
  description = "DNS label for the public URL (must be unique in the region)"
  type        = string
  default     = "sanad-zubair-proj2"
}
