pipeline {
  agent any

  parameters {
    choice(name: 'ACTION', choices: ['plan', 'apply', 'destroy'], description: 'Terraform action')
  }

  environment {
    TF_VAR_db_password = credentials('dev-db-password')
    TF_IN_AUTOMATION   = 'true'
  }

  options {
    disableConcurrentBuilds()
  }

  stages {
    stage('Init') {
      steps {
        dir('envs/dev') {
          sh 'terraform init -input=false'
        }
      }
    }

    stage('Validate') {
      steps {
        dir('envs/dev') {
          sh 'terraform fmt -check -recursive ../..'
          sh 'terraform validate'
        }
      }
    }

    stage('Plan') {
      steps {
        dir('envs/dev') {
          script {
            if (params.ACTION == 'destroy') {
              sh 'terraform plan -destroy -input=false -out=tfplan'
            } else {
              sh 'terraform plan -input=false -out=tfplan'
            }
          }
        }
      }
    }

    stage('Approval') {
      when { expression { params.ACTION != 'plan' } }
      steps {
        input message: "Run terraform ${params.ACTION} on DEV?", ok: 'Yes, go ahead'
      }
    }

    stage('Apply') {
      when { expression { params.ACTION != 'plan' } }
      steps {
        dir('envs/dev') {
          sh 'terraform apply -input=false tfplan'
          sh 'terraform output'
        }
      }
    }
  }

    post {
    success { echo "Terraform ${params.ACTION} succeeded on DEV" }
    failure { echo "Terraform ${params.ACTION} FAILED on DEV" }
    always  { deleteDir() }
  }
}