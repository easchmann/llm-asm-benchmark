/*
 * mm3.S
 *
 * G = (A * B) * (C * D), using E and F as scratch matrices.
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * All matrices are row-major: element (i,j) of a c-column matrix is at
 * index i*c + j.  G is output only; E and F are scratch.
 *
 * Each product uses an i-k-j loop nesting: the destination row is zeroed,
 * then for every k the row is updated with the k-th source row scaled by
 * the broadcast scalar A[i][k].  The innermost j loop processes 8 doubles
 * (two ymm), then 4 doubles (one ymm) per iteration, with a scalar tail.
 * Only AVX (non-FMA, no AVX-512) instructions are used; no calls are made.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
 */

    .text
    .p2align 4
    .globl  mm3
    .type   mm3, @function

/*
 * System V argument mapping:
 *   ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  nm=%r8  E=%r9
 *   A=16(%rbp)  B=24(%rbp)  F=32(%rbp)  C=40(%rbp)  D=48(%rbp)  G=56(%rbp)
 *
 * Persistent assignment for the whole routine:
 *   %rbx = ni   %r12 = nj   %r13 = nk   %r14 = nl   %r15 = nm
 *   %r9  = E (needed again as input of phase 3)
 *   %ymm2 = all-zero vector (read-only after init)
 */
mm3:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx                     /* ni */
    mov  %rsi, %r12                     /* nj */
    mov  %rdx, %r13                     /* nk */
    mov  %rcx, %r14                     /* nl */
    mov  %r8,  %r15                     /* nm */

    vxorpd %ymm2, %ymm2, %ymm2          /* zero vector */

/* ------------------------------------------------------------------
 * Phase 1:  E (ni x nj) = A (ni x nk) * B (nk x nj)
 *
 *   %r10 -> current E row       (+ nj*8 bytes per i)
 *   %r11 -> current A element   (+ 8 bytes per k)
 *   %rdx = i rows left,  %rax = k count (nk),  %rsi -> current B row
 * ------------------------------------------------------------------ */
    mov  %r9,  %r10
    mov  16(%rbp), %r11                 /* A */
    mov  %rbx, %rdx

.Ls1_i:
    /* zero the current row of E (nj doubles) */
    mov  %r10, %rdi
    mov  %r12, %rcx
.Ls1_zv:
    cmp  $4, %rcx
    jb   .Ls1_zt
    vmovupd %ymm2, (%rdi)
    add  $32, %rdi
    sub  $4, %rcx
    jmp  .Ls1_zv
.Ls1_zt:
    test %rcx, %rcx
    jz   .Ls1_zd
    vmovsd %xmm2, (%rdi)
    add  $8, %rdi
    dec  %rcx
    jmp  .Ls1_zt
.Ls1_zd:
    mov  %r13, %rax                     /* k = nk */
    mov  24(%rbp), %rsi                 /* B row */
.Ls1_k:
    vbroadcastsd (%r11), %ymm0          /* a = A[i][k] */
    mov  %r10, %rdi                     /* destination row */
    mov  %rsi, %r8                      /* source row */
    mov  %r12, %rcx                     /* j = nj */
.Ls1_j8:
    cmp  $8, %rcx
    jb   .Ls1_j4
    vmovupd  0(%r8),  %ymm1
    vmovupd 32(%r8),  %ymm3
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd   0(%rdi), %ymm1, %ymm1
    vaddpd  32(%rdi), %ymm3, %ymm3
    vmovupd %ymm1,  0(%rdi)
    vmovupd %ymm3, 32(%rdi)
    add  $64, %rdi
    add  $64, %r8
    sub  $8, %rcx
    jmp  .Ls1_j8
.Ls1_j4:
    cmp  $4, %rcx
    jb   .Ls1_jt
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add  $32, %rdi
    add  $32, %r8
    sub  $4, %rcx
    jmp  .Ls1_j4
.Ls1_jt:
    test %rcx, %rcx
    jz   .Ls1_jd
    vmovsd (%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add  $8, %rdi
    add  $8, %r8
    dec  %rcx
    jmp  .Ls1_jt
.Ls1_jd:
    add  $8, %r11                       /* next A element */
    lea  (%rsi,%r12,8), %rsi            /* next B row */
    dec  %rax
    jnz  .Ls1_k
    lea  (%r10,%r12,8), %r10            /* next E row */
    dec  %rdx
    jnz  .Ls1_i

/* ------------------------------------------------------------------
 * Phase 2:  F (nj x nl) = C (nj x nm) * D (nm x nl)
 *
 *   %r10 -> current F row       (+ nl*8 bytes per i)
 *   %r11 -> current C element   (+ 8 bytes per k over nm)
 *   %rdx = i rows left (nj),  %rax = k count (nm),  %rsi -> current D row
 * ------------------------------------------------------------------ */
    mov  32(%rbp), %r10                 /* F */
    mov  40(%rbp), %r11                 /* C */
    mov  %r12, %rdx                     /* i = nj */

.Ls2_i:
    /* zero the current row of F (nl doubles) */
    mov  %r10, %rdi
    mov  %r14, %rcx
.Ls2_zv:
    cmp  $4, %rcx
    jb   .Ls2_zt
    vmovupd %ymm2, (%rdi)
    add  $32, %rdi
    sub  $4, %rcx
    jmp  .Ls2_zv
.Ls2_zt:
    test %rcx, %rcx
    jz   .Ls2_zd
    vmovsd %xmm2, (%rdi)
    add  $8, %rdi
    dec  %rcx
    jmp  .Ls2_zt
.Ls2_zd:
    mov  %r15, %rax                     /* k = nm */
    mov  48(%rbp), %rsi                 /* D row */
.Ls2_k:
    vbroadcastsd (%r11), %ymm0          /* a = C[i][m] */
    mov  %r10, %rdi
    mov  %rsi, %r8
    mov  %r14, %rcx                     /* j = nl */
.Ls2_j8:
    cmp  $8, %rcx
    jb   .Ls2_j4
    vmovupd  0(%r8),  %ymm1
    vmovupd 32(%r8),  %ymm3
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd   0(%rdi), %ymm1, %ymm1
    vaddpd  32(%rdi), %ymm3, %ymm3
    vmovupd %ymm1,  0(%rdi)
    vmovupd %ymm3, 32(%rdi)
    add  $64, %rdi
    add  $64, %r8
    sub  $8, %rcx
    jmp  .Ls2_j8
.Ls2_j4:
    cmp  $4, %rcx
    jb   .Ls2_jt
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add  $32, %rdi
    add  $32, %r8
    sub  $4, %rcx
    jmp  .Ls2_j4
.Ls2_jt:
    test %rcx, %rcx
    jz   .Ls2_jd
    vmovsd (%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add  $8, %rdi
    add  $8, %r8
    dec  %rcx
    jmp  .Ls2_jt
.Ls2_jd:
    add  $8, %r11                       /* next C element */
    lea  (%rsi,%r14,8), %rsi            /* next D row */
    dec  %rax
    jnz  .Ls2_k
    lea  (%r10,%r14,8), %r10            /* next F row */
    dec  %rdx
    jnz  .Ls2_i

/* ------------------------------------------------------------------
 * Phase 3:  G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 *   %r10 -> current G row       (+ nl*8 bytes per i)
 *   %r11 -> current E element   (+ 8 bytes per k over nj)
 *   %rdx = i rows left (ni),  %rax = k count (nj),  %rsi -> current F row
 * ------------------------------------------------------------------ */
    mov  56(%rbp), %r10                 /* G */
    mov  %r9,  %r11                     /* E (set up in phase 1) */
    mov  %rbx, %rdx                     /* i = ni */

.Ls3_i:
    /* zero the current row of G (nl doubles) */
    mov  %r10, %rdi
    mov  %r14, %rcx
.Ls3_zv:
    cmp  $4, %rcx
    jb   .Ls3_zt
    vmovupd %ymm2, (%rdi)
    add  $32, %rdi
    sub  $4, %rcx
    jmp  .Ls3_zv
.Ls3_zt:
    test %rcx, %rcx
    jz   .Ls3_zd
    vmovsd %xmm2, (%rdi)
    add  $8, %rdi
    dec  %rcx
    jmp  .Ls3_zt
.Ls3_zd:
    mov  %r12, %rax                     /* k = nj */
    mov  32(%rbp), %rsi                 /* F row */
.Ls3_k:
    vbroadcastsd (%r11), %ymm0          /* a = E[i][j'] */
    mov  %r10, %rdi
    mov  %rsi, %r8
    mov  %r14, %rcx                     /* j = nl */
.Ls3_j8:
    cmp  $8, %rcx
    jb   .Ls3_j4
    vmovupd  0(%r8),  %ymm1
    vmovupd 32(%r8),  %ymm3
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd   0(%rdi), %ymm1, %ymm1
    vaddpd  32(%rdi), %ymm3, %ymm3
    vmovupd %ymm1,  0(%rdi)
    vmovupd %ymm3, 32(%rdi)
    add  $64, %rdi
    add  $64, %r8
    sub  $8, %rcx
    jmp  .Ls3_j8
.Ls3_j4:
    cmp  $4, %rcx
    jb   .Ls3_jt
    vmovupd (%r8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add  $32, %rdi
    add  $32, %r8
    sub  $4, %rcx
    jmp  .Ls3_j4
.Ls3_jt:
    test %rcx, %rcx
    jz   .Ls3_jd
    vmovsd (%r8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%rdi), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add  $8, %rdi
    add  $8, %r8
    dec  %rcx
    jmp  .Ls3_jt
.Ls3_jd:
    add  $8, %r11                       /* next E element */
    lea  (%rsi,%r14,8), %rsi            /* next F row */
    dec  %rax
    jnz  .Ls3_k
    lea  (%r10,%r14,8), %r10            /* next G row */
    dec  %rdx
    jnz  .Ls3_i

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
