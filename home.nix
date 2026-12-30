{ config, pkgs, lib, osConfig, system, inputs, ... }:

let
	dotfiles = "${config.home.homeDirectory}/home-manager/Config";
	create_symlink = path: config.lib.file.mkOutOfStoreSymlink path;
	configs = {
		i3 = "i3";
		i3status = "i3status";
		nvim = "nvim";
		tmux = "tmux";
		picom = "picom";
		alacritty = "alacritty";
		"libinput-gestures.conf" = "libinput-gestures.conf";
		wallust = "wallust";
	};

	myDmenu = pkgs.dmenu.overrideAttrs (old: {
		patches = (old.patches or []) ++ [
			./patches/dmenu/dmenu-center-20250407-b1e217b.diff
			./patches/dmenu/dmenu-xresources-4.9.diff
			];
		});

	# Guard flameshot against stale remote/FUSE savePath values (e.g. ~/Devices/*)
	# that can block statx() in uninterruptible D-state or trigger config errors.
	flameshotWrapper = pkgs.writeShellScriptBin "flameshot" ''
		cfg="''${XDG_CONFIG_HOME:-$HOME/.config}/flameshot/flameshot.ini"
		fallback="$HOME/Pictures/Screenshots"
		${pkgs.coreutils}/bin/mkdir -p "$fallback"

		if [ -f "$cfg" ]; then
			save_path="$(${pkgs.gnused}/bin/sed -n 's/^savePath=//p' "$cfg" | ${pkgs.coreutils}/bin/head -n 1)"
			if [ -n "$save_path" ]; then
				case "$save_path" in
					"$HOME/Devices"|"$HOME/Devices"/*|/run/media/*|/mnt/*|/media/*)
						${pkgs.gnused}/bin/sed -i "s|^savePath=.*|savePath=$fallback|" "$cfg"
						;;
					*)
						if [ ! -d "$save_path" ] || [ ! -w "$save_path" ]; then
							${pkgs.gnused}/bin/sed -i "s|^savePath=.*|savePath=$fallback|" "$cfg"
						fi
						;;
				esac
			fi
		fi

		exec ${pkgs.flameshot}/bin/flameshot "$@"
	'';

	myFlameshot = pkgs.symlinkJoin {
		name = "flameshot-wrapped";
		paths = [ flameshotWrapper pkgs.flameshot ];
		postBuild = ''
			if [ -e "$out/share/dbus-1/services/org.flameshot.Flameshot.service" ]; then
				rm -rf "$out/share/dbus-1"
				mkdir -p "$out/share/dbus-1/services"
				${pkgs.gnused}/bin/sed "s|${pkgs.flameshot}/bin/flameshot|$out/bin/flameshot|g" \
					"${pkgs.flameshot}/share/dbus-1/services/org.flameshot.Flameshot.service" \
					> "$out/share/dbus-1/services/org.flameshot.Flameshot.service"
			fi
		'';
	};
in

{

	imports = [
			./modules/theme.nix
		];
	home.username = "clemente";
	home.homeDirectory = "/home/clemente";
	programs.git = {
		enable = true;
		settings = {
			user = {
				name = "Clemente Wacquez";
				email = "clemente.wacquez@uc.cl";
			};
		init.defaultBranch = "main";
		};
	};
	home.stateVersion = "26.05";
	#programs.steam.enable = true;

	xdg.configFile = builtins.mapAttrs
		(name: subpath: {
			source = create_symlink "${dotfiles}/${subpath}";
			recursive = true;
			}) configs;

	home.packages = with pkgs; [
		lazygit
		tree-sitter

		# linuxKernel.packages.linux_7_0.virtualboxGuestAdditions # Remove if not in a virtual machine

		inputs.zen-browser.packages."${system}".default

		# Wallpaper:
		wallust
		imagemagick # color grabbing backend
		feh

		myDmenu

		# Screenshots
		myFlameshot
		
		# Games, emulation
		steam
		wineWow64Packages.stable
		openmw

		# Personal management
		remind
		hledger
		hledger-ui

		# Flexing
		fastfetch
		htop
		cmatrix

		# Pdf's, latex
		zathura
		texpresso
		texliveFull

	];
  	#services.picom.enable = true;

	programs.bash = {
		enable = true;
		shellAliases = {
			C="$HOME/Scripts/calendar.sh";
			H="$HOME/Scripts/hledger.sh";
			agy="$HOME/.local/bin/agy";
			};
		profileExtra = lib.optionalString (osConfig.networking.hostName == "desktop") ''
			# Auto-exec startx on tty1
			if [ -z "$DISPLAY" ] && { [ "$(tty)" = "/dev/tty1" ] || [ "$XDG_VTNR" = "1" ]; }; then
				exec startx
			fi
		'';
	};
	home.sessionVariables = {
		EDITOR 	    = "nvim";
		LEDGER_FILE = "$HOME/Cuentas/.hledger.journal";
		#PATH = builtins.getEnv "PATH" + "${config.home.homeDirectory}/.local/share/nvim/mason";
	};

	
	# Theme setup

	home.file.".Xresources".text = ''
	#include "/home/clemente/.cache/wallust/Xresources"
	'';

	home.file.".xinitrc".text = ''
#!/usr/bin/env bash
systemctl --user import-environment DISPLAY XAUTHORITY
dbus-update-activation-environment --systemd DISPLAY XAUTHORITY

setxkbmap latam
xrdb -merge ~/.Xresources

xset s off
xset -dpms
xset s noblank

exec i3
	'';
}
