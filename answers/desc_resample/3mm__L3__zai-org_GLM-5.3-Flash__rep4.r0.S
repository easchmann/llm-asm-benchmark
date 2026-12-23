/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B) * (C*D), using E = A*B (ni x nj) and
 * F = C*D (nj x nl) as the intermediate products.
 *
 * GNU assembler, AT&T syntax, x86-64 System V, no external calls,
 * SSE2/AVX/AVX2 only (no AVX-512, no FMA needed).
 */

    .text
    .globl mm3
    .type  mm3, @function
mm3:
    /* save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp

    /* ---- spill scalar arguments (register args) ---- */
    mov     %rdi, 0(%rsp)        /* ni */
    mov     %rsi, 8(%rsp)        /* nj */
    mov     %rdx, 16(%rsp)       /* nk */
    mov     %rcx, 24(%rsp)       /* nl */
    mov     %r8,  32(%rsp)       /* nm */
    mov     %r9,  88(%rsp)       /* E  */

    /* ---- spill pointer arguments (stack args 7..12) ----
       offsets: A=152, B=160, F=168, C=176, D=184, G=192 */
    mov     152(%rsp), %rax
    mov     %rax, 40(%rsp)       /* A */
    mov     160(%rsp), %rax
    mov     %rax, 48(%rsp)       /* B */
    mov     168(%rsp), %rax
    mov     %rax, 56(%rsp)       /* F */
    mov     176(%rsp), %rax
    mov     %rax, 64(%rsp)       /* C */
    mov     184(%rsp), %rax
    mov     %rax, 72(%rsp)       /* D */
    mov     192(%rsp), %rax
    mov     %rax, 80(%rsp)       /* G */

    /* ================= E = A * B : (ni x nk) * (nk x nj) ================= */
    mov     0(%rsp), %rdi        /* m = ni */
    mov     16(%rsp), %rsi       /* k = nk */
    mov     8(%rsp), %rdx        /* n = nj */
    mov     40(%rsp), %rcx       /* A */
    mov     48(%rsp), %r8        /* B */
    mov     88(%rsp), %r9        /* E */
    lea     .Lret1(%rip), %rax
    push    %rax
    jmp     .Lmatmul
.Lret1:

    /* ================= F = C * D : (nj x nm) * (nm x nl) ================= */
    mov     8(%rsp), %rdi        /* m = nj */
    mov     32(%rsp), %rsi       /* k = nm */
    mov     24(%rsp), %rdx       /* n = nl */
    mov     64(%rsp), %rcx       /* C */
    mov     72(%rsp), %r8        /* D */
    mov     56(%rsp), %r9        /* F */
    lea     .Lret2(%rip), %rax
    push    %rax
    jmp     .Lmatmul
.Lret2:

    /* ================= G = E * F : (ni x nj) * (nj x nl) ================= */
    mov     0(%rsp), %rdi        /* m = ni */
    mov     8(%rsp), %rsi        /* k = nj */
    mov     24(%rsp), %rdx       /* n = nl */
    mov     88(%rsp), %rcx       /* E */
    mov     56(%rsp), %r8        /* F */
    mov     80(%rsp), %r9        /* G */
    lea     .Lret3(%rip), %rax
    push    %rax
    jmp     .Lmatmul
.Lret3:

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/*
 * .Lmatmul: C(m x n) = A(m x k) * B(k x n), all row-major.
 *
 * Inputs:
 *   %rdi = m   %rsi = k   %rdx = n
 *   %rcx = A   %r8  = B   %r9  = C
 *
 * Loop structure per output row i:
 *   1) zero the C row
 *   2) for l in 0..k-1:  broadcast a = A[i][l],
 *      C[i][*] += a * B[l][*]    (vectorized over columns, 4 doubles/lane)
 *
 * Uses a return address pushed by the caller; ends with `ret`.
 * Clobbers: rax,rcx,rdx,rsi,rdi,r8-r11 (scratch) and the saved rbx,rbp,r12-r15.
 */
.Lmatmul:
    mov     %rdi, %rbx           /* rbx = rows of A remaining           */
    mov     %rsi, %rbp           /* rbp = k                             */
    mov     %rdx, %r13           /* r13 = n                             */
    mov     %rcx, %r14           /* r14 = current A row pointer         */
    mov     %r8,  %r15           /* r15 = B base                        */
    mov     %r9,  %r10           /* r10 = current C row pointer         */

.Lm_row:
    /* ---- zero C row: n doubles at (%r10) ---- */
    vpxor   %xmm0, %xmm0, %xmm0
    mov     %r13, %rcx
    mov     %r10, %rax
.Lm_zv:
    cmp     $4, %rcx
    jb      .Lm_zt
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    sub     $4, %rcx
    jmp     .Lm_zv
.Lm_zt:
    test    %rcx, %rcx
    jz      .Lm_zdone
.Lm_zs:
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lm_zs
.Lm_zdone:

    /* ---- accumulate k scaled B rows into C row ---- */
    mov     %r15, %r11           /* r11 = B row base for this l         */
    mov     %rbp, %rsi           /* l counter = k                       */
    mov     %r14, %rdi           /* A row element pointer               */
.Lm_l:
    vbroadcastsd (%rdi), %ymm0   /* ymm0 = A[i][l] (xmm0 low lane == a) */
    mov     %r13, %rcx
    shr     $2, %rcx             /* number of 4-double blocks           */
    mov     %r10, %r8            /* r8 walks the C row                  */
    mov     %r11, %rax           /* rax walks the B row                 */
.Lm_jv:
    test    %rcx, %rcx
    jz      .Lm_jt
    vmovupd (%r8), %ymm1         /* C values                            */
    vmovupd (%rax), %ymm2        /* B values                            */
    vmulpd  %ymm2, %ymm0, %ymm3  /* a * B                               */
    vaddpd  %ymm3, %ymm1, %ymm1  /* C += a * B                          */
    vmovupd %ymm1, (%r8)
    add     $32, %rax
    add     $32, %r8
    dec     %rcx
    jnz     .Lm_jv
.Lm_jt:
    mov     %r13, %r9
    and     $3, %r9              /* tail count (n mod 4)                */
.Lm_js:
    test    %r9, %r9
    jz      .Lm_lnext
    vmovsd  (%r8), %xmm1         /* C value                             */
    vmulsd  %xmm0, %xmm1, %xmm1  /* a * C                               */
    vmovsd  (%rax), %xmm2        /* B value                             */
    vaddsd  %xmm2, %xmm1, %xmm1  /* C += a * B                          */
    vmovsd  %xmm1, (%r8)
    add     $8, %rax
    add     $8, %r8
    dec     %r9
    jnz     .Lm_js
.Lm_lnext:
    add     $8, %rdi             /* next A[i][l]                        */
    mov     %r13, %rax
    shl     $3, %rax
    add     %rax, %r11           /* advance B row by n doubles          */
    dec     %rsi
    jnz     .Lm_l

    add     %rax, %r10           /* advance C row by n doubles          */
    mov     %rbp, %rax
    shl     $3, %rax
    add     %rax, %r14           /* advance A row by k doubles          */
    dec     %rbx
    jnz     .Lm_row
    ret
