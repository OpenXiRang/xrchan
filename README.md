<div align="center">

<h1>xrchan</h1>

<a href="https://github.com/OpenXiRang/xrspec"><img alt="spec" src="https://img.shields.io/badge/spec-v2.0.0-4C6A92?style=flat-square"></a>
<img alt="lang" src="https://img.shields.io/badge/lang-BSV-4C6A92?style=flat-square">
<a href="LICENSE-MIT"><img alt="MIT" src="https://img.shields.io/badge/MIT-5E81AC?style=flat-square"></a>
<a href="LICENSE-APACHE"><img alt="Apache-2.0" src="https://img.shields.io/badge/Apache--2.0-6D8CB5?style=flat-square"></a>
<a href="LICENSE-MULAN"><img alt="MulanPSL-2.0" src="https://img.shields.io/badge/MulanPSL--2.0-8FC6D6?style=flat-square"></a>

<sub>OpenXiRang L2 zero-wait/elastic/credit channel adapters, register cuts/mux/demux/CDC, arbiters, and exclusive monitors.</sub>

</div>

<hr>

### Modules

- `Waist`: `mkRegCut`, `mkChanCut`, `mkRegMux`, `mkRegDemux`, `mkRegCdc`, `asTarget`, `mkRegTimeout`, `mkRegWindow`, `mkArb`, `mkExclMonitor`.
- `StreamChan`: `StreamSkid`, `mkStreamSkid`, `mkStreamFifo`, `mkStreamCdc`, `StreamGearbox2to1`, `mkStreamGearbox2to1`.
- `CreditChan`: `CreditLink`, `mkCreditLink` implementing `xrabi::ChanAbi::CreditChan`.
- `AsyncFifo` / `McpSync`: dual-clock Gray-coded `mkAsyncFifo`, `mkMcpSync`, and `mkChanAsyncCdc` CDC lifters.

### Usage

```console
$ ran lint xrchan
$ ran test xrchan
```

<hr>

### License

Licensed under [MIT](LICENSE-MIT), [Apache-2.0](LICENSE-APACHE), or [MulanPSL-2.0](LICENSE-MULAN).
