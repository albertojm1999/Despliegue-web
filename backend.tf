terraform {
    backend "s3" {
        bucket       = "s3-deployment-github"
        key          = "despliegue-web/terraform.tfstate"
        region       = "us-east-1"
        use_lockfile = true
    }
}