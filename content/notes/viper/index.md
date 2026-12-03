---
title: Go, Cobra and Viper
date: 2026-12-03
description: Structuring Config for CLIs in Go. 
lastmod: 2026-12-03T19:11:56Z
draft: false
tags: [go, viper, cobra, charm.land, fang]
---

## Getting Started

Cobra and Viper are two Go modules that are commonly used together to build CLIs. Cobra handles commands, flags and help text. Viper reads configuration from a file, environment variables and flags, and merges them into one set of values.

Fang, from Charm, wraps a Cobra root command and gives it styled help, styled errors and a `--version` flag. It does not change how commands or flags are defined. It just adds a little style and personally I find it easier to read.

This note uses a small example CLI called `mytool`. It has three settings:

| Setting | Flag | Environment variable | Default |
| --- | --- | --- | --- |
| `server` | `--server`, `-s` | `MYTOOL_SERVER` | `http://localhost:8080` |
| `token` | `--token` | `MYTOOL_TOKEN` | empty |
| `timeout` | `--timeout` | `MYTOOL_TIMEOUT` | `30s` |

A `--config` flag (or `MYTOOL_CONFIG`) points at a config file. Without it, the tool looks for `~/.mytool.yaml`.

When a setting is given in more than one place, the order of precedence is:

1. Flag
2. Environment variable
3. Config file
4. Default

## Project Layout

```
mytool
├── go.mod
├── main.go
├── cmd
│   └── root.go
└── internal
    └── config
        └── config.go
```

All of the Viper code lives in `internal/config`. The `cmd` package only defines flags and calls `config.Load`. Commands read settings from a typed struct and do not call Viper directly.

Create the module and add the dependencies:

```sh
go mod init example.com/mytool
go get github.com/spf13/cobra github.com/spf13/viper github.com/spf13/pflag charm.land/fang/v2
```

## The Config Package

```go
package config

import (
	"errors"
	"fmt"
	"os"
	"strings"
	"time"

	"github.com/spf13/pflag"
	"github.com/spf13/viper"
)

type Config struct {
	File string `mapstructure:"-"`

	Server  string        `mapstructure:"server"`
	Token   string        `mapstructure:"token"`
	Timeout time.Duration `mapstructure:"timeout"`
}

func Load(flags *pflag.FlagSet) (*Config, error) {
	v := viper.New()

	v.SetDefault("server", "http://localhost:8080")
	v.SetDefault("token", "")
	v.SetDefault("timeout", "30s")

	v.SetEnvPrefix("MYTOOL")
	v.SetEnvKeyReplacer(strings.NewReplacer("-", "_", ".", "_"))
	v.AutomaticEnv()

	flags.VisitAll(func(f *pflag.Flag) {
		key := strings.ReplaceAll(f.Name, "-", "_")
		_ = v.BindPFlag(key, f)
	})

	if path := v.GetString("config"); path != "" {
		v.SetConfigFile(path)
	} else {
		home, err := os.UserHomeDir()
		if err != nil {
			return nil, fmt.Errorf("finding home directory: %w", err)
		}
		v.AddConfigPath(home)
		v.SetConfigName(".mytool")
		v.SetConfigType("yaml")
	}

	if err := v.ReadInConfig(); err != nil {
		var notFound viper.ConfigFileNotFoundError
		if !errors.As(err, &notFound) {
			return nil, fmt.Errorf("reading config: %w", err)
		}
	}

	var cfg Config
	if err := v.Unmarshal(&cfg); err != nil {
		return nil, fmt.Errorf("decoding config: %w", err)
	}
	cfg.File = v.ConfigFileUsed()

	return &cfg, nil
}
```

What each part does:

- `viper.New()` creates a local instance instead of using Viper's package-level global. Nothing else in the program can change it, and tests can call `Load` more than once without state leaking between runs.
- `SetDefault` is the only place defaults are set. The flags below are declared with empty or zero defaults so there is one source of truth.
- `SetEnvPrefix` and `AutomaticEnv` map each key to an environment variable, so `server` is read from `MYTOOL_SERVER`. The key replacer turns `-` and `.` into `_`. A flag named `--log-level` would map to `MYTOOL_LOG_LEVEL`.
- `VisitAll` binds every flag on the command to a Viper key. Flag names use dashes and config keys use underscores, so the dashes are replaced. New flags are picked up without another `BindPFlag` call.
- `--config` is bound like any other flag, so `v.GetString("config")` also picks up `MYTOOL_CONFIG`.
- A missing `~/.mytool.yaml` is not an error. The tool runs on defaults and environment variables. A missing file passed with `--config` is an error, because Viper returns an `os` error in that case rather than `ConfigFileNotFoundError`. That is the behavior I want: if a file is asked for by name, it should exist.
- `Unmarshal` decodes into the struct using the `mapstructure` tags. Viper's default decode hooks convert strings such as `45s` into `time.Duration`.
- `File` is tagged `mapstructure:"-"` so it is never read from config. It records which file was loaded, which helps when debugging.

## The Root Command

```go
package cmd

import (
	"context"
	"fmt"
	"os"

	"charm.land/fang/v2"
	"github.com/spf13/cobra"

	"example.com/mytool/internal/config"
)

var cfg *config.Config

var rootCmd = &cobra.Command{
	Use:   "mytool",
	Short: "Example CLI showing Cobra and Viper config loading",
	PersistentPreRunE: func(cmd *cobra.Command, args []string) error {
		c, err := config.Load(cmd.Flags())
		if err != nil {
			return err
		}
		cfg = c
		return nil
	},
	Run: func(cmd *cobra.Command, args []string) {
		fmt.Printf("config file: %s\n", cfg.File)
		fmt.Printf("server:      %s\n", cfg.Server)
		fmt.Printf("token set:   %t\n", cfg.Token != "")
		fmt.Printf("timeout:     %s\n", cfg.Timeout)
	},
}

func Execute() {
	if err := fang.Execute(context.Background(), rootCmd, fang.WithVersion("0.1.0")); err != nil {
		os.Exit(1)
	}
}

func init() {
	rootCmd.PersistentFlags().String("config", "", "config file to use [MYTOOL_CONFIG]")
	rootCmd.PersistentFlags().StringP("server", "s", "", "server URL [MYTOOL_SERVER]")
	rootCmd.PersistentFlags().String("token", "", "API token [MYTOOL_TOKEN]")
	rootCmd.PersistentFlags().Duration("timeout", 0, "request timeout, e.g. 10s or 2m [MYTOOL_TIMEOUT]")
}
```

`PersistentPreRunE` runs before the root command and before every subcommand, so config is loaded once per run and is ready before any command code executes. `cmd.Flags()` is passed in rather than `rootCmd.PersistentFlags()` because, by the time the hook runs, Cobra has merged the inherited persistent flags into the running command's flag set. Any local flags on a subcommand get bound too.

The flags are persistent so every subcommand accepts them. The environment variable is listed in each help string because users read `--help` and nothing else shows it.

`fang.Execute` replaces `rootCmd.Execute()`. Fang prints the error itself, so `Execute` only needs to set the exit code.

`main.go` only calls `Execute`:

```go
package main

import "example.com/mytool/cmd"

func main() {
	cmd.Execute()
}
```

## Config File

`~/.mytool.yaml`:

```yaml
server: https://api.example.com
token: abc123
timeout: 45s
```

The keys match the `mapstructure` tags, not the Go field names.

## Checking Precedence

Build the tool and run it with different inputs:

```powershell
go build -o mytool.exe .

# Defaults only
.\mytool.exe

# Config file
.\mytool.exe --config cfg.yaml

# Environment variable overrides the file
$env:MYTOOL_SERVER = 'https://env.example.com'
.\mytool.exe --config cfg.yaml

# Flags override the environment variable
.\mytool.exe --config cfg.yaml -s https://flag.example.com --timeout 5s
```

Output:

```
config file:
server:      http://localhost:8080
token set:   false
timeout:     30s

config file: cfg.yaml
server:      https://api.example.com
token set:   true
timeout:     45s

config file: cfg.yaml
server:      https://env.example.com
token set:   true
timeout:     45s

config file: cfg.yaml
server:      https://flag.example.com
token set:   true
timeout:     5s
```

Passing a file that does not exist fails:

```
.\mytool.exe --config nope.yaml

   ERROR

  Reading config: open nope.yaml: The system cannot find the file specified.
```

## Adding a Setting

To add a setting, for example `log-level`:

1. Add the field to `Config` with a `mapstructure:"log_level"` tag.
2. Add `v.SetDefault("log_level", "info")` in `Load`.
3. Add the flag in `init`: `rootCmd.PersistentFlags().String("log-level", "", "log level [MYTOOL_LOG_LEVEL]")`.

No binding code changes. `VisitAll` binds the new flag, and `AutomaticEnv` reads `MYTOOL_LOG_LEVEL`.

## Things to Watch For

- A flag only overrides the other sources if it was set on the command line. An unset flag falls through to the environment, the file and then the default. This is why flag defaults can stay empty.
- If a subcommand defines its own `PersistentPreRunE`, Cobra runs that one instead of the root's, and config is not loaded. Either call the root hook from the subcommand or set `cobra.EnableTraverseRunHooks = true`.
- `Unmarshal` only fills keys Viper already knows about from a default, a flag or the config file. An environment variable for a key with none of those is ignored. Setting a default for every key avoids settings that work from a file but not from the environment.
- Keep secrets such as `token` out of the default values and out of any config file that is committed to a repository. Read them from the environment or a file that stays on the machine.
