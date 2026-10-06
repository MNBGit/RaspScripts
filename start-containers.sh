#!/bin/bash

# Array of directories containing docker-compose files
directories=(
    "/home/mal/DockerApps/LLM"
    "/home/mal/DockerApps/openedAI"
    "/home/mal/DockerApps/Nextcloud"
)

# Function to check if containers are healthy/running
check_container_status() {
    local dir=$1
    cd "$dir"
    
    # Get all container IDs from this compose file
    containers=$(docker compose ps -q)
    
    for container in $containers; do
        while true; do
            # Get container status
            status=$(docker inspect --format='{{.State.Status}}' "$container")
            health=$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}none{{end}}' "$container")
            name=$(docker inspect --format='{{.Name}}' "$container" | sed 's/\///')
            
            if [ "$status" = "running" ]; then
                if [ "$health" = "healthy" ] || [ "$health" = "none" ]; then
                    echo "✅ Container $name is running${health:+ and $health}"
                    break
                elif [ "$health" = "starting" ]; then
                    echo "⏳ Container $name is starting... (health check in progress)"
                    sleep 5
                else
                    echo "⚠️ Container $name is running but health status is: $health"
                    break
                fi
            elif [ "$status" = "exited" ]; then
                echo "❌ Container $name has exited"
                break
            else
                echo "⏳ Container $name is $status"
                sleep 5
            fi
        done
    done
}

# Start containers and monitor status
for dir in "${directories[@]}"; do
    echo "📁 Starting docker compose in $dir"
    cd "$dir"
    
    # Start the containers
    docker compose up -d
    
    # Check initial status
    echo "🔍 Checking container status..."
    check_container_status "$dir"
    
    echo "----------------------------------------"
done

# Final check of all containers
echo "🔎 Performing final status check of all containers..."
for dir in "${directories[@]}"; do
    check_container_status "$dir"
done

echo "✨ Startup process completed"
