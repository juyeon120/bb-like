import { defineConfig } from 'vite';

// 포트를 고정해야 브라우저에 저장된 대국이 그대로 이어진다
export default defineConfig({ server: { port: 5199 }, preview: { port: 5199 } });
