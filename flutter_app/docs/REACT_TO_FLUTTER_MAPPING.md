# React → Flutter mapping

| React | Flutter |
|---|---|
| `src/styles/tokens.css` | `lib/core/theme/tokens.dart` (MqColors, MqShadows, MqRadii) |
| CSS `clamp(a, Xvw, b)` | `vw(context, X, a, b)` in `lib/core/utils/responsive.dart` |
| `src/components/mq.tsx` (Logo, Screen, BackButton, TopNav, Hl, Strokes, PrimaryButton, Stepper, RegHeader) | `lib/shared/widgets/mq.dart` |
| `AppNav.tsx` (BottomNav, SubPage) | `lib/shared/widgets/app_nav.dart` |
| `additional-shared.tsx` | `lib/shared/widgets/additional_shared.dart` |
| `MaatramState.tsx` | `lib/core/state/maatram_state.dart` (ChangeNotifier) |
| `sessionStorage` keys `maatram-role`, `maatram-dashboard-entered`, `maatram-blast-*` | `lib/core/state/session_store.dart` |
| `src/data/*.ts` | `assets/data/*.json` + `lib/core/data/*.dart` (loader + ported functions) |
| `routes/index.tsx` Splash | `features/onboarding/splash_screen.dart` (video_player) |
| `routes/welcome.tsx` | `features/onboarding/welcome_screen.dart` |
| `routes/login.tsx` | `features/onboarding/login_screen.dart` (image_picker for gallery) |
| `routes/verification.tsx` | `features/onboarding/verification_screen.dart` |
| `routes/verified.tsx` | `features/onboarding/verified_screen.dart` |
| `routes/register.*.tsx` | `features/registration/*.dart` |
| `routes/dashboard.tsx` + DashboardEntrance + DashboardBlastPopup | `features/dashboard/*` |
| `opportunity-screens.tsx` + `fair-turn.tsx` | `features/opportunities/*` |
| `community-screens.tsx` | `features/community/*` |
| `chat-screen.tsx`, `chat-media-capture.tsx`, `geotag-proof-flow.tsx`, `assigned-students-view.tsx`, `student-verification-detail.tsx` | `features/chat/*` (camera, geolocator, record, audioplayers) |
| `impact-screen.tsx` | `features/impact/*` |
| `profile-screen.tsx` | `features/profile/*` |
| `fund-screens.tsx` | `features/fund/*` |
| `routes/admin.*` + `components/admin/*` | `features/admin/*` |
| `components/admin/volunteers.tsx` + `admin.volunteers.*` + `data/volunteers-mock.ts` | `features/admin/volunteers_ui.dart` (+ session `VolunteerStore`), `features/admin/volunteers_screens.dart`; Excel export `core/services/volunteer_sheet.dart` |
| `components/admin/community/*` | `features/admin/community/*` (one file per component, shared `adc_ui.dart`); state `core/state/admin_community_state.dart` |
| `lib/report-pdf.ts`, `lib/guide-pdf.ts` (jsPDF) | `core/services/pdf_service.dart` (`pdf` + `printing`) |
| `lib/export-volunteers.ts` (exceljs) | `core/services/excel_service.dart` (`excel`) |
| lucide-react | lucide_icons_flutter |
| TanStack Router | go_router |

| `lib/report-pdf.ts` | `core/services/report_pdf.dart` (low-level `PdfGraphics`, same coordinates, 8 pages) |
| `lib/export-volunteers.ts` (ExcelJS) | `core/services/volunteer_sheet.dart` (raw SpreadsheetML via `archive`; same seed-42 rows) |
| `routes/admin.pulse.*` | `features/admin/admin_pulse.dart` |
| `routes/admin.opportunities.*` | `features/admin/admin_wizard.dart`, `admin_published.dart` |
| `routes/admin.reports.tsx` | `features/admin/admin_reports.dart` |
| Web Audio squelch (`playWalkieSquelch`) | `WalkieSquelch` in `features/admin/community/adc_ui.dart` (synthesised WAV via audioplayers) |
