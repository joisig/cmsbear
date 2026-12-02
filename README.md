# CMSBear

A CMS for a personal website or similar, where the entire interface to
manage your site is through tags and files in your [Bear
note-taking app](https://bear.app/).

See https://joisig.com/bearly-a-cms for more details.

## Static folders

CMSBear can also serve folders of static files, each at its own URL path.
This is for things like a web app that is built elsewhere. Map a URL
prefix to a folder:

- In development, set `static_dirs` in `config/dev.exs`, e.g.
  `static_dirs: %{"havamal" => "~/p/havamal/web"}`.
- In production, set the environment variable
  `CMSBEAR_STATIC_DIRS="havamal=/srv/havamal/web,other=/srv/other"`.

Then `/havamal/` serves `index.html` from the folder, and `/havamal/app.js`
serves `app.js`. A folder owns its prefix: a missing file under it is a
404, even if a note has that permalink. The app does not start if a
configured folder does not exist. To update the files, copy the new files
into the folder, e.g. `rsync -a --delete ~/p/havamal/web/ server:/srv/havamal/web/`.
You do not have to restart.
