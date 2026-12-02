# Changelog
All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](http://keepachangelog.com/en/1.0.0/)
and this project adheres to [Semantic Versioning](http://semver.org/spec/v2.0.0.html).

## [2.0.0] - 2026-12-02

Changed
* Configure VLANs through `vlans_<parent>` instead of `cloned_interfaces`

Fixed
* Fix VLANs on lagg interfaces receiving no traffic after boot

## [1.1.0] - 2026-11-20

Added
* Add support to configure FreeBSD networking

Fixed
* Fix reporting existing variables as missing on every run
* Fix require relative paths

## 1.0.0 - 2026-11-18
Initial release.

[Unreleased]: https://github.com/fraenki/puppet-fbsd/compare/v2.0.0...HEAD
[2.0.0]: https://github.com/fraenki/puppet-fbsd/compare/v1.1.0...v2.0.0
[1.1.0]: https://github.com/fraenki/puppet-fbsd/compare/v1.0.0...v1.1.0
[#1]: https://github.com/fraenki/puppet-fbsd/pull/1
