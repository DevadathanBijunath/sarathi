# Helping out

**The easiest way:** teach it a sentence. Add it to the right line in [`app/examples.txt`](app/examples.txt), add the same request to [`tests/requests.txt`](tests/requests.txt) with what should happen, and open a pull request. Or just [report a sentence it got wrong](../../issues/new/choose).

**Adding a skill:** the Mac version lives in `app/` and the Windows version in `windows/src/`. A skill needs example sentences, a line that turns the request into a step, and the code that does it. Please add it to both if you can.

**Rules for skills:** nothing may send, post, pay, book or delete. Open the right place, or make a draft, and let the person finish.

**Checks:** run the test list on the version you changed (see the README). Write new test sentences before you add examples for them, so the score stays honest.
