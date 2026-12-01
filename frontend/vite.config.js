import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';

// El resultado se escribe directo en la carpeta estatica de Spring Boot,
// con nombres fijos (venta.js / venta.css) para que la plantilla Thymeleaf los encuentre.
export default defineConfig({
  plugins: [react()],
  build: {
    outDir: '../src/main/resources/static/venta',
    emptyOutDir: true,
    cssCodeSplit: false,
    rollupOptions: {
      input: 'src/main.jsx',
      output: {
        entryFileNames: 'venta.js',
        chunkFileNames: 'venta-[name].js',
        assetFileNames: (info) => (info.name && info.name.endsWith('.css') ? 'venta.css' : 'assets/[name][extname]')
      }
    }
  },
  // Para "npm run dev": las llamadas /api van a Spring Boot
  server: { proxy: { '/api': 'http://localhost:8080' } }
});
