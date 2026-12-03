// Fase 7: prueba de carga contra /api (más de 3 minutos de carga sostenida)
// Uso: k6 run -e BASE_URL=http://<ALB-DNS> load-test/k6-api.js
import http from 'k6/http';
import { check, sleep } from 'k6';

const BASE = __ENV.BASE_URL || 'http://localhost:8080';

export const options = {
  stages: [
    { duration: '30s', target: 50 },   // subida
    { duration: '3m', target: 50 },    // carga sostenida (>= 3 min)
    { duration: '30s', target: 0 },    // bajada
  ],
  thresholds: {
    http_req_failed: ['rate<0.01'],
    http_req_duration: ['p(95)<800'],
  },
};

export default function () {
  // 90 % lecturas, 10 % escrituras
  if (Math.random() < 0.9) {
    const r = http.get(`${BASE}/api/products`);
    check(r, { 'GET 200': (res) => res.status === 200 });
  } else {
    const r = http.post(`${BASE}/api/products`,
      JSON.stringify({ name: `k6-${__VU}-${__ITER}`, price: 9.9, stock: 1 }),
      { headers: { 'Content-Type': 'application/json' } });
    check(r, { 'POST 201': (res) => res.status === 201 });
  }
  sleep(0.1);
}
