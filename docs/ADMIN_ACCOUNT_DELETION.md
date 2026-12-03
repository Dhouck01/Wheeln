# Deleting an account when someone asks by email

The contact page promises this within 30 days. There is no undo.

1. **Check the sender.** The request must come from the account's own email address. If it does not, reply asking them to send it from that address. Do nothing else.

2. **Look up the account** in the Supabase SQL editor (changes nothing):

   ```sql
   SELECT * FROM public.admin_find_account('their@email.com');
   ```

   Note the `username` and `photo_folder`. No rows means there is no account with that email.

3. **Delete their photos.** Supabase, Storage, `post-photos`, open the folder named like `photo_folder`, select all files and delete. No folder means they uploaded nothing.

4. **Delete the account.** Both values must match the same account:

   ```sql
   SELECT public.admin_delete_account('their@email.com', 'their_username');
   ```

   If the look-up showed an empty username (a login with no profile), use `NULL` without quotes in place of the username.

5. **Reply** to say it is done. Copies may remain in backups for a limited time.
