terraform {
  backend "s3" {
    bucket       = "cdebite-platform-state-file"
    key          = "production/terraform.tfstate"
    use_lockfile = true
    region       = "eu-central-1"
  }
}