# Solution — Classic Ingress with ingress-nginx

## Root cause / approach

An `Ingress` object does not route anything by itself: it needs an Ingress controller and an `IngressClass`. `setup.sh` installs ingress-nginx (controller v1.13.3) when missing; the class it creates is named `nginx`. Services must select the Deployment Pods to get endpoints, and the Ingress references Services by name and port.

## Steps

```bash
kubectl create namespace exercise-19

kubectl create deployment web-app -n exercise-19 --image=nginx:1.28 --replicas=2
kubectl create deployment api-app -n exercise-19 --image=nginx:1.28 --replicas=2

kubectl expose deployment web-app -n exercise-19 \
  --name=web-service --port=80 --target-port=80
kubectl expose deployment api-app -n exercise-19 \
  --name=api-service --port=8080 --target-port=80

kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: app-ingress
  namespace: exercise-19
spec:
  ingressClassName: nginx
  rules:
  - http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web-service
            port:
              number: 80
      - path: /api
        pathType: Prefix
        backend:
          service:
            name: api-service
            port:
              number: 8080
EOF

kubectl rollout status deployment/web-app -n exercise-19 --timeout=120s
kubectl rollout status deployment/api-app -n exercise-19 --timeout=120s
kubectl get ingress app-ingress -n exercise-19
kubectl get ingressclass
```

## Verification

```bash
bash validate.sh
```

## Notes

- `setup.sh` needs Internet to install ingress-nginx when missing. The `ADDRESS` field appears only once the controller is ready; the validator does not require it.
- Confirm the installed class is `nginx` with `kubectl get ingressclass`.
