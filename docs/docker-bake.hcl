group "default" {
    targets = ["dev"]
}

target "dev" {
    context = "."
    dockerfile = "docker/development.Dockerfile"
    tags       = ["ghcr.io/cliq-ssh/docs-dev:latest"]
    output     = ["type=docker"]
}
