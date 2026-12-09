# Login shells: /etc/profile resets PATH, so put ~/bin (static binaries) first again.
case ":$PATH:" in *":$HOME/bin:"*) ;; *) PATH="$HOME/bin:$PATH" ;; esac
export PATH
