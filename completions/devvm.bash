_devvm() {
  local cur prev commands
  COMPREPLY=()
  cur="${COMP_WORDS[COMP_CWORD]}"
  prev="${COMP_WORDS[COMP_CWORD-1]}"

  local stacks="mysql postgres redis minio nginx adminer renderer grafana prometheus loki tempo promtail cadvisor obs"
  local components="node go rust java languages mysql postgres redis php python nginx docker minio adminer obs exporters tools renderer --check --force --no-backup"
  commands="init upgrade versions backup start stop restart reset destroy logs ssh run exec open status debug db creds app ports verify version help"

  case "$prev" in
    devvm)
      COMPREPLY=($(compgen -W "$commands" -- "$cur"))
      ;;
    start|stop|restart|reset|logs)
      COMPREPLY=($(compgen -W "$stacks" -- "$cur"))
      ;;
    upgrade)
      COMPREPLY=($(compgen -W "$components" -- "$cur"))
      ;;
    backup)
      COMPREPLY=($(compgen -W "all mysql postgres redis --to" -- "$cur"))
      ;;
    debug)
      COMPREPLY=($(compgen -W "python node php go java" -- "$cur"))
      ;;
    db)
      COMPREPLY=($(compgen -W "mysql psql redis minio" -- "$cur"))
      ;;
    open)
      COMPREPLY=($(compgen -W "grafana adminer prometheus loki tempo minio" -- "$cur"))
      ;;
    creds)
      COMPREPLY=($(compgen -W "list show set reset" -- "$cur"))
      ;;
    app)
      COMPREPLY=($(compgen -W "add remove list create start stop restart logs" -- "$cur"))
      ;;
  esac
}
complete -F _devvm devvm
