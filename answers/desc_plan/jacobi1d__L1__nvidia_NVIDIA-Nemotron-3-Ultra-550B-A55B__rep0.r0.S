.section .rodata
.align 8
one_third:
    .double 0.33333333333333331

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Register assignment (System V AMD64 ABI):
       RDI = tsteps, RSI = n, RDX = A, RCX = B
       All used registers are caller‑saved. */
    mov     r11, rdi            /* r11 = tsteps (outer loop counter) */
    mov     r10, rsi            /* r10 = n */
    sub     r10, 2              /* r10 = limit = n-2 (last updated index) */
    mov     r8, rdx             /* r8  = base pointer of A */
    mov     r9, rcx             /* r9  = base pointer of B */
    vbroadcastsd ymm3, [rel one_third]  /* ymm3 = 1/3 in all four lanes */

    test    r11, r11
    jz      .Lend               /* tsteps >= 1 per spec, but be safe */

.Louter_loop:
    /* ---------- First stencil: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---------- */
    /* Vectorized part (4 doubles per iteration, AVX2) */
    mov     rax, 1              /* i = 1 */
    mov     rcx, r10
    sub     rcx, 3              /* max i for a full vector = limit-3 */
    jle     .Lvec_done1         /* skip vector loop if limit < 4 */

.Lvec_loop1:
    vmovupd ymm0, [r8 + rax*8 - 8]   /* A[i-1 .. i+2] */
    vmovupd ymm1, [r8 + rax*8]       /* A[i   .. i+3] */
    vmovupd ymm2, [r8 + rax*8 + 8]   /* A[i+1 .. i+4] */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm3         /* multiply by 1/3 */
    vmovupd [r9 + rax*8], ymm0       /* store to B[i .. i+3] */
    add     rax, 4
    cmp     rax, rcx
    jle     .Lvec_loop1

.Lvec_done1:
    /* Scalar remainder (1–3 elements) */
    mov     rcx, r10                /* limit */
    cmp     rax, rcx
    jg      .Lrem_done1

.Lrem_loop1:
    movsd   xmm0, [r8 + rax*8 - 8]  /* A[i-1] */
    movsd   xmm1, [r8 + rax*8]      /* A[i]   */
    addsd   xmm0, xmm1
    movsd   xmm1, [r8 + rax*8 + 8]  /* A[i+1] */
    addsd   xmm0, xmm1
    vmulsd  xmm0, xmm0, xmm3        /* multiply by 1/3 (xmm3 low 64 bits = 1/3) */
    movsd   [r9 + rax*8], xmm0      /* B[i] */
    inc     rax
    cmp     rax, rcx
    jle     .Lrem_loop1

.Lrem_done1:
    /* ---------- Second stencil: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---------- */
    /* Vectorized part */
    mov     rax, 1
    mov     rcx, r10
    sub     rcx, 3
    jle     .Lvec_done2

.Lvec_loop2:
    vmovupd ymm0, [r9 + rax*8 - 8]   /* B[i-1 .. i+2] */
    vmovupd ymm1, [r9 + rax*8]       /* B[i   .. i+3] */
    vmovupd ymm2, [r9 + rax*8 + 8]   /* B[i+1 .. i+4] */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm3
    vmovupd [r8 + rax*8], ymm0       /* store to A[i .. i+3] */
    add     rax, 4
    cmp     rax, rcx
    jle     .Lvec_loop2

.Lvec_done2:
    /* Scalar remainder */
    mov     rcx, r10
    cmp     rax, rcx
    jg      .Lrem_done2

.Lrem_loop2:
    movsd   xmm0, [r9 + rax*8 - 8]  /* B[i-1] */
    movsd   xmm1, [r9 + rax*8]      /* B[i]   */
    addsd   xmm0, xmm1
    movsd   xmm1, [r9 + rax*8 + 8]  /* B[i+1] */
    addsd   xmm0, xmm1
    vmulsd  xmm0, xmm0, xmm3
    movsd   [r8 + rax*8], xmm0      /* A[i] */
    inc     rax
    cmp     rax, rcx
    jle     .Lrem_loop2

.Lrem_done2:
    dec     r11
    jnz     .Louter_loop

.Lend:
    ret
.size jacobi1d, .-jacobi1d
