# Manifesto for Slop-Driven Development

This is satire, in case you need it to be explicitly stated.

## Edit the manifesto

All of the text is in [`content/_index.md`](content/_index.md):

## Develop

You need only Docker and [just](https://github.com/casey/just).

```sh
just serve      # live reload at http://localhost:1313
just site       # render the production site into ./public
just build      # build the image sddmanifesto:<git describe>
just run        # build, then run it at http://localhost:8080
just test       # build, then smoke-test the image
```

The Hugo version is pinned in one place, the first `FROM` line of the [`Dockerfile`](Dockerfile), and Dependabot updates it.

## Container

- nginx (`nginxinc/nginx-unprivileged`) serves plain HTTP on port 8080 as uid 101. Terminate TLS at your proxy.
- `GET /healthz` returns `ok`. The image also has a Docker `HEALTHCHECK`.
- The container runs with a read-only root filesystem if `/tmp` is writable (`--read-only --tmpfs /tmp`, or an `emptyDir` in Kubernetes).
- Fingerprinted CSS is cached as immutable, and HTML is revalidated on every request. Responses carry a strict CSP and other security headers.
- Redirects are relative, so they keep the proxy's scheme and host.
- Images are built for `linux/amd64` and `linux/arm64`. Hugo always runs on the build host, so the image builds for both architectures without emulation.

```sh
docker run -d --name sddmanifesto -p 8080:8080 --read-only --tmpfs /tmp ghcr.io/<owner>/<repo>:latest
```

URLs are root-relative by default. To get absolute canonical and Open Graph URLs, set the public origin at build time: use `BASE_URL=https://example.org/ just build` locally, or a `BASE_URL` repository variable in CI.


## License

The manifesto text is licensed under [CC BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/). You can share and adapt it with attribution, but not for commercial purposes, and any adaptation must be released under the same license. See [`LICENSE`](LICENSE).
