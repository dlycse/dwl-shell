function fish_right_prompt
    set -l branch
    if type -q git
        if test -d .git
            set branch (git branch --show-current 2>/dev/null)
        end
    end

    if test -n "$branch"
        printf '%s' (set_color 39c6d6)
        printf '  %s  ' (string replace -a '/' '/' $branch)
    else
        printf '%s' (set_color 6c7086)
        printf '  %s  ' (date +%H:%M)
    end
    printf '%s' (set_color normal)
end
