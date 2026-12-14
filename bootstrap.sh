#!/bin/bash

set -e
kubectl create cluster --config cluster.yml
kubectl apply -f .infrastructure/ 