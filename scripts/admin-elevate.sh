#!/bin/bash

# Check if an argument (username) was provided
if [ -z "$1" ]; then
    echo "Usage: $0 <username>"
    exit 1
fi

admin=$1

# Add the user to the sudo and docker groups
sudo usermod -aG sudo "$admin"
sudo usermod -aG docker "$admin"
sudo usermod -aG homelab "$admin"

echo "User '$admin' has been successfully added to sudo, docker, and homelab groups."
echo "Note: The user needs to log out and log back in for changes to take effect."

