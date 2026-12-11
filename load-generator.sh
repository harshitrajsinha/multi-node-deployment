#!/bin/bash

set -ueo pipefail

exec &> >(tee -a /tmp/logfile.log)

export DEBIAN_FRONTEND=noninteractive
export HOME=/root

# Install dependencies
sudo apt-get update -y

# Create k6 test script
cat << 'EOF' > $HOME/test.js
import http from 'k6/http';
import { check, sleep } from 'k6';
import { textSummary } from 'https://jslib.k6.io/k6-summary/0.0.2/index.js';

const BASE_URL = 'http://localhost:8080';
//const BASE_URL = 'http://100.59.107.205:80';

const usernames = [
  'alice_smith',
  'bob_jones',
  'charlie_brown',
  'diana_prince',
  'ethan_hunt',
  'fiona_gallagher',
  'george_martin',
  'hannah_montana',
  'ian_malcolm',
  'julia_childs',
];

// Meaningful one-line post templates
const postTemplates = [
  'Today I learned something new about software development.',
  'Consistency and patience are essential for achieving long-term goals.',
  'Exploring new technologies helps me become a better engineer.',
  'Small improvements every day lead to significant progress.',
  'Debugging complex problems is a great way to improve problem-solving skills.',
  'Reading technical documentation saves time in the long run.',
  'Building practical projects is the best way to strengthen programming skills.',
  'Good software design makes applications easier to maintain.',
  'Learning from mistakes is an important part of personal growth.',
  'Writing clean code makes collaboration much easier.',
  'Performance testing helps identify application bottlenecks.',
  'A well-designed API improves the developer experience.',
  'Automation reduces repetitive work and improves productivity.',
  'Continuous learning is important in the technology industry.',
  'Breaking large problems into smaller tasks makes them easier to solve.',
];

export const options = {
  
  vus: 40,
  duration: '8m',

  summaryTrendStats: [
    'avg',
    'min',
    'med',
    'max',
    'p(90)',
    'p(95)',
    'p(99)',
  ],

  thresholds: {
    http_req_duration: [
      'p(90)<200',
      'p(95)<600',
      'p(99)<800',
    ],
    http_req_failed: ['rate<0.01'],
  },
};

//////////////////////////////////////////
// FOR GET
/////////////////////////////////////////

function testGet () {
  const page = Math.floor(Math.random() * 50) + 1;
  const limit = Math.floor(Math.random() * 10) + 1;

  const url = `${BASE_URL}/posts?page=${page}&limit=${limit}`;
  const res = http.get(url);

  check(res, {
    'status is 200': (r) => r.status === 200,
  });

  sleep(1);
}


//////////////////////////////////////////
// FOR POST
/////////////////////////////////////////

function randomItem(items) {
  return items[Math.floor(Math.random() * items.length)];
}

function testPost () {

  // 1. Select a random username
  const username = randomItem(usernames);

  // 2. Login
  const loginPayload = JSON.stringify({
    username: username,
    password: username,
  });

  const loginRes = http.post(
    `${BASE_URL}/auth/login`,
    loginPayload,
    {
      headers: {
        'Content-Type': 'application/json',
      },
      tags: {
        name: 'POST /auth/login',
      },
    }
  );

  const loginSuccess = check(loginRes, {
    'login status is 200': (r) => r.status === 200,
  });

  if (!loginSuccess) {
    console.error(`Login failed for ${username}: ${loginRes.status}`);
    sleep(1);
    return;
  }

  // 3. Extract JWT token
  const token = loginRes.json('access_token');

  if (!token) {
    console.error(`JWT token missing for ${username}`);
    sleep(1);
    return;
  }

  // 4. Generate meaningful post content
  const content = randomItem(postTemplates);

  const postPayload = JSON.stringify({
    content: content,
  });

  // 5. Create post using JWT authentication
  const postRes = http.post(
    `${BASE_URL}/posts`,
    postPayload,
    {
      headers: {
        'Content-Type': 'application/json',
        'Authorization': `Bearer ${token}`,
      },
      tags: {
        name: 'POST /posts',
      },
    }
  );

  check(postRes, {
    'post creation status is 200 or 201': (r) =>
      r.status === 200 || r.status === 201,
  });

  sleep(1);
}


//////////////////////////////////////////

/////////////////////////////////////////

export default function () {
  testGet()
}

export function handleSummary(data) {
  return {
    stdout: textSummary(data, {
      indent: ' ',
      enableColors: true,
    }),

    // ensure the directory exists beforehand in same location where the script is running
    'results/summary.json': JSON.stringify(data, null, 2),
  };
}


// ensure the directory exists before running following command, in same location where the script is running
// k6 run --out json=results/metrics.json test.js
EOF

# Create results directory
mkdir -p $HOME/results/

curl -fsSL https://dl.k6.io/key.gpg | sudo gpg --dearmor -o /usr/share/keyrings/k6-archive-keyring.gpg
echo "deb [signed-by=/usr/share/keyrings/k6-archive-keyring.gpg] https://dl.k6.io/deb stable main" | sudo tee /etc/apt/sources.list.d/k6.list
sudo apt-get update -y
sudo apt-get install -y k6