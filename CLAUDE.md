# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

A static HTML/CSS portfolio site used for Week 1 of the DevOps Micro Internship (DMI) to practice Linux, Nginx hosting, deployment proof and production-style checks. The site lives in the nested `DevOps-Claude-Code/` directory, one level below the Git root.

There is no package manager, build step, linter or test suite. To preview locally from the Git root:

```bash
python3 -m http.server 8000 -d DevOps-Claude-Code
```

Verify changes by viewing the pages in a browser at desktop and mobile widths.

## Architecture

- `index.html` is a single-page layout whose navigation targets section IDs. The desktop menu (`.nav-links`) and mobile menu (`#mobileMenu`) are separate markup, so link changes go in both.
- `style.css` styles only `index.html`. `privacy.html` and `terms.html` each carry their own inline `<style>` block, so shared visual changes must be repeated.
- `style.css` is one global stylesheet in which later rules override earlier ones. Some selectors are defined more than once (`.badge`, `.contact-btn`, `@keyframes fadeUp`), and `.badge` is shared by the service and course cards. Check every definition and use before changing a rule.
- The pages contain no JavaScript. `index.html` still calls `toggleMenu()` and `goToSection()` and has an empty `#year` span, so the mobile menu, logo click and footer year do not work. The CSS expects `.mobile-menu.show` to open the menu.
- Follower and book counts appear in both the `.trust-card` headings and the `.trust-stats` block.
- Font Awesome (CDN) and most course thumbnails (Udemy) are loaded from external hosts.

## Deployment

**Manual (the README's DMI exercise):** serve the site with Nginx on an Ubuntu VM at `http://<public-ip>` and keep it live for 24 hours. Before deploying, the student must add an ownership line to the footer, which has to be visible in the submitted screenshot:

```html
<p><strong>Deployed by:</strong> DMI Cohort 2 | Rahul Sharma | Group 4 | Week 1 | 16-01-2026</p>
```

The name, cohort, group and date above are examples. Use the student's own details.

**Automated:** `DevOps-Claude-Code/.github/workflows/deploy.yml` syncs to S3 and invalidates CloudFront on pushes to `main`, authenticating to AWS through OIDC.

- GitHub Actions does not run it from its current location, because workflows must be in `.github/workflows/` at the Git root.
- It runs `aws s3 sync .` with `--delete`. If it moves to the Git root, point the source at `DevOps-Claude-Code/`; otherwise the site is uploaded under a `DevOps-Claude-Code/` key prefix instead of the bucket root.
- The role ARN, bucket, region and distribution ID are hardcoded to a production environment. Confirm that they belong to the user before enabling the workflow.
