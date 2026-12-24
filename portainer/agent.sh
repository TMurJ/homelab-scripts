docker run -d \
  -p 9001:9001 \
  --name portainer_agent \
  --restart=always \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v /mnt/data/docker/vol:/var/lib/docker/volumes \
  portainer/agent:2.19.1
