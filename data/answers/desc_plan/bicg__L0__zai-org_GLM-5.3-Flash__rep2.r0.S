/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   s[i] = 0 for i in [0,m)
 *   for i in [0,n):
 *     q[i] = 0
 *     for j in [0,m):
 *       s[j] += r[i] * A[i*m+j]
 *       q[i] += A[i*m+j] * p[j]
 *
 * GNU as, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX (256-bit vector loop) + AVX2/FMA (vfmadd*), no AVX-512.
 */
    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    /* 6 callee-saved pushes = 48 bytes; the 7th argument (r) is then at 56(%rsp) */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Register assignment */
    mov     %rdi, %rbx              /* m (needed for the whole function) */
    mov     %rsi, %rbp              /* n -> outer-loop counter */
    mov     %r9,  %r12              /* p base */
    mov     %r8,  %r13              /* q cursor (advances 8 bytes/row) */
    mov     %rdx, %r15              /* A cursor (advances exactly one row per outer iter) */
    mov     56(%rsp), %r14          /* r cursor (advances 8 bytes/row) */
    /* %rcx already holds s base; kept for the whole function */

    /* Zero constant: integer xor gives the all-zeros bit pattern (0.0) */
    vpxor   %xmm15, %xmm15, %xmm15  /* zero-extends to ymm15 */

/* ---------------- Phase A: zero s[0..m-1] ---------------- */
    mov     %rcx, %rsi              /* s cursor */
    mov     %rbx, %rax
    shr     $2, %rax                /* m >> 2  (vector count) */
    mov     %rbx, %rdx
    and     $3, %rdx                /* m & 3   (tail count) */

    test    %rax, %rax
    jz      .LzeroTail
.LzeroVec:
    vmovups %ymm15, (%rsi)
    add     $32, %rsi
    dec     %rax
    jnz     .LzeroVec
.LzeroTail:
    test    %rdx, %rdx
    jz      .LouterInit
.LzeroScalar:
    vmovsd  %xmm15, (%rsi)          /* low lane of ymm15 is 0.0 */
    add     $8, %rsi
    dec     %rdx
    jnz     .LzeroScalar

/* ---------------- Phase B: outer loop over rows ---------------- */
.LouterInit:
.Louter:
    /* Loop invariant on entry: r15 -> A[i*m], r14 -> r[i], r13 -> q[i] */
    vbroadcastsd (%r14), %ymm2      /* ymm2 = r[i] in all 4 lanes (low lane used by scalar tail) */
    vxorpd  %ymm14, %ymm14, %ymm14  /* q[i] accumulator (4 partial sums) = 0 */
    vpxor   %ymm5, %ymm5, %ymm5     /* scalar tail q accumulator = 0 (separate: SD-form FMA
                                       zeroes the upper 128 bits, which must not clobber
                                       ymm14's lanes 2..3) */
    mov     %rcx, %rax              /* s cursor, resets each row */
    mov     %r12, %r11              /* p cursor, resets each row */
    mov     %rbx, %r10
    shr     $2, %r10                /* vector count = m >> 2 */
    mov     %rbx, %rdx
    and     $3, %rdx                /* tail count = m & 3 */

    /* Vector inner loop: j groups of 4 */
    test    %r10, %r10
    jz      .Ltail
.Lvloop:
    vmovupd (%r15), %ymm0           /* A[i*m+j .. j+3] */
    vmovupd (%r11), %ymm1           /* p[j .. j+3] */
    vfmadd231pd %ymm1, %ymm0, %ymm14 /* qacc += A * p */
    vmovupd (%rax), %ymm3           /* s[j .. j+3] */
    vfmadd231pd %ymm0, %ymm2, %ymm3 /* ymm3 = A*r[i] + old s */
    vmovupd %ymm3, (%rax)
    add     $32, %r15
    add     $32, %r11
    add     $32, %rax
    dec     %r10
    jnz     .Lvloop

    /* Scalar tail: remaining 1..3 j values */
.Ltail:
    test    %rdx, %rdx
    jz      .Lreduce
.Ltloop:
    vmovsd  (%r15), %xmm0           /* A[i*m+j] */
    vmovsd  (%r11), %xmm1           /* p[j] */
    vfmadd231sd %xmm1, %xmm0, %xmm5 /* tailq += A * p */
    vmovsd  (%rax), %xmm3           /* s[j] */
    vfmadd231sd %xmm2, %xmm0, %xmm3 /* s[j] = A*r[i] + s[j] */
    vmovsd  %xmm3, (%rax)
    add     $8, %r15
    add     $8, %r11
    add     $8, %rax
    dec     %rdx
    jnz     .Ltloop

    /* Horizontal reduction: q[i] = sum of ymm14 lanes + scalar tail sum */
.Lreduce:
    vextractf128 $1, %ymm14, %xmm1  /* xmm1 = [l2, l3] */
    vaddpd  %xmm14, %xmm1, %xmm1    /* xmm1 = [l0+l2, l1+l3] */
    vaddsd  %xmm5, %xmm1, %xmm1     /* xmm1 low = (l0+l2) + tail sum */
    movhlps %xmm1, %xmm2            /* xmm2 = (l1+l3) (xmm2 free now) */
    vaddsd  %xmm1, %xmm2, %xmm0     /* xmm0 = (l1+l3) + (l0+l2+tail) = full sum */
    vmovsd  %xmm0, (%r13)           /* q[i] */

    /* Advance row state. r15 needs no add: the inner loop moved it by
       32*(m>>2) + 8*(m&3) = 8*m bytes = exactly one row. */
    add     $8, %r13
    add     $8, %r14
    dec     %rbp
    jnz     .Louter

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   bicg, .-bicg
