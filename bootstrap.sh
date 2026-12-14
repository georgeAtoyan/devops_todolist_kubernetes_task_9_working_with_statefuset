#!/bin/bash

set -e
kind create cluster --config cluster.yml
kubectl apply -f .infrastructure/ 