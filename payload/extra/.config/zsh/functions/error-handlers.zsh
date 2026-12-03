function command_not_found_handler {
    local command_name="$1"
    printf 'zsh: command not found: %s\n' "$command_name" >&2
    if command -v paru >/dev/null 2>&1; then
        printf 'Search packages with: paru -Ss %q\n' "$command_name" >&2
    fi
    return 127
}

function no_such_file_or_directory_handler {
    local red='\e[1;31m' reset='\e[0m'
    printf "${red}zsh: no such file or directory: %s${reset}\n" "$1" >&2
    return 127
}
