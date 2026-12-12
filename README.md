# StockBook: your own website with username and password

Works offline on phones and laptops. Sellers record sales, the owner sees everything, and investors can view only.
You do the setup once (about 20 minutes). It is free to start.

## What each person can do
| Role | Can do |
|---|---|
| Owner | Everything: products, sales, expenses, partners, reports, add or remove people |
| Seller | Scan, sell, goods in, see stock. Cannot change expenses or settings |
| Investor | View only: stock, sales, reports, profit. Cannot change anything |

## Step 1. Create the database (Supabase, free)
1. Go to https://supabase.com and create an account, then **New project**. Pick a strong database password and save it.
2. Open **SQL Editor -> New query**, paste the whole file `supabase/schema.sql`, press **Run**.

## Step 2. Create the logins
1. **Authentication -> Users -> Add user -> Create new user**. Tick **Auto Confirm User**.
2. For each person use an email and a password. No real email? Use `username@users.stockbook.app` (for example `ama@users.stockbook.app`). They then log in by typing just `ama` and the password.
3. Create one user for you (owner), one for the seller, one for the investor.

## Step 3. Set up the shop and the roles
In **SQL Editor** run (change names and emails to match the users you made):
```sql
select public.setup_shop('My Shop','owner@email.com','Owner name');
select public.add_member('seller@email.com','seller','Seller name');
select public.add_member('investor@email.com','investor','Investor name');
```
Remove someone later: `select public.remove_member('seller@email.com');`

## Step 4. Connect the website
1. Supabase: **Project Settings -> API**. Copy the **Project URL** and the **anon public** key.
2. Open `config.js` and paste them in.
   **Never** paste the `service_role` key anywhere in this folder.

## Step 5. Put the website online
Upload this whole folder to any static host. Easiest: **Netlify Drop** (https://app.netlify.com/drop), drag the folder in. Cloudflare Pages or GitHub Pages also work. You get a web address (it must be https so the camera works).

## Step 6. Install on phones and laptops
Open the address, log in once while online, then:
- Android Chrome: menu -> **Install app / Add to Home screen**
- iPhone Safari: Share -> **Add to Home Screen**
- Laptop Chrome/Edge: install icon in the address bar
After the first online login the app opens and records sales with no internet. It syncs when the connection returns.

## Move your data from the Claude version
In the Claude version go to Settings -> **Download backup**. In the new site (logged in as owner) go to Settings -> **Restore**.

## Receipts
On the Scan page, tap **Receipt** next to any sale. To give one buyer a single receipt for several items, tick the sales and tap **Receipt for ticked sales**. Add the customer name, then **Print / Save as PDF** or **Share / Copy** (WhatsApp, SMS, email).

## Good to know
- Each person's passwords are checked by Supabase, never stored in the site files.
- Offline sales from two devices are merged automatically (newest edit wins per record).
- Change a password: Settings -> Account -> Change password.
