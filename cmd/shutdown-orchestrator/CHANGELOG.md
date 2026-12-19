# Changelog

## [1.1.34](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.33...shutdown-orchestrator/v1.1.34) (2026-12-19)


### Dependencies

* **deps:** update container image gcr.io/distroless/static to 8ce6dd8 ([#4450](https://github.com/anthony-spruyt/spruyt-labs/issues/4450)) ([b0f5c13](https://github.com/anthony-spruyt/spruyt-labs/commit/b0f5c13358d53ad3f034592790e03e49fcd0f0e6))
* **deps:** update container image gcr.io/distroless/static to aafe993 ([#4336](https://github.com/anthony-spruyt/spruyt-labs/issues/4336)) ([dba752a](https://github.com/anthony-spruyt/spruyt-labs/commit/dba752a09172fa2839c22e4c55ff52e1e165efff))
* **deps:** update container image golang to v1.27.4 ([#4356](https://github.com/anthony-spruyt/spruyt-labs/issues/4356)) ([6437b1a](https://github.com/anthony-spruyt/spruyt-labs/commit/6437b1a31f9220abcbf07f20e0d429699167c7f0))
* **deps:** update container image golang to v1.27.5 ([#4650](https://github.com/anthony-spruyt/spruyt-labs/issues/4650)) ([89ec652](https://github.com/anthony-spruyt/spruyt-labs/commit/89ec652d4ef94ba3daebc219e5a89704155cf175))
* **deps:** update module golang.org/x/crypto to v0.59.0 [security] ([#4304](https://github.com/anthony-spruyt/spruyt-labs/issues/4304)) ([cdc9a49](https://github.com/anthony-spruyt/spruyt-labs/commit/cdc9a492917bbed07463c96d053c069fbb301aa3))
* **deps:** update module golang.org/x/net to v0.64.0 [security] ([#4611](https://github.com/anthony-spruyt/spruyt-labs/issues/4611)) ([85878e8](https://github.com/anthony-spruyt/spruyt-labs/commit/85878e8bc414b46d659a298086f3f559d739dc22))

## [1.1.33](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.32...shutdown-orchestrator/v1.1.33) (2026-11-13)


### Dependencies

* **deps:** update container image gcr.io/distroless/static to 25ac8f0 ([#4222](https://github.com/anthony-spruyt/spruyt-labs/issues/4222)) ([65ac89e](https://github.com/anthony-spruyt/spruyt-labs/commit/65ac89e9f280aba72ae4fb94c3d1f8a81034d6c2))

## [1.1.32](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.31...shutdown-orchestrator/v1.1.32) (2026-11-03)


### Bug Fixes

* **deps:** update talos group to v1.14.5 ([#3780](https://github.com/anthony-spruyt/spruyt-labs/issues/3780)) ([d3cb4c3](https://github.com/anthony-spruyt/spruyt-labs/commit/d3cb4c3996efd673412f716aa7db3e077b676c35))

## [1.1.31](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.30...shutdown-orchestrator/v1.1.31) (2026-11-03)


### Bug Fixes

* **shutdown-orchestrator:** uncordon workers at startup before preflight ([14930e2](https://github.com/anthony-spruyt/spruyt-labs/commit/14930e2e71e9679d03922f8456c38f053bb40572)), closes [#4085](https://github.com/anthony-spruyt/spruyt-labs/issues/4085)
* **shutdown-orchestrator:** uncordon workers first and wait for OSDs in recovery ([04e1c2c](https://github.com/anthony-spruyt/spruyt-labs/commit/04e1c2c3e579537244448d7a4518c672b544ec7c)), closes [#4085](https://github.com/anthony-spruyt/spruyt-labs/issues/4085)

## [1.1.30](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.29...shutdown-orchestrator/v1.1.30) (2026-11-02)


### Bug Fixes

* **shutdown-orchestrator:** keep Kyverno up and retry refused deletes in drain ([66cb9a9](https://github.com/anthony-spruyt/spruyt-labs/commit/66cb9a9122b242867dfe0cc2106c55875fe960ea)), closes [#4076](https://github.com/anthony-spruyt/spruyt-labs/issues/4076)
* **shutdown-orchestrator:** wait for deleted pods to unmount and on failed lists ([2cb9078](https://github.com/anthony-spruyt/spruyt-labs/commit/2cb90780516af75ada75db9b8aec0989c9fbec95)), closes [#4076](https://github.com/anthony-spruyt/spruyt-labs/issues/4076)


### Dependencies

* **deps:** update container image gcr.io/distroless/static to 18f4cc2 ([#4052](https://github.com/anthony-spruyt/spruyt-labs/issues/4052)) ([d521d66](https://github.com/anthony-spruyt/spruyt-labs/commit/d521d6608236d88079c334910b04068006fa8f0c))

## [1.1.29](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.28...shutdown-orchestrator/v1.1.29) (2026-10-28)


### Dependencies

* **deps:** update module golang.org/x/net to v0.62.0 [security] ([#3988](https://github.com/anthony-spruyt/spruyt-labs/issues/3988)) ([7be3452](https://github.com/anthony-spruyt/spruyt-labs/commit/7be34523ff416292cec4b7cef0c7056339fbd188))

## [1.1.28](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.27...shutdown-orchestrator/v1.1.28) (2026-10-24)


### Dependencies

* **deps:** update container image golang to v1.27.3 ([#3808](https://github.com/anthony-spruyt/spruyt-labs/issues/3808)) ([24fe4f6](https://github.com/anthony-spruyt/spruyt-labs/commit/24fe4f63dc135d3b016dbc39be819259b78231e1))

## [1.1.27](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.26...shutdown-orchestrator/v1.1.27) (2026-10-22)


### Dependencies

* **deps:** update container image gcr.io/distroless/static to nonroot ([#3677](https://github.com/anthony-spruyt/spruyt-labs/issues/3677)) ([11cd83a](https://github.com/anthony-spruyt/spruyt-labs/commit/11cd83a9d65be2c0e50185c9b3fb2bde74349f3a))
* **deps:** update container image gcr.io/distroless/static to nonroot ([#3711](https://github.com/anthony-spruyt/spruyt-labs/issues/3711)) ([b3e0356](https://github.com/anthony-spruyt/spruyt-labs/commit/b3e0356807e2523272246964e43d151078466eb2))
* **deps:** update container image golang to v1.27.2 ([#3701](https://github.com/anthony-spruyt/spruyt-labs/issues/3701)) ([ef78a59](https://github.com/anthony-spruyt/spruyt-labs/commit/ef78a59244343dfa2197cb51cfc4c42849a1e737))

## [1.1.26](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.25...shutdown-orchestrator/v1.1.26) (2026-10-15)


### Bug Fixes

* **deps:** update talos group to v1.14.2 ([#3390](https://github.com/anthony-spruyt/spruyt-labs/issues/3390)) ([688147a](https://github.com/anthony-spruyt/spruyt-labs/commit/688147af6821929f0aae341c175eb69e72c9a1df))


### Dependencies

* **deps:** update module golang.org/x/net to v0.60.0 [security] ([#3502](https://github.com/anthony-spruyt/spruyt-labs/issues/3502)) ([0e10270](https://github.com/anthony-spruyt/spruyt-labs/commit/0e10270252324955c2335b09dbabb265b4ecadcc))


### Continuous Integration

* **image:** block shutdown-orchestrator image job egress to an allowlist ([#3570](https://github.com/anthony-spruyt/spruyt-labs/issues/3570)) ([03347e7](https://github.com/anthony-spruyt/spruyt-labs/commit/03347e7e41ea11268cdb4319c35aad73aaaa6f43))

## [1.1.25](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.24...shutdown-orchestrator/v1.1.25) (2026-10-07)


### Dependencies

* **deps:** update module golang.org/x/crypto to v0.56.0 [security] ([#3405](https://github.com/anthony-spruyt/spruyt-labs/issues/3405)) ([f3a6fcc](https://github.com/anthony-spruyt/spruyt-labs/commit/f3a6fcca765905195ab511425cc870535b8a3332))

## [1.1.24](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.23...shutdown-orchestrator/v1.1.24) (2026-09-27)


### Bug Fixes

* **deps:** update talos group to v1.14.1 ([#3052](https://github.com/anthony-spruyt/spruyt-labs/issues/3052)) ([66d1acc](https://github.com/anthony-spruyt/spruyt-labs/commit/66d1acc3a83f100af5d3239048193b239c3e8d76))

## [1.1.23](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.22...shutdown-orchestrator/v1.1.23) (2026-09-19)


### Dependencies

* **deps:** update container image golang to v1.27.1 ([#2971](https://github.com/anthony-spruyt/spruyt-labs/issues/2971)) ([5108a49](https://github.com/anthony-spruyt/spruyt-labs/commit/5108a493abd7a9c30c0d8a47aae5cda2c3da016f))

## [1.1.22](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.21...shutdown-orchestrator/v1.1.22) (2026-09-19)


### Dependencies

* **deps:** update container image golang to v1.27.0 ([#2960](https://github.com/anthony-spruyt/spruyt-labs/issues/2960)) ([cae92e5](https://github.com/anthony-spruyt/spruyt-labs/commit/cae92e51fed30ecdf77c68b62b467bca379a956e))
* **deps:** update go module directive to v1.27.1 ([#2957](https://github.com/anthony-spruyt/spruyt-labs/issues/2957)) ([fd8ba20](https://github.com/anthony-spruyt/spruyt-labs/commit/fd8ba208beed651e6c866344804021e8a6136265))

## [1.1.21](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.20...shutdown-orchestrator/v1.1.21) (2026-09-14)


### Dependencies

* **deps:** update container image gcr.io/distroless/static to nonroot ([#2837](https://github.com/anthony-spruyt/spruyt-labs/issues/2837)) ([b4688fd](https://github.com/anthony-spruyt/spruyt-labs/commit/b4688fd27fc16239ae63a5c84f3f839eacbad1a4))

## [1.1.20](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.19...shutdown-orchestrator/v1.1.20) (2026-09-08)


### Dependencies

* **deps:** update container image golang to v1.26.8 ([#2807](https://github.com/anthony-spruyt/spruyt-labs/issues/2807)) ([ee757ce](https://github.com/anthony-spruyt/spruyt-labs/commit/ee757ced515583ba4a6496121a433b9840706daf))
* **deps:** update go module directive to v1.26.8 ([#2749](https://github.com/anthony-spruyt/spruyt-labs/issues/2749)) ([69d23ba](https://github.com/anthony-spruyt/spruyt-labs/commit/69d23bac88dc7155414b200380407635be47c980))

## [1.1.19](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.18...shutdown-orchestrator/v1.1.19) (2026-09-04)


### Bug Fixes

* **shutdown-orchestrator:** use client.WithNode for single-node calls ([d62b1cc](https://github.com/anthony-spruyt/spruyt-labs/commit/d62b1cc9c3eacc98710e20c40f48d5eeb2525b96)), closes [#2768](https://github.com/anthony-spruyt/spruyt-labs/issues/2768)

## [1.1.18](https://github.com/anthony-spruyt/spruyt-labs/compare/shutdown-orchestrator/v1.1.17...shutdown-orchestrator/v1.1.18) (2026-09-04)


### Bug Fixes

* **deps:** update talos group to v1.14.0 ([#2763](https://github.com/anthony-spruyt/spruyt-labs/issues/2763)) ([c4b3d85](https://github.com/anthony-spruyt/spruyt-labs/commit/c4b3d85d8d08542b6f08cb441ce97e6d1d4dde3c))
