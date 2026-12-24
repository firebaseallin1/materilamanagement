# Material Management System

One repository for the Flutter app and its Node.js API.

| Folder | Contents | Deployed to |
|---|---|---|
| `frontend/` | Flutter app (Android and web) | GitHub Pages, by `.github/workflows/deploy.yml` |
| `backend/` | Express and MongoDB API | Render, with Root Directory set to `backend` |
| `docs/` | Setup guides and notes | - |

Paths in `docs/` such as `lib/...` are relative to `frontend/`.

## Run the frontend

```bash
cd frontend
flutter pub get
flutter run
```

The API address is `baseUrl` in `frontend/lib/services/api_service.dart`.

## Run the backend

Create `backend/.env` with `PORT`, `MONGODB_URI`, `JWT_SECRET`, `JWT_EXPIRE` and `NODE_ENV`. Never commit this file.

```bash
cd backend
npm install
npm run dev
```

## Build for release

```bash
cd frontend
flutter build apk
flutter build web --release --base-href /materilamanagement/
```

## Deployment

Pushing to `main` deploys what changed: changes in `frontend/` rebuild the GitHub Pages site, and changes in `backend/` redeploy the Render service.
