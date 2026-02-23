#!/bin/bash

# logger -t welder Starting

read Request
logger -t welder "Processing: $Request"
if [[ "$Request" =~ ^GET ]]; then
  req=$( echo "$Request" | awk '{print $2}' )
  host=${req:10}
  logger -t welder "Setting $host to Local Boot"

  # Try to put host in local boot mode
  /usr/local/sbin/welder -il $host > /dev/null

  echo "HTTP/1.1 200 OK"
  echo "Content-type: text/html"
  echo "Content-Length: 3"
  echo ""
  echo "OK"
  exit 0
fi

echo "HTTP/1.1 400 OK"
echo "Content-type: text/html"
echo "Content-Length: 4"
echo ""
echo "BAD"
