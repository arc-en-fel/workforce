-- Step 1: Create test auth users
INSERT INTO auth.users (id, email, email_confirmed_at, encrypted_password, raw_app_meta_data, created_at, updated_at)
VALUES 
  ('11111111-1111-1111-1111-111111111111'::uuid, 'admin@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW()),
  ('22222222-2222-2222-2222-222222222222'::uuid, 'manager@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW()),
  ('33333333-3333-3333-3333-333333333333'::uuid, 'employee@test.local', NOW(), crypt('password123', gen_salt('bf')), '{"provider":"email"}', NOW(), NOW())
ON CONFLICT (email) DO NOTHING;

SELECT 'Auth users created' as step;
