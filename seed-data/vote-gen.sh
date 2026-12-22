#!/bin/bash
# Load test for the voting app. Uses only curl. No ab needed.

NAMESPACE="voting-app"
SERVICE="vote"          # change to your vote Service name (example vote-svc)
SVC_PORT="5000"         # the port in your vote Service
LOCAL_PORT="8080"
URL="http://localhost:$LOCAL_PORT/"
PARALLEL=10             # how many votes at the same time

# 1. start port-forward in background
kubectl port-forward -n "$NAMESPACE" "svc/$SERVICE" "$LOCAL_PORT:$SVC_PORT" >/dev/null 2>&1 &
PF_PID=$!

# 2. stop port-forward when the script ends
trap 'kill $PF_PID 2>/dev/null' EXIT

# 3. wait until the vote page answers
for i in $(seq 1 15); do
  curl -s -o /dev/null "$URL" && break
  sleep 1
done

# 4. function to send votes
send_votes() {
  # $1 = vote option (a or b), $2 = how many
  seq 1 "$2" | xargs -P "$PARALLEL" -I{} \
    curl -s -o /dev/null -X POST -d "vote=$1" "$URL"
}

# 5. send 3000 votes (2000 for a and 1000 for b)
echo "Sending 1000 votes for a..."
send_votes a 1000
echo "Sending 1000 votes for b..."
send_votes b 1000
echo "Sending 1000 votes for a..."
send_votes a 1000

echo "Done. Check the result page."
