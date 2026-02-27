# How to use curl and jq

*2026-02-27T03:53:33Z by Showboat 0.6.1*
<!-- showboat-id: c0e72fdf-314f-4521-ac9b-4626e3d6957b -->

Here is how to use curl and jq together

```bash
curl -s https://api.github.com/repos/simonw/rodney |jq .description
```

```output
"CLI tool for interacting with the web"
```

And the curl logo, to demonstrate the image command:

curl -o curl-logo.png https://curl.se/logo/curl-logo.png && echo curl-logo.png
