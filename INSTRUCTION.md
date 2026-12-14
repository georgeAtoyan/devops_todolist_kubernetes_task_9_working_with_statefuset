# Validation Instructions

This document describes how to verify that the TodoApp and MySQL are running correctly, that the application can connect to the MySQL database, and that ConfigMap and Secret resources are configured correctly.

## 1. Verify that the application is running

Check the Deployment:

```bash
kubectl get deployment todoapp -n todoapp
```

Expected result:

- `READY` should show the desired number of replicas available.
- `AVAILABLE` should match the desired number of replicas.

Check the Pods:

```bash
kubectl get pods -n todoapp
```

Expected result:

- TodoApp Pods should have status `Running`.
- The `READY` column should show `1/1` for each application Pod.
- MySQL Pods should have status `Running` and be Ready.

Check the application logs:

```bash
kubectl logs deployment/todoapp -n todoapp
```

To verify that the application responds to HTTP requests, forward the application port:

```bash
kubectl port-forward service/todoapp -n todoapp 8080:80
```

In another terminal, execute:

```bash
curl -i http://localhost:8080/api/health
```

Expected result: HTTP 200 OK.

## 2. Verify that MySQL is running

Check the StatefulSet:

```bash
kubectl get statefulset mysql -n todoapp
```

Expected result:

- `READY` should match the desired number of MySQL replicas.
- The StatefulSet should have successfully created its Pods.

Check the MySQL Pods:

```bash
kubectl get pods -l app=mysql -n todoapp
```

Expected result:

- MySQL Pods should have status `Running`.
- The `READY` column should show `1/1` for each MySQL Pod.

Check the MySQL logs:

```bash
kubectl logs mysql-0 -n todoapp
```

Expected result: MySQL should complete initialization and report that it is ready for connections.

Verify that the MySQL Service exists:

```bash
kubectl get service mysql -n todoapp
```

The Service should be headless (`CLUSTER-IP` should show `None`).

## 3. Verify MySQL Secret configuration

Check that the MySQL Secret exists:

```bash
kubectl get secret mysql-secrets -n todoapp
```

Inspect its keys without displaying their values:

```bash
kubectl describe secret mysql-secrets -n todoapp
```

Expected keys:

- `MYSQL_ROOT_PASSWORD`
- `MYSQL_USER`
- `MYSQL_PASSWORD`

Verify that the MySQL Pod references the Secret:

```bash
kubectl describe pod mysql-0 -n todoapp
```

Inspect the environment variable references in the output. The MySQL container should obtain its credentials from `mysql-secrets`.

## 4. Verify the application Secret configuration

Check that the application Secret exists:

```bash
kubectl get secret app-secret -n todoapp
```

Inspect its keys without displaying their values:

```bash
kubectl describe secret app-secret -n todoapp
```

Expected keys:

- `SECRET_KEY`
- `NAME`
- `USER`
- `PASSWORD`
- `HOST`

Verify that the TodoApp Deployment references the Secret:

```bash
kubectl describe deployment todoapp -n todoapp
```

Expected result:

- The application container should reference the expected Secret keys through environment variables.
- The database connection variables should be configured from `app-secret`.

Verify that the environment variables are present without displaying their values:

```bash
kubectl exec deployment/todoapp -n todoapp -- sh -c '
for variable in SECRET_KEY NAME USER PASSWORD HOST; do
    if printenv "$variable" >/dev/null; then
        echo "OK: $variable is configured"
    else
        echo "ERROR: $variable is missing"
        exit 1
    fi
done
'
```

Expected result:

```text
OK: SECRET_KEY is configured
OK: NAME is configured
OK: USER is configured
OK: PASSWORD is configured
OK: HOST is configured
```

## 5. Verify MySQL DNS resolution

The application should connect to the MySQL StatefulSet Pod `mysql-0` through its stable DNS name.

For a StatefulSet named `mysql`, using a headless Service named `mysql` in the `todoapp` namespace, the expected hostname is:

```text
mysql-0.mysql.todoapp.svc.cluster.local
```

Run a DNS lookup from the application Pod:

```bash
kubectl exec deployment/todoapp -n todoapp -- getent hosts mysql-0.mysql.todoapp.svc.cluster.local
```

If `getent` is unavailable in the application image, use a temporary BusyBox Pod:

```bash
kubectl run dns-test -n todoapp --image=busybox:1.36 --restart=Never --rm -it -- nslookup mysql-0.mysql.todoapp.svc.cluster.local
```

Expected result: The hostname should resolve to the IP address of the `mysql-0` Pod.

## 6. Verify application-to-MySQL connectivity

First, verify that MySQL is accepting connections:

```bash
kubectl exec mysql-0 -n todoapp -- mysqladmin ping -h 127.0.0.1 -u root -p
```

Enter the MySQL root password when prompted.

Expected result:

```text
mysqld is alive
```

Next, verify that the application can communicate with the database through its configured connection settings.

Check the TodoApp logs:

```bash
kubectl logs deployment/todoapp -n todoapp
```

Expected result:

- No database connection errors should appear.
- The application should initialize successfully.
- Database-related operations should complete without connection failures.

If the application provides an endpoint that checks database connectivity, test it as well.

## 7. Verify persistent storage

Check the PersistentVolumeClaims:

```bash
kubectl get pvc -n todoapp
```

Expected result:

- MySQL PVCs should have status `Bound`.
- The application PVC should have status `Bound`, if required by the Deployment.

Inspect the MySQL Pod volumes:

```bash
kubectl describe pod mysql-0 -n todoapp
```

Expected result:

- The MySQL data directory `/var/lib/mysql` should be backed by a PersistentVolumeClaim.
- The PVC should be mounted successfully.

## 8. Verify ConfigMap data is mounted as files

Check that the ConfigMap exists:

```bash
kubectl get configmap app-config -n todoapp
```

Inspect its contents:

```bash
kubectl describe configmap app-config -n todoapp
```

Inspect the mounted files:

```bash
kubectl exec deployment/todoapp -n todoapp -- ls -la /app/configs
```

Expected result:

- Files corresponding to the ConfigMap keys should be present inside `/app/configs`.
- Each ConfigMap key should be represented as a separate file.

The `app-config` ConfigMap contains the `PYTHONUNBUFFERED` key.

Verify that the file exists and contains the expected value:

```bash
kubectl exec deployment/todoapp -n todoapp -- sh -c '
if [ -f /app/configs/PYTHONUNBUFFERED ]; then
    echo "OK: PYTHONUNBUFFERED file exists"
else
    echo "ERROR: PYTHONUNBUFFERED file is missing"
    exit 1
fi

if [ "$(cat /app/configs/PYTHONUNBUFFERED)" = "1" ]; then
    echo "OK: PYTHONUNBUFFERED contains the expected value"
else
    echo "ERROR: PYTHONUNBUFFERED contains an unexpected value"
    exit 1
fi
'
```

Expected result:

```text
OK: PYTHONUNBUFFERED file exists
OK: PYTHONUNBUFFERED contains the expected value
```

Verify that the ConfigMap volume is mounted read-only:

```bash
kubectl exec deployment/todoapp -n todoapp -- sh -c 'touch /app/configs/test-file'
```

Expected result: The operation should fail because the ConfigMap volume is read-only.

## 9. Verify Secret data is mounted as files

Inspect the mounted Secret files:

```bash
kubectl exec deployment/todoapp -n todoapp -- ls -la /app/secrets
```

Expected result:

- Files corresponding to the Secret keys should be present inside `/app/secrets`.
- Each Secret key should be represented as a separate file.

Verify that the expected Secret file exists:

```bash
kubectl exec deployment/todoapp -n todoapp -- test -f /app/secrets/SECRET_KEY && echo "Secret file exists"
```

Verify that the Secret volume is mounted read-only:

```bash
kubectl exec deployment/todoapp -n todoapp -- sh -c 'touch /app/secrets/test-file'
```

Expected result: The operation should fail because the Secret volume is read-only.

**Security note:** Avoid printing Secret values in terminal output or screenshots. Base64 encoding does not encrypt Kubernetes Secret data. Do not commit real credentials or Django secret keys to a public repository.
