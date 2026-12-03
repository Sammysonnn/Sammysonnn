# Project case studies

## Portable Coder

The Windows launcher starts a llama.cpp server on loopback and loads a local GGUF model. The PowerShell interface opens a user-selected project folder, drafts patches as file replacement proposals, and supports review, approval, backup, and rollback. The design keeps model inference on the machine and gives the user control of changes.

[View the sample source and setup](samples/portable-coder/README.md).

## ASTER Mind

The scheduling experiment uses a seeded contextual bandit to learn which of two actions to choose for a toy workload. The concept-memory experiment stores labeled nine-bit patterns, compares them by Hamming distance, and abstains when the closest examples disagree. Both experiments support checkpoint persistence and use Python’s standard library.

[View the sample source and tests](samples/aster-mind/README.md).

## FAIT

The market research pipeline records feature snapshots before attaching future outcomes. It uses global, chronological research, calibration, and out-of-sample splits shared across symbols and drops labels that cross partition boundaries. Builds carry versioned inputs so evaluation reports can be traced to the corpus and feature definitions used to generate them. The available evaluation is exploratory.

[Run the synthetic partition demo](samples/fait/README.md).

## Selah Stays

The public-facing housing site explains eligibility, referral pathways, and the inquiry process. The application serves a static build through Express and handles inquiries with server-side field validation, throttling, and a Resend integration. Deployment uses Railway.

## ClearMatch

The project is in private staging. The application uses Next.js and PostgreSQL and includes authenticated browser testing for WebRTC calling. Database-backed workflows and browser test coverage are the focus of this case study. Public registration is closed.

## Universal App Engine

The prototype takes a versioned blueprint, validates the input, and converts it into an application model for preview rendering. A task-management blueprint exercises the pipeline. The engine keeps app definitions separate from shared validation and rendering.

## RENCIOS

The software services site and owner dashboard are in development. The Next.js dashboard work covers the workflow from incoming inquiries through client records, proposals, and project tracking.

## RENCIOS Pay

This sandbox prototype uses PostgreSQL to record balanced journal entries and models transfers with explicit state transitions. The current project focuses on ledger behavior, authorization, and reconciliation in a sandbox.

## FleetOps

The prototype pairs a React Native mobile app with a backend API for fleet operations. It models distinct driver, dispatch, and administrative workflows and separates tenant administration from platform administration.
