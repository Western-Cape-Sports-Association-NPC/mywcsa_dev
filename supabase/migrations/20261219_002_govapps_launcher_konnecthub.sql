-- Add KonnectHub to the approved GovApps metadata catalogue.
-- This is discoverability only: staff still need an active govapps_staff_app_grants row,
-- and the KonnectHub route must enforce its own server-side permissions.
INSERT INTO public.govapps_launcher_apps
  (slug, title, description, href, category, icon, status, featured, is_active, sort_order)
VALUES
  ('konnecthub', 'MyWCSA KonnectHub',
   'WCSA staff communications, coordination and operational collaboration.',
   '/konnecthub', 'Services', 'layers', 'available', true, true, 11)
ON CONFLICT (slug) DO UPDATE SET
  title = EXCLUDED.title,
  description = EXCLUDED.description,
  href = EXCLUDED.href,
  category = EXCLUDED.category,
  icon = EXCLUDED.icon,
  status = EXCLUDED.status,
  featured = EXCLUDED.featured,
  is_active = true,
  sort_order = EXCLUDED.sort_order,
  updated_at = now();
