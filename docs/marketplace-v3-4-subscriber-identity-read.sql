-- Server-side subscriber listing requires only Auth identifiers and email.
-- Never grant this access to browser roles or grant password-column access.
grant select (id,email) on auth.users to service_role;
