<img src="assets/icon.svg" width="64" height="64" alt="">

# BloodyWerk

An independent native port of [n8n Werk](https://github.com/n8n-io/werk) in [Blood](https://github.com/anomalyco/blood).

Development is in progress. The reference revision is recorded in [upstream/werk.rev](upstream/werk.rev). The project uses Blood 0.0.25 and Clang. On Apple Silicon or Linux, run the following from the checkout.

```sh
./scripts/bootstrap.sh
.local/toolchain/blood check
.local/toolchain/blood test
```

## License

Apache 2.0. See [NOTICE](NOTICE) and [third-party notices](notices).
