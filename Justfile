set shell := ["bash", "-cu"]

image := "devbox"
container := "devbox-run"

# Build the Docker image
build:
    docker build --platform linux/arm64 -t {{image}} .

# Launch the container in the background (SSH + Mosh)
run:
    docker run --platform linux/arm64 \
      -p 2222:22 \
      -p 60000-61000:60000-61000/udp \
      --name {{container}} \
      -d {{image}}

# Build image, launch container, run smoke tests for all languages
@test:
    ./test.sh

# Stop and remove the running container
stop:
    -docker stop {{container}}
    -docker rm {{container}}

# Tag and push to Docker Hub (requires `docker login`)
publish: build
    docker tag {{image}} oldmankris/{{image}}
    docker push oldmankris/{{image}}

# Remove image and container
clean: stop
    -docker rmi {{image}}
    -docker rmi oldmankris/{{image}}
