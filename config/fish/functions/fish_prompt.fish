function fish_prompt
    # Guardar el estado antes de ejecutar cualquier otro comando.
    set -l previous_status $status
    set -l user $USER
    if test -z "$user"
        set user (id -un)
    end
    # Fish ya expone $hostname; no dependemos de inetutils/hostname en Arch.
    set -l host ''
    if set -q hostname
        set host $hostname
    end
    if test -z "$host"
        set host (uname -n 2>/dev/null)
    end
    set host (string replace -r -- '\..*' '' "$host")
    if test -z "$host"
        set host unknown
    end
    set -l path (prompt_pwd)

    printf '%s' (set_color 8b7cf6)
    printf '  %s@%s' $user $host
    printf '%s' (set_color 39c6d6)
    printf '  '
    printf '%s' (set_color d8dce8)
    printf '%s' $path
    printf '\n'

    if test $previous_status -ne 0
        printf '%s' (set_color f07178)
        printf '  ! estado %s' $previous_status
        printf '\n'
    end

    printf '%s' (set_color 8b7cf6)
    printf '  ❯ '
    printf '%s' (set_color normal)
    return 0
end
