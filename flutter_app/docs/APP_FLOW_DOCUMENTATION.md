# App flow

```
/ (splash video, tap or end or 10.5 s)
└─ /welcome
   ├─ ☰ shortcut ──────────────────────────────► /dashboard (entrance and blast suppressed)
   ├─ Maatram Student / Alumni ─► /login (QR) ─► /verification (finds the student, emails the code) ─► /otp ─► /verified ─► /dashboard
   │                               └─ ☰ shortcut ► /dashboard
   ├─ Admin ─► /admin
   └─ Other Volunteer ─► /register/basic ─► /register/volunteer ─► /register/submitted ─► /welcome
```

## Volunteer app (bottom nav: Home · Explore(Opportunities) · Community · Impact · Profile)
- `/dashboard`: The first entry after /verified plays the entrance video, then the PULSE blast popup. Cards link to `/opportunities`, `/opportunities/$id`, `/impact` and `/community`. Logout goes to `/welcome`.
- `/opportunities`: Category filters and search. A card leads to `/opportunities/$id`, which offers Register (modal with acknowledgements), Fair Turn waitlist when full, and Guide at `/opportunities/$id/guide`.
- `/community` leads to `/community/$id` and then to `/community/$id/chat`. Chat features: attendance (GPS radius), geotag proof capture, walkie-talkie, Action Centre FAB, funding request (`/fund-request` then `/fund-request/success`), thank-note certificate, assigned students, and student verification detail.
- `/impact`: leaderboard with Weekly, Monthly and All Time periods.
- `/profile`: profile, Trust Ladder, impact, settings and logout.

## Admin (`/admin`, admin bottom nav)
- Dashboard leads to Create opportunity (`new`, then `guide`, then `review`, then `published`, then PULSE targeting), PULSE (`/admin/pulse`, then `targeting`, then `success`), Reports, Volunteers (list with `?tab`, review at `/review/$id` with approve, profile at `/$id`), Manage (`/admin/manage/$section`), and Communities (`/admin/communities`, then `/admin/community/$id`).

Back navigation follows the explicit `to` targets in the React `BackButton`; otherwise it uses history pop.
