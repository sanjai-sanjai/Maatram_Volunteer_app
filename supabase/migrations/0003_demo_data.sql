-- Maatram Volunteer Quest · demo activity. Optional: run after 0001 and 0002,
-- and after you have made yourself an admin.
--
-- Fills the app with a year of believable activity for presentations: past
-- events with attendance, proofs, hours, funds and feedback, one event that is
-- live today, upcoming events, team chats and alerts.
--
-- * All of it is fictional. The demo accounts use @demo.example addresses, which
--   cannot receive mail, and have no password, so nobody can sign in with them.
-- * Run it again on the day of the demo: the old demo rows are replaced and every
--   date moves to today. Anything you did inside a demo event is replaced too.
-- * Remove all of it with:  select private.remove_demo_data();

create table if not exists private.demo_log (kind text not null, id text not null, primary key (kind, id));
alter table private.demo_log enable row level security;
revoke all on private.demo_log from public, anon, authenticated;

create or replace function private.remove_demo_data() returns text
language plpgsql set search_path = '' as $$
begin
  delete from public.messages where id in (select l.id::bigint from private.demo_log l where l.kind = 'message');
  delete from public.notifications where id in (select l.id::bigint from private.demo_log l where l.kind = 'notification');
  delete from public.notifications n using private.demo_log l where l.kind = 'event' and n.link ~ ('/' || l.id || '(/|$)');
  delete from public.credit_ledger where event_id in (select l.id from private.demo_log l where l.kind = 'event');
  delete from public.events where id in (select l.id from private.demo_log l where l.kind = 'event');
  delete from auth.users where id in (select l.id::uuid from private.demo_log l where l.kind = 'user');
  update public.students set email_id = null where email_id like '%@demo.example';
  delete from private.demo_log;
  return 'Demo data removed';
end $$;
revoke all on function private.remove_demo_data() from public, anon, authenticated;

do $demo$
declare
  boss uuid;            -- your admin account: reviews, posts and replies are in its name
  star uuid;            -- the student on the card (MT4507), once they have signed in
  today date := (now() at time zone 'Asia/Kolkata')::date;
  r record; x record; u uuid; i int; mid bigint; nid bigint; k float8; m timestamptz; la float8; lo float8; st text;
begin
  select id into boss from public.profiles where role = 'admin' order by created_at limit 1;
  if boss is null then
    raise exception 'Make yourself an admin first (see README.md), then run this file again.';
  end if;
  perform private.remove_demo_data();
  select id into star from public.profiles where student_id = 'MT4507' and role = 'volunteer';

  -- ------------------------------------------------------------- people
  create temp table demo_p (n int primary key, uid uuid, sid text) on commit drop;
  i := 0;
  for r in
    select s.maatram_id, s.name from public.students s
    where s.maatram_id between 'MQ-2026-00101' and 'MQ-2026-00400' and s.hours > 0 and s.email_id is null
      and s.member_type in ('Student', 'Alumni Volunteer', 'Mentor')
      and not exists (select 1 from public.profiles p where p.student_id = s.maatram_id)
    order by (s.location in ('Chennai', 'Coimbatore')) desc, s.maatram_id limit 44
  loop
    i := i + 1; u := gen_random_uuid();
    insert into private.demo_log values ('user', u::text);
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
        created_at, updated_at, confirmation_token, recovery_token, email_change, email_change_token_new)
      values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated',
        lower(replace(r.maatram_id, '-', '.')) || '@demo.example', '', now(),
        '{"provider": "email", "providers": ["email"]}', '{}', now(), now(), '', '', '', '');
    update public.students set email_id = lower(replace(r.maatram_id, '-', '.')) || '@demo.example' where maatram_id = r.maatram_id;
    update public.profiles set student_id = r.maatram_id, full_name = r.name, verification = 'approved', reviewed_at = now(),
        created_at = case when i <= 6 then now() - i * interval '1 day' else now() - (300 - i * 5) * interval '1 day' end
      where id = u;
    insert into demo_p values (i, u, r.maatram_id);
  end loop;

  -- Volunteers from outside the roster: three verified, two waiting for review.
  for r in select * from (values
      (45, 'Anand Raj', 'Working Professional', 'Chennai', 'approved', 'I want to help first-generation students prepare for interviews.', 60),
      (46, 'Fathima Begum', 'Working Professional', 'Coimbatore', 'approved', 'Weekends are free and I enjoy teaching.', 45),
      (47, 'Joseph Samuel', 'Student', 'Madurai', 'approved', 'My seniors volunteer here and I would like to join them.', 20),
      (48, 'Kavin Prasad', 'Working Professional', 'Chennai', 'pending', 'I can take mock interviews on Saturdays.', 1),
      (49, 'Nithya Sekar', 'Student', 'Salem', 'pending', 'I would like to support school visits near Salem.', 2)
    ) v(n, name, work, city, verification, why, days)
  loop
    u := gen_random_uuid();
    insert into private.demo_log values ('user', u::text);
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data,
        created_at, updated_at, confirmation_token, recovery_token, email_change, email_change_token_new)
      values ('00000000-0000-0000-0000-000000000000', u, 'authenticated', 'authenticated',
        lower(replace(r.name, ' ', '.')) || '@demo.example', '', now(), '{"provider": "email", "providers": ["email"]}',
        jsonb_build_object('full_name', r.name, 'working_status', r.work, 'location', r.city, 'availability', 'Weekends', 'motivation', r.why),
        now(), now(), '', '', '', '');
    update public.profiles set verification = r.verification, created_at = now() - r.days * interval '1 day',
        reviewed_at = case when r.verification = 'approved' then now() - (r.days - 1) * interval '1 day' end,
        reviewed_by = case when r.verification = 'approved' then boss end
      where id = u;
    if r.verification = 'approved' then insert into demo_p values (r.n, u, null); end if;
  end loop;

  -- ------------------------------------------------------------- events
  -- day: from today. people: registrations. mine: whether MT4507 took part.
  create temp table demo_e (id text primary key, name text, category text, description text, location text, lat float8, lng float8,
    day int, t1 time, t2 time, capacity int, people int, mine boolean, image text, logo text, team text) on commit drop;
  insert into demo_e values
    ('demo-avadi-school', 'Career Talk at Avadi Govt School', 'School Visits', 'Told Class 12 students about courses, scholarships and how to apply to Maatram.', 'Avadi, Chennai, Tamil Nadu', 13.1147, 80.1018, -327, '09:30', '12:30', 25, 14, false, 'school', 'school-visits.jpg', 'Avadi School Team'),
    ('demo-mock-jan', 'Mock Interview Day', 'Mock Interviews', 'Practice interviews and feedback for final-year students.', 'Guindy, Chennai, Tamil Nadu', 13.0067, 80.2206, -296, '10:00', '13:00', 20, 12, false, 'interview', 'mock-interviews.jpg', 'Mock Interview Day Team'),
    ('demo-lake', 'Lake Clean-up at Singanallur', 'Environment', 'Cleared plastic from the lake bund and sorted it for recycling.', 'Singanallur Lake, Coimbatore, Tamil Nadu', 10.9905, 77.0215, -265, '07:00', '10:00', 30, 20, false, 'cleanup', 'sangamam.jpeg', 'Lake Clean-up Team'),
    ('demo-helpdesk', 'Admissions Help Desk', 'Admissions Support', 'Helped families fill in application forms and check documents.', 'Egmore, Chennai, Tamil Nadu', 13.0732, 80.2609, -235, '10:00', '15:00', 25, 18, false, 'school', 'admissions.jpeg', 'Admissions Help Desk Team'),
    ('demo-verify-jun', 'Home Verification Drive', 'Physical Verification', 'Visited applicants at home to confirm their details.', 'Madurai South, Madurai, Tamil Nadu', 9.9145, 78.1218, -204, '09:00', '15:00', 25, 21, false, 'verification-team', 'bgv.jpeg', 'Madurai Verification Team'),
    ('demo-school-jun', 'School Visit at Perur', 'School Visits', 'Introduced the Maatram scholarship to Class 12 students.', 'Perur, Coimbatore, Tamil Nadu', 10.9750, 76.9150, -173, '09:30', '12:30', 25, 19, true, 'school', 'school-visits.jpg', 'Perur School Team'),
    ('demo-panel-jul', 'Admission Panel Round 1', 'Admission Panel Interviews', 'Interviewed shortlisted applicants with Maatram mentors.', 'T. Nagar, Chennai, Tamil Nadu', 13.0418, 80.2341, -142, '10:00', '16:00', 18, 15, false, 'interview', 'panel-interviews.jpeg', 'Panel Round 1 Team'),
    ('demo-mock-aug', 'Mock Interviews at PSG Tech', 'Mock Interviews', 'One-to-one practice interviews before campus placements.', 'Peelamedu, Coimbatore, Tamil Nadu', 11.0247, 77.0028, -112, '10:00', '13:00', 22, 20, true, 'interview', 'mock-interviews.jpg', 'PSG Mock Interview Team'),
    ('demo-trees', 'Tree Plantation at Vellore', 'Environment', 'Planted 120 native saplings along the school boundary.', 'Katpadi, Vellore, Tamil Nadu', 12.9692, 79.1452, -81, '08:00', '11:00', 35, 27, false, 'planting-clean', 'sangamam.jpeg', 'Vellore Plantation Team'),
    ('demo-beach', 'Beach Clean-up at Marina', 'Environment', 'Collected 85 bags of waste before sunrise visitors arrived.', 'Marina Beach, Chennai, Tamil Nadu', 13.0500, 80.2824, -53, '06:00', '09:00', 40, 31, true, 'cleanup', 'sangamam.jpeg', 'Marina Clean-up Team'),
    ('demo-verify-nov', 'Home Verification – Coimbatore', 'Physical Verification', 'Visited 34 applicant families across the district.', 'Sulur, Coimbatore, Tamil Nadu', 11.0240, 77.1250, -24, '09:00', '14:00', 25, 23, true, 'verification-team', 'bgv.jpeg', 'Coimbatore Verification Team'),
    ('demo-tutoring', 'Class 10 Tutoring Camp', 'School Visits', 'Maths and English practice for Class 10 students.', 'Tambaram, Chennai, Tamil Nadu', 12.9249, 80.1275, -12, '09:30', '12:30', 30, 24, false, 'school', 'school-visits.jpg', 'Tutoring Camp Team'),
    ('demo-mock-dec', 'Mock Interview Marathon', 'Mock Interviews', 'Practice interviews for 40 students, with written feedback for each.', 'Gandhipuram, Coimbatore, Tamil Nadu', 11.0183, 76.9725, -4, '10:00', '13:00', 25, 22, true, 'interview', 'mock-interviews.jpg', 'Interview Marathon Team'),
    ('demo-live', 'Scholarship Awareness Day', 'School Visits', 'Meeting students and parents to explain how Maatram supports higher education.', 'RS Puram, Coimbatore, Tamil Nadu', 11.0081, 76.9487, 0, null, null, 30, 24, true, 'school', 'school-visits.jpg', 'Awareness Day Team'),
    ('demo-admissions', 'Admissions Document Check', 'Admissions Support', 'Help new applicants scan, label and upload their documents.', 'Egmore, Chennai, Tamil Nadu', 13.0732, 80.2609, 4, '10:00', '14:00', 20, 13, false, 'school', 'admissions.jpeg', 'Document Check Team'),
    ('demo-panel', 'Admission Panel Round 2', 'Admission Panel Interviews', 'Sit with Maatram mentors and interview shortlisted applicants.', 'Peelamedu, Coimbatore, Tamil Nadu', 11.0247, 77.0028, 6, '10:00', '16:00', 8, 11, false, 'interview', 'panel-interviews.jpeg', 'Panel Round 2 Team'),
    ('demo-library', 'School Library Setup', 'School Visits', 'Sort, label and shelve 600 donated books for a government school.', 'Ukkadam, Coimbatore, Tamil Nadu', 10.9880, 76.9610, 21, '09:00', '13:00', 30, 9, false, 'school', 'school-visits.jpg', 'Library Setup Team');

  insert into private.demo_log select 'event', id from demo_e;
  insert into public.events (id, name, category, description, location, lat, lng, starts_at, ends_at, attendance_from, attendance_until,
      capacity, image, tags, proof_rules, trending, settled, created_by, created_at, guide)
    select id, name, category, description, location, lat, lng, a, b, a - interval '1 hour', b, capacity, '/assets/additional/' || image || '.jpg',
      array[lower(split_part(category, ' ', 1))], '{"photos": 1, "text": "Take one clear photo at the venue with the activity visible."}',
      id = 'demo-panel', a <= now(), boss, least(a - interval '14 days', now() - case when day > 5 then interval '3 days' else interval '9 days' end),
      jsonb_build_object('purpose', description,
        'responsibilities', E'Report to the coordinator on arrival.\nComplete the task assigned to you.\nMark attendance and upload one photo as proof.',
        'preparation', E'Carry your Maatram ID card and a water bottle.\nKeep your phone charged.\nArrive 15 minutes early.',
        'schedule', jsonb_build_array(jsonb_build_object('time', '15 min before', 'label', 'Reporting & Registration'),
          jsonb_build_object('time', private.ist(a, 'HH24:MI'), 'label', 'Event Briefing'), jsonb_build_object('time', private.ist(b, 'HH24:MI'), 'label', 'Wrap-up')),
        'contactName', 'Maatram Foundation', 'contactRole', 'Event Coordinator', 'phone', '', 'email', '')
    from (select *, case when t1 is null then date_trunc('hour', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' - interval '1 hour' else (today + day + t1) at time zone 'Asia/Kolkata' end as a,
                    case when t2 is null then date_trunc('hour', now() at time zone 'Asia/Kolkata') at time zone 'Asia/Kolkata' + interval '9 hours' else (today + day + t2) at time zone 'Asia/Kolkata' end as b from demo_e) d;
  insert into public.communities (id, event_id, name, tagline, description, category, logo)
    select id, id, team, 'Together for a Better Tomorrow', description, category, '/assets/communities/logo-' || logo from demo_e;

  -- The four starting events: if their dates have passed unused, move them ahead again.
  update public.events e set starts_at = ((today + d.day + d.t1) at time zone 'Asia/Kolkata'), ends_at = ((today + d.day + d.t2) at time zone 'Asia/Kolkata'), settled = false
    from (values ('palm-seeds', 7, time '09:00', time '12:00'), ('physical-verification', 10, time '10:00', time '16:00'),
                 ('campus-cleanup', 14, time '08:00', time '11:00'), ('mock-interviews', 17, time '10:00', time '13:00')) d(id, day, t1, t2)
    where e.id = d.id and e.starts_at < now() + interval '1 day' and not exists (select 1 from public.attendance a where a.event_id = e.id);
  update public.verification_cases c set details = c.details || jsonb_build_object('dateLabel', 'Visit By', 'dateValue', private.ist(e.starts_at, 'FMDD Mon YYYY'))
    from public.events e where e.id = c.event_id and c.status = 'Assigned';

  -- ------------------------------------------------------------- who went where
  for r in select id, people, capacity, day, mine from demo_e
    union all select v.id, v.people, e.capacity, 1, false from (values ('palm-seeds', 31), ('physical-verification', 17), ('campus-cleanup', 22), ('mock-interviews', 9)) v(id, people)
      join public.events e on e.id = v.id and e.starts_at > now() and not e.cancelled
  loop
    i := 0;
    for x in select p.uid from demo_p p order by md5(r.id || p.n) limit r.people loop
      i := i + 1;
      exit when r.id not like 'demo-%' and (select count(*) from public.registrations g where g.event_id = r.id and g.status = 'confirmed') >= r.capacity;
      insert into public.registrations (event_id, user_id, status, updated_at)
        values (r.id, x.uid, case when i > r.capacity then 'waitlisted' else 'confirmed' end, now() - (greatest(-r.day, 0) + 3) * interval '1 day' + i * interval '7 minutes');
    end loop;
    if r.mine and star is not null then
      insert into public.registrations (event_id, user_id, status, updated_at) values (r.id, star, 'confirmed', now() - (greatest(-r.day, 0) + 3) * interval '1 day');
    end if;
  end loop;

  -- Fair Turn: earlier misses that now give priority on the waiting list.
  insert into public.credit_ledger (user_id, event_id, delta, note, at)
    select g.user_id, 'demo-panel-jul', 1, 'Slots filled before your turn', now() - interval '142 days'
    from (select user_id, row_number() over (order by updated_at desc) n from public.registrations where event_id = 'demo-panel' and status = 'waitlisted') g where n = 1;
  if star is not null then
    insert into public.registrations (event_id, user_id, status, updated_at) values
      ('demo-panel-jul', star, 'missed', now() - interval '142 days'), ('demo-trees', star, 'missed', now() - interval '81 days');
    insert into public.credit_ledger (user_id, event_id, delta, note, at) values
      (star, 'demo-panel-jul', 1, 'Slots filled before your turn', now() - interval '142 days'),
      (star, 'demo-trees', 1, 'Slots filled before your turn', now() - interval '81 days');
  end if;

  -- ------------------------------------------------------------- attendance, proofs, feedback
  for r in select e.*, d.image as pic, d.day, row_number() over (partition by e.id order by md5(pr.email || e.id)) as n, g.user_id, pr.email, g.user_id is not distinct from star as me
    from public.events e join demo_e d on d.id = e.id join public.registrations g on g.event_id = e.id and g.status = 'confirmed'
      join public.profiles pr on pr.id = g.user_id
    where e.starts_at <= now() order by e.starts_at, 1
  loop
    -- About one in eight did not come. On the live event, MT4507 still has to check in.
    continue when (r.n % 8 = 0 and not r.me) or (r.id = 'demo-live' and (r.me or r.n % 3 = 0));
    k := ('x' || substr(md5(r.email || r.id), 1, 6))::bit(24)::int / 16777216.0;
    m := least(r.starts_at + (k * 16 - 8) * interval '1 minute', now() - interval '5 minutes');
    la := round((r.lat + (k - 0.5) * 0.0014)::numeric, 5); lo := round((r.lng + (0.5 - k) * 0.0011)::numeric, 5);
    insert into public.attendance (event_id, user_id, marked_at, lat, lng, accuracy_m, distance_m)
      values (r.id, r.user_id, m, la, lo, round((4 + k * 12)::numeric), private.distance_m(r.lat, r.lng, la, lo));

    if r.day = 0 then continue when r.n > 8; end if;          -- live: a few early proofs
    st := case when r.me then 'approved' when r.day = 0 then 'pending' when r.day = -4 and r.n <= 5 then 'pending'
               when r.day in (-4, -24) and r.n = 6 then 'rejected' else 'approved' end;
    insert into public.proofs (event_id, user_id, photos, notes, distance_m, within_radius, status, rejection_reason, submitted_at, reviewed_by, reviewed_at)
      values (r.id, r.user_id, jsonb_build_array(jsonb_build_object('path', '/assets/additional/' || r.pic || '.jpg', 'lat', la, 'lng', lo,
          'accuracy', round((4 + k * 12)::numeric), 'place', split_part(r.location, ', Tamil', 1), 'takenAt', least(m + interval '70 minutes', now() - interval '2 minutes'))),
        (array['Completed the task given to our group.', 'Worked with my team until the wrap-up.', 'Helped at the registration table and then joined the main activity.', ''])[1 + r.n % 4],
        private.distance_m(r.lat, r.lng, la, lo), true, st,
        case when st = 'rejected' then 'The activity is not visible in the photo. Please upload a clearer one.' else '' end,
        least(r.ends_at + k * interval '3 hours', now() - interval '1 minute'), case when st <> 'pending' then boss end,
        case when st <> 'pending' then least(r.ends_at + interval '1 day', now()) end);

    if r.day < 0 and st = 'approved' and r.day <> -4 then       -- thank-you notes: the latest event is left for the demo
      insert into public.thank_notes (event_id, user_id, sent_at) values (r.id, r.user_id, r.ends_at + interval '2 days');
    end if;
    if r.day < 0 and r.n % 3 = 1 and not (r.me and r.day = -4) then
      insert into public.feedback (event_id, user_id, rating, tags, text, created_at)
        values (r.id, r.user_id, (array[5, 4, 5, 5, 3, 4, 5])[1 + (r.n + abs(r.day)) % 7], array[(array['Well organised', 'Good teamwork', 'Learned a lot'])[1 + (r.n / 3) % 3]],
          (array['The briefing was clear and everyone knew what to do.', 'Good experience. More volunteers at the entrance would help.', 'Talking with the students was the best part of my day.',
                 'Well planned. Please share the location a day earlier next time.', 'The wait at the start was long, but the team was friendly.', 'I would happily come again.', 'The coordinators were very supportive.'])[1 + (r.n + abs(r.day)) % 7],
          r.ends_at + interval '5 hours') returning id into mid;
      if r.n % 2 = 1 and r.day < -5 then
        insert into public.feedback_replies (feedback_id, admin_id, text, created_at)
          values (mid, boss, 'Thank you for coming and for the feedback. We will use it when planning the next event.', r.ends_at + interval '1 day');
      end if;
    end if;
  end loop;

  -- ------------------------------------------------------------- expenses (each ticket on the sample bill is ₹61)
  for r in select d.id, d.day, g.user_id, e.ends_at, row_number() over (partition by d.id order by md5(pr.email)) as n
    from demo_e d join public.events e on e.id = d.id join public.attendance g on g.event_id = d.id join public.profiles pr on pr.id = g.user_id where star is null or g.user_id <> star
  loop
    if r.day < -5 and r.n <= 2 then
      i := 6 + (abs(r.day) + r.n * 5) % 15;
      insert into public.fund_requests (event_id, user_id, title, description, amount, category, payment, upi_id, receipts, status, submitted_at, reviewed_by, reviewed_at)
        values (r.id, r.user_id, 'Bus fare for the team', i || ' bus tickets to the venue for our group.', i * 61, 'Travel', 'UPI', 'demo.volunteer@sample',
          array['/assets/additional/tnstc-bus-ticket.jpg'], 'approved', r.ends_at + interval '6 hours', boss, r.ends_at + interval '2 days');
    elsif (r.day = -4 and r.n <= 3) or (r.day = 0 and r.n <= 1) then
      insert into public.fund_requests (event_id, user_id, title, description, amount, category, payment, upi_id, receipts, submitted_at)
        values (r.id, r.user_id, 'Bus fare', case r.n when 1 then 'One bus ticket' else r.n || ' bus tickets' end || ' to the venue.', r.n * 61, 'Travel', 'UPI', 'demo.volunteer@sample',
          array['/assets/additional/tnstc-bus-ticket.jpg'], least(r.ends_at + r.n * interval '2 hours', now() - interval '10 minutes'));
    end if;
  end loop;

  insert into public.issue_reports (event_id, user_id, category, priority, description, created_at)
    select 'demo-live', user_id, 'Materials', 'Normal', 'We are running low on application forms at the second table.', now() - interval '12 minutes'
    from public.attendance where event_id = 'demo-live' order by user_id limit 1;
  insert into public.broadcasts (event_id, tier, matched, delivered, sent_by, sent_at)
    select v.eid, v.tier, count(*), count(a.profile_id), boss, now() - v.d * interval '1 day'
    from (values ('demo-admissions', 1, 3), ('demo-panel', 1, 2), ('demo-library', 2, 1)) v(eid, tier, d), lateral private.audience(v.eid) a
    where a.tier = v.tier group by v.eid, v.tier, v.d;

  -- ------------------------------------------------------------- team chats
  -- who: 0 = the Maatram desk, otherwise the nth registered volunteer.
  for r in select * from (values
      ('palm-seeds', 0, 'announcement', 'Saplings and tools will be ready at the venue. Please bring a cap and a water bottle.', '{"title": "Before you come"}', 2900),
      ('palm-seeds', 1, 'text', 'Looking forward to it! Is there parking near the lake bund?', '{}', 2700),
      ('palm-seeds', 0, 'text', 'Yes, two-wheelers can park beside the main gate.', '{}', 2640),
      ('palm-seeds', 2, 'text', 'Three of us are coming by bus from Tambaram. Anyone else on that route?', '{}', 1500),
      ('palm-seeds', 3, 'text', 'I am. Let us meet at the bus stand at 7:45.', '{}', 1440),
      ('palm-seeds', 0, 'poll', '', '{"question": "Which job would you like?", "multiple": false, "options": [{"id": "o1", "text": "Digging"}, {"id": "o2", "text": "Planting"}, {"id": "o3", "text": "Watering"}]}', 900),
      ('palm-seeds', 4, 'text', 'Voted! I have done this before, so I can help new volunteers too.', '{}', 240),
      ('physical-verification', 0, 'announcement', 'Each volunteer will receive up to five applicants. Keep every family detail private.', '{"title": "How the visits work"}', 2600),
      ('physical-verification', 1, 'text', 'Do we need to carry printed forms?', '{}', 2000),
      ('physical-verification', 0, 'text', 'No. The checklist, photos and location are all in the app.', '{}', 1960),
      ('physical-verification', 2, 'text', 'That is much easier than last year.', '{}', 800),
      ('campus-cleanup', 0, 'announcement', 'Gloves and bags are provided. Wear closed shoes.', '{"title": "What to wear"}', 2200),
      ('campus-cleanup', 1, 'text', 'Our department is bringing ten more people.', '{}', 1100),
      ('campus-cleanup', 2, 'text', 'Great, we can cover the hostel side as well.', '{}', 1000),
      ('mock-interviews', 0, 'meeting', 'A short briefing for all interviewers.', '{"title": "Interviewer briefing", "date": "15 min before the event", "time": "At the venue"}', 1900),
      ('mock-interviews', 1, 'text', 'Can I take the electronics students? That is my field.', '{}', 1300),
      ('mock-interviews', 0, 'text', 'Yes, we will match you with them.', '{}', 1250),
      ('demo-panel', 0, 'announcement', 'All eight seats are taken. New sign-ups join the waiting list, and those who missed out before go first.', '{"title": "Panel is full"}', 1500),
      ('demo-panel', 1, 'text', 'This is my first panel. Is there a guide?', '{}', 700),
      ('demo-panel', 2, 'text', 'Yes, see the event guide. I can also walk you through it.', '{}', 650),
      ('demo-live', 0, 'announcement', 'Welcome! Mark your attendance first, then collect your badge at the registration table.', '{"title": "We have started"}', 55),
      ('demo-live', 1, 'text', 'Reached. The hall is already half full.', '{}', 48),
      ('demo-live', 0, 'location', 'Main gate is on the left side of the school.', '{"name": "Venue: RS Puram", "lat": 11.0081, "lng": 76.9487}', 44),
      ('demo-live', 2, 'text', 'Registration table is ready. Around 60 families so far.', '{}', 33),
      ('demo-live', 3, 'media', 'Parents are arriving', '{"path": "/assets/additional/school.jpg", "name": "venue.jpg"}', 25),
      ('demo-live', 4, 'text', 'We need more application forms at table two.', '{}', 12),
      ('demo-live', 0, 'text', 'On the way with 50 more.', '{}', 9),
      ('demo-mock-dec', 0, 'text', 'Thank you all. 40 students were interviewed today!', '{}', 4900),
      ('demo-mock-dec', 1, 'text', 'The students were so well prepared this time.', '{}', 4850),
      ('demo-mock-dec', 2, 'media', 'One of our panels', '{"path": "/assets/additional/interview.jpg", "name": "panel.jpg"}', 4830),
      ('demo-mock-dec', 0, 'announcement', 'Please upload your proof photo so that your hours can be verified.', '{"title": "One last step"}', 4800)
    ) v(cid, who, type, body, payload, ago)
  loop
    continue when not exists (select 1 from public.communities c join public.events e on e.id = c.event_id where c.id = r.cid and not e.cancelled);
    u := boss;
    if r.who > 0 then
      select g.user_id into u from public.registrations g join demo_p p on p.uid = g.user_id
        where g.event_id = r.cid and g.status = 'confirmed' order by g.updated_at, p.n offset r.who - 1 limit 1;
      continue when u is null;
    end if;
    insert into public.messages (community_id, sender_id, desk, type, text, payload, created_at)
      values (r.cid, u, case when r.who = 0 then 'Maatram Desk' end, r.type, r.body, r.payload::jsonb, now() - r.ago * interval '1 minute') returning id into mid;
    insert into private.demo_log values ('message', mid);
    if r.type = 'poll' then
      insert into public.poll_votes select mid, 'o' || (array[1, 2, 2, 3, 2])[1 + p.n % 5], p.uid
        from public.registrations g join demo_p p on p.uid = g.user_id where g.event_id = r.cid and g.status = 'confirmed' and p.n % 4 <> 0;
    end if;
  end loop;

  for r in select e.id, e.ends_at from public.events e join demo_e d on d.id = e.id where d.day < -4 loop
    insert into public.messages (community_id, sender_id, desk, type, text, created_at)
      values (r.id, boss, 'Maatram Desk', 'text', 'Thank you all for coming today. Please upload your proof photo so that your hours can be verified.', r.ends_at + interval '40 minutes') returning id into mid;
    insert into private.demo_log values ('message', mid);
  end loop;

  -- ------------------------------------------------------------- alerts
  for r in select * from (values
      (star, 'You received a thank-you note for Beach Clean-up at Marina', '/community/demo-beach/chat?tab=action', 51 * 24, true),
      (star, 'You received a thank-you note for Home Verification – Coimbatore', '/community/demo-verify-nov/chat?tab=action', 22 * 24, true),
      (star, 'Your photo proof for Mock Interview Marathon was approved.', '/community/demo-mock-dec/chat?tab=action', 72, false),
      (star, 'New opportunity: Admission Panel Round 2 in Peelamedu on ' || private.ist(now() + interval '6 days', 'Mon DD'), '/opportunities/demo-panel', 48, false),
      (star, 'Scholarship Awareness Day has started. Mark your attendance at the venue.', '/community/demo-live/chat?tab=action', 1, false),
      (boss, 'Photo proofs for Mock Interview Marathon are waiting for review', '/admin/community/demo-mock-dec', 60, false),
      (boss, 'Normal issue at Scholarship Awareness Day: We are running low on application forms at the second table.', '/admin/community/demo-live', 0, false)
    ) v(who, body, link, hours, seen) where who is not null
  loop
    insert into public.notifications (user_id, text, link, read, created_at) values (r.who, r.body, r.link, r.seen, now() - r.hours * interval '1 hour') returning id into nid;
    insert into private.demo_log values ('notification', nid);
  end loop;
end $demo$;

-- What was added.
select (select count(*) from private.demo_log where kind = 'user') as demo_people,
       (select count(*) from private.demo_log where kind = 'event') as demo_events,
       (select count(*) from public.attendance) as check_ins,
       (select count(*) from public.proofs where status = 'pending') as proofs_to_review,
       (select count(*) from public.fund_requests where status = 'pending') as funds_to_review,
       exists (select 1 from public.profiles where student_id = 'MT4507' and role = 'volunteer') as mt4507_filled;
