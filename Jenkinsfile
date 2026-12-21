pipeline {
  agent any

  parameters {
    booleanParam(name: 'DESTROY', defaultValue: false, description: 'Tick to DESTROY all DEV infrastructure')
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
            def destroyFlag = params.DESTROY ? '-destroy' : ''
            sh "terraform plan ${destroyFlag} -var-file=dev.tfvars -input=false -out=tfplan"
          }
          sh 'terraform show -no-color tfplan > plan.txt'
          archiveArtifacts artifacts: 'plan.txt'
        }
      }
    }

    stage('Approval') {
      steps {
        script {
          def what = params.DESTROY ? 'DESTROY' : 'APPLY'
          input message: "${what} this plan on DEV? (check plan.txt first)", ok: "Yes, ${what}"
        }
      }
    }

    stage('Apply') {
      steps {
        dir('envs/dev') {
          sh 'terraform apply -input=false tfplan'
        }
      }
    }

    stage('Outputs') {
      when { expression { !params.DESTROY } }
      steps {
        dir('envs/dev') {
          sh 'terraform output | tee outputs.txt'
          archiveArtifacts artifacts: 'outputs.txt'
        }
      }
    }
  }

  post {
    success { echo "Terraform pipeline succeeded (DESTROY=${params.DESTROY})" }
    failure { echo "Terraform pipeline FAILED (DESTROY=${params.DESTROY})" }
    always  { deleteDir() }
  }
}