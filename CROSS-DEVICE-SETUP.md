# Cross-device demo setup

GitHub Pages is static, so shared orders need a hosted database. This demo uses Supabase Auth + Postgres with outlet-level row security.

1. Create a Supabase project.
2. In the Supabase SQL Editor, run `supabase-setup.sql` from this folder.
3. In Supabase Auth URL settings, add the published GitHub Pages URL as the Site URL and Redirect URL: `https://preharshprabhakar.github.io/Kaka-Rajwadi-Chai-Aligarh/**`.
4. In Project Settings → API, copy the Project URL and the public anon/publishable key into `supabase-config.js`.
5. Publish `index.html`, `owner.html`, `supabase-config.js`, and all image assets together in the repository root.
6. Register an owner account using an email address, password, and outlet. Confirm the email if Supabase asks for it. The owner dashboard will only query that outlet.

For the customer order-status lookup, run `supabase-order-tracking.sql` once in the Supabase SQL Editor. This adds a lookup function that returns only the details shown to customers for the exact order number entered.

For shared customer feedback, also run `supabase-feedback.sql` once in the SQL Editor. Each feedback includes the chosen outlet, customer name, 1–5 star rating, and optional message. Owners can read only their outlet's feedback. Customers can see the average and count, and open the customer review panel to read submitted names, ratings, and messages.

For the franchise portal:

1. Run `supabase-franchise.sql` after the core and feedback SQL. If the franchise portal is already set up, run the updated file again to enable owner details, temporary restrictions, outlet deletion, and owner self-service profile edits.
2. In Supabase Authentication → Users, create the franchise login with the email and password you want to use. This email is the unique login ID; keep the password private.
3. Replace `YOUR_FRANCHISE_EMAIL` in `supabase-franchise-bootstrap.sql` with that email and run the file in SQL Editor. Only accounts listed in `franchise_admins` can enter the franchise portal.
4. Push `franchise.html`, `franchise.js`, the updated `index.html`, and all existing assets to GitHub Pages. The owner login screen links to Franchise and Customer portals; the franchise login screen links to Owner and Customer portals. After owner login, Franchise portal appears as a regular nav link.

Outlet-owner registration now collects the owner's name, phone, and login email. The franchise portal shows those details per outlet and lets the admin edit them; owners can also view and edit their own name and phone from the owner dashboard. The admin can temporarily restrict or restore a specific owner's access. Deleting an outlet permanently deletes its linked Auth owner accounts and profiles; past orders and feedback remain in history and analysis. Menu items can also be permanently deleted.

Only the public anon/publishable key belongs in the browser config. Never put a Supabase service-role/secret key in this static website.

Until URL and public key are filled in, the pages retain the same-browser local demo mode. With the Supabase config set, customer demo orders sync to the owner page across devices. Payments remain simulated; no real charge is made.
