variable "image" {
  type        = string
  description = "Fully qualified container image, including immutable tag"
  default     = "nginx:1.28-alpine"
}

job "nginx-assessment" {
  datacenters = ["dc1"]
  type        = "service"

  update {
    max_parallel      = 1
    min_healthy_time  = "10s"
    healthy_deadline  = "3m"
    progress_deadline = "5m"
    auto_revert       = true
  }

  group "web" {
    count          = 1
    shutdown_delay = "5s"

    network {
      port "http" {
        static = 8080
        to     = 80
      }
    }

    service {
      provider = "nomad"
      name     = "nginx-assessment"
      port     = "http"

      check {
        name     = "http-health"
        type     = "http"
        path     = "/"
        interval = "10s"
        timeout  = "2s"
      }
    }

    task "nginx" {
      driver = "docker"

      config {
        image = var.image
        ports = ["http"]

        # Docker sends container stdout/stderr to Fluent Bit's Forward input.
        # Run the logging stack on the Nomad client host for this local setup.
        logging {
          type = "fluentd"
          config {
            fluentd-address = "127.0.0.1:24224"
            tag             = "nomad.nginx"
          }
        }
      }

      resources {
        cpu    = 100
        memory = 64
      }

      logs {
        max_files     = 5
        max_file_size = 10
      }
    }
  }
}
