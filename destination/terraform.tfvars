# This file contains the configuration for migrating hosted zones
# from source account to destination account

profile     = "dest-prod" 
region      = "ap-south-1"
environment = "production"

hosted_zones = {
  "gaussb_io" = {
    name                = "gaussb.io"
    comment             = "Managed by Terraform, Migrated from Management Account"
    tags = {}
  }
  "gaussb_com" = {
    name                = "gaussb.com"
    comment             = "Managed by Terraform, Migrated from Management Account"
    tags = {
        ManagedBy = "Terraform"
    }
  }
}

dns_records = {
  "gaussb_io" = [
    {
      name    = "dizjxr5dyegawj7bek4xhnaiznj3iifu._domainkey.gaussb.io"
      type    = "CNAME"
      ttl     = 1800
      records = ["dizjxr5dyegawj7bek4xhnaiznj3iifu.dkim.amazonses.com"]
    },
    {
      name    = "qpbnl2aqqxerjaxh3w6omqopw3sxrx5y._domainkey.gaussb.io"
      type    = "CNAME"
      ttl     = 1800
      records = ["qpbnl2aqqxerjaxh3w6omqopw3sxrx5y.dkim.amazonses.com"]
    },
    {
      name    = "xnztznesp5wc7e6zzgpu64odjcg2r3en._domainkey.gaussb.io"
      type    = "CNAME"
      ttl     = 1800
      records = ["xnztznesp5wc7e6zzgpu64odjcg2r3en.dkim.amazonses.com"]
    },
    {
      name    = "test.gaussb.io"
      type    = "A"
      ttl     = 300
      records = ["10.0.101.22"]
    },
  ]

  "gaussb_com" = []

}
