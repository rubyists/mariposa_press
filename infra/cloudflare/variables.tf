variable "cloudflare_account_id" {
  description = "Cloudflare account ID hosting the Pages project and Zero Trust Access app."
  type        = string
}

variable "app_name" {
  description = "Display name for the Cloudflare Zero Trust Access application."
  type        = string
  default     = "My Book"
}

variable "book_domain" {
  description = "Custom hostname attached to your Cloudflare Pages book (must belong to a zone in your account)."
  type        = string
}

variable "allowed_emails" {
  description = "Email addresses allowed to request one-time login codes."
  type        = list(string)
}

variable "session_duration" {
  description = "Access session duration (e.g. 720h for 30 days)."
  type        = string
  default     = "720h"
}
