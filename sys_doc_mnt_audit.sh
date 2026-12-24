docker ps -a --format '{{.Names}}' | while read -r c; do
  #non_mnt=$(docker inspect -f '{{range .Mounts}}{{.Type}}:{{.Source}}->{{.Destination}}{{"\n"}}{{end}}' "$c" | grep -v '^[^:]*:/mnt/' | grep -v '^$' | tr '\n' ' ')
  non_mnt=$(docker inspect -f '{{range .Mounts}}{{.Type}}:{{.Source}}->{{.Destination}}{{"\n"}}{{end}}' "$c" | tr '\n' ' ')
  if [ -n "$non_mnt" ]; then
    echo "$c => $non_mnt"
  fi
done

