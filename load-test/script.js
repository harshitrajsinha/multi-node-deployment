import http from 'k6/http';
import { check, sleep } from 'k6';
import { textSummary } from 'https://jslib.k6.io/k6-summary/0.0.2/index.js';

export const options = {
  vus: 20,
  duration: '3m',

  thresholds: {
    http_req_duration: [
      'p(90)<200',
      'p(95)<600',
      'p(99)<800',
    ],
    http_req_failed: ['rate<0.01'],
  },
};

export default function () {
  const page = Math.floor(Math.random() * 50) + 1;
  const limit = Math.floor(Math.random() * 10) + 1;

  const url = `http://localhost:8000/posts?page=${page}&limit=${limit}`;
  const res = http.get(url);

  check(res, {
    'status is 200': (r) => r.status === 200,
  });

  sleep(1);
}

export function handleSummary(data) {
  return {
    stdout: textSummary(data, {
      indent: ' ',
      enableColors: true,
    }),

    // ensure the directory and file exists in same location where the script is running
    'results/summary.json': JSON.stringify(data, null, 2),
  };
}


// ensure the directory and file exists before running following command, in same location where the script is running
// k6 run --out json=results/metrics.json script.js