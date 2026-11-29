# URL Shortener

A zero-idle-compute-cost, event-driven URL shortener on AWS, deployed in `ap-south-1` and served at [short.jeevanandan.me](https://short.jeevanandan.me). The request path has no always-on compute: API Gateway invokes Python 3.13 Lambda functions, and DynamoDB on-demand storage persists short-code mappings. Terraform separates long-lived foundation resources (remote state, TLS certificate, and custom domain) from the independently managed application stack. The API Gateway regional custom domain terminates TLS and routes requests to the HTTP API.

> **Cost note:** The architecture avoids provisioned or continuously running application compute and uses DynamoDB `PAY_PER_REQUEST`. This is designed for very low, usage-based costs, not a guarantee of zero AWS charges. State storage, requests, data transfer, and usage beyond applicable free tiers may incur charges.

## Architecture

```mermaid
flowchart LR
    subgraph Create["Create a short URL"]
        Client["Client / Frontend UI"] -->|"POST /shorten"| Domain["https://short.jeevanandan.me"]
        Domain --> API["API Gateway HTTP API"]
        API --> CreateLambda["create_url.py<br/>Python 3.13"]
        CreateLambda -->|"PutItem<br/>attribute_not_exists(code)"| DDB[("DynamoDB<br/>url-shortener-urls")]
        DDB -->|"201 + short URL"| CreateLambda
    end

    subgraph Redirect["Resolve a short URL"]
        Visitor["Visitor"] -->|"GET /{code}"| Domain
        API --> RedirectLambda["redirect_url.py<br/>Python 3.13"]
        RedirectLambda -->|"GetItem"| DDB
        DDB -->|"long_url"| RedirectLambda
        RedirectLambda -->|"302 Location: long_url"| Visitor
    end

    Foundation["Foundation Terraform<br/>S3 state + ACM TLS + API custom domain"] -.-> Domain
    App["Application Terraform<br/>HTTP API + Lambda + DynamoDB + IAM"] -.-> API
```

The foundation and application layers use separate Terraform state keys in the same encrypted S3 bucket. The foundation is intended to outlive application deployments; the application layer can be changed independently.

### Supplemental architecture diagrams

These are high-level illustrations; the Terraform configuration in this repository is the source of truth. The diagrams include GitHub Actions CI/CD, Lambda VPC attachment, and Route 53-managed DNS, which are not provisioned here.

![Serverless infrastructure overview](docs/images/serverless-infrastructure-overview.png)

![Foundation and application Terraform stack topology](docs/images/terraform-stack-topology.png)

## API

### Create a short URL

`POST https://short.jeevanandan.me/shorten`

```bash
curl -X POST https://short.jeevanandan.me/shorten \
  -H 'Content-Type: application/json' \
  -d '{"url":"https://example.com/a/long/path"}'
```

Successful requests return `201 Created` with a generated seven-character code and its short URL:

```json
{
  "code": "Ab3xYz9",
  "short_url": "https://short.jeevanandan.me/Ab3xYz9",
  "long_url": "https://example.com/a/long/path"
}
```

The handler accepts absolute `http` and `https` URLs. It writes each mapping conditionally so a code collision cannot overwrite an existing mapping, and retries up to five times.

### Redirect

Open `https://short.jeevanandan.me/{code}`. A known code responds with `302 Found` and a `Location` header pointing to the original URL. An unknown code returns `404`.

## Repository layout

```text
foundation/             Long-lived shared AWS resources and Terraform state
  resource.tf           S3 state bucket, ACM certificate, API Gateway domain
  version.tf            Foundation remote state backend and provider versions
app/
  lambda/
    create_url.py       POST /shorten handler
    redirect_url.py     GET /{code} handler
  terraform/
    resource.tf         DynamoDB, IAM, Lambda, HTTP API, routes and mapping
    version.tf          Application remote state backend and provider versions
```

The application provisions:

- DynamoDB table `url-shortener-urls` with on-demand (`PAY_PER_REQUEST`) billing.
- Separate Lambda execution roles. The create function receives `dynamodb:PutItem`; the redirect function receives `dynamodb:GetItem`, each scoped to the URL table.
- Python 3.13 Lambda functions behind API Gateway v2 HTTP API routes `POST /shorten` and `GET /{code}`.

The foundation provisions the encrypted, versioned, private S3 state bucket with native S3 lockfile locking, a DNS-validated ACM certificate, and the regional API Gateway custom domain with TLS 1.2.

## Deployment

### Prerequisites

- Terraform `>= 1.11`
- AWS CLI credentials with permission to manage the resources in both Terraform layers
- An AWS profile named `terraform` (or update the backend and provider configuration)
- Control of DNS for `jeevanandan.me`

Both backend configurations point to `jeevanandan-url-shortener-tfstate-ap-south-1-633398616178`; the bucket must exist before Terraform can initialize an S3 backend. On the first deployment, temporarily disable the S3 backend in `foundation/version.tf` and initialize with local state. Create the ACM certificate first, publish its validation CNAME, and then apply the full foundation so it creates the state bucket. Restore the S3 backend and migrate the local state with `terraform init -migrate-state`. The application backend depends on this bucket.

### Apply the foundation

For the first deployment, after initializing `foundation/` with local state, create the certificate and read its validation record:

```bash
cd foundation
terraform init
terraform apply -target=aws_acm_certificate.shortener
terraform output -json acm_validation_records
```

Publish the returned ACM validation CNAME with your DNS provider. Then apply the full foundation configuration, restore the S3 backend, and migrate the local state as described above. For subsequent deployments, use `terraform init` and `terraform apply` with the S3 backend enabled.

The foundation outputs the custom-domain target as `custom_domain_target`; publish a CNAME for `short.jeevanandan.me` pointing to this target. The ACM validation CNAME and custom-domain CNAME must both be present in DNS; DNS records are not created by this repository's Terraform configuration.

### Apply the application

After the foundation and domain are ready, deploy the application from `app/terraform/`:

```bash
cd app/terraform
terraform init
terraform apply
terraform output
```

The `shortener_base_url` output should be `https://short.jeevanandan.me`. Verify by creating a short URL with the API example above and requesting the returned URL.

## Deployment evidence

Foundation setup, including the ACM certificate and Terraform state bucket:

![Foundation deployment output](docs/images/foundation-deployment.png)

Application deployment and live API smoke test showing successful URL creation and redirect:

![Application deployment and API smoke test](docs/images/api-deployment-and-smoke-test.png)

## Design notes

- **Event-driven:** Requests invoke Lambda only when needed; there are no servers or provisioned DynamoDB capacity to keep running.
- **Separated lifecycles:** The shared foundation state is isolated from the application state to protect long-lived domain and backend resources during application changes.
- **Least privilege:** Each Lambda role has only the DynamoDB action required by its handler, scoped to the application table.
- **Collision-safe codes:** Random seven-character alphanumeric codes are inserted with `attribute_not_exists(code)` and retried if already present.
- **TLS at the custom domain:** API Gateway uses a regional ACM certificate for HTTPS on the short domain.

## Links

- Live shortener: [short.jeevanandan.me](https://short.jeevanandan.me)
- Portfolio: [jeevanandan.me](https://jeevanandan.me)
