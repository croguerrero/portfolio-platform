# Portfolio Platform

Infrastructure and reliability practices for [portfolio.slopeit.com](https://portfolio.slopeit.com). The website and its CI/CD pipeline live in [personalweb](https://github.com/croguerrero/personalweb).

> **Status: early stage.** The [bootstrap](bootstrap/README.md) code is ready for review but has not been applied, so this repository does not manage any infrastructure yet. The roadmap shows what is done.

## Goal

Give each pull request that changes the website its own temporary environment. After the merge, remove it once production has been verified.

```mermaid
flowchart LR
    PR[Pull request] --> Checks[Build, tests, SCA, SAST]
    Checks --> Preview[Create or update preview]
    Preview --> Test[Test the preview URL]
    Test --> Review[Review]
    Review -->|merged| Deploy[Deploy to production]
    Review -->|closed without merging| Remove[Remove preview]
    Deploy --> Verify{Production verified?}
    Verify -->|yes| Remove
    Verify -->|no| Keep[Keep for up to 24 hours]
    Keep --> Remove
```

If a merge needs no deployment, the preview is removed without waiting for one.

## Planned design

- **Shared base, temporary content:** one private S3 bucket and one CloudFront distribution serve all previews. Each pull request gets its own path in the bucket and its own URL. A future demo API will add a temporary Lambda function for each pull request.
- **Separate access:** production and previews will use different GitHub environments and AWS roles. GitHub Actions will get short-lived AWS credentials through OIDC. Pull requests from forks will not be published.
- **Reliable cleanup:** the same cleanup process will run after relevant events and once a day. It will check the current state of each pull request and deployment before removing anything.
- **No preview caching:** removed previews will not stay available in the CloudFront cache. As a trade-off, previews will not test production caching.
- **Terraform access:** changes will use a project-specific role that requires MFA. State will be stored in a private, encrypted and versioned S3 bucket.

## Roadmap

| Phase | Scope | Status |
|---|---|---|
| 1. Foundations | Safer deployment detection and protected `main` in `personalweb` | Done |
| | [Terraform role and state](bootstrap/README.md) | Code ready, not applied |
| | Separate production access, deployed version checks | Planned |
| 2. Ephemeral environments | Create, test, update and remove a preview for each pull request | Planned |
| 3. SLOs | Synthetic checks, error budgets, burn-rate alerts and a Grafana dashboard | Planned |
| 4. DORA metrics | Delivery metrics based on verified deployments and recorded incidents | Planned |
| 5. Demo API | Temporary API environments and a repeatable rollback exercise, clearly labeled as a simulation | Planned |

## Security

Do not commit Terraform state, plans, variable files, credentials or AWS account IDs. `.gitignore` excludes common sensitive files, but always review changes before committing.
