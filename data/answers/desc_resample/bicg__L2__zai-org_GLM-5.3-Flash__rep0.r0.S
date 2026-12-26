/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   q[i] = sum_j A[i][j] * p[j]           (q = A p)
 *   s[j] = sum_i A[i][j] * r[i]           (s = A^T r)
 *
 * A is n x m row-major: A[i][j] = A[i*m + j].
 *
 * Strategy: zero s. Then sweep the rows of A. For each row i:
 *   - accumulate q[i] with a 4-wide vector accumulator (+ scalar tail),
 *   - update the contiguous s vector: s[j] += r[i] * A[i][j].
 * Only the m dimension needs a tail loop (m % 4 elements); n is fully
 * covered by the outer row loop.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 * Uses only AVX (256-bit) instructions. No calls, no AVX-512.
 */

    .text
    .p2align 4
    .globl  bicg
    .type   bicg, @function
bicg:
    /* 7th argument (r) is at 8(%rsp) on entry; fetch it before pushing */
    movq    8(%rsp), %r11           /* %r11 = r                        */

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Callee-saved setup:
       %rdi = m   %rsi = n   %rdx = A   %rcx = s   %r8 = q   %r9 = p
       %r10 = i, %r11 = r, %r14 = m/4, %r15 = m%4                     */

    /* ---------------- zero s (m doubles) ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero_s:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lzero_s

    /* ---------------- block / tail counts for inner m loop -- */
    movq    %rdi, %r14
    shrq    $2, %r14                /* number of 4-double blocks       */
    movl    %edi, %r15d
    andl    $3, %r15d               /* tail elements                   */

    xorl    %r10d, %r10d            /* i = 0                           */

    /* ---------------- main row loop over i = 0 .. n-1 -------- */
.Lrow:
    /* %rbx = &A[i*m] */
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %rbx
    movq    %r9,  %r12              /* %r12 = &p[j]                     */
    movq    %rcx, %r13              /* %r13 = &s[j]                     */

    /* ymm5 = r[i] broadcast to all lanes (low xmm lane also = r[i]) */
    vbroadcastsd (%r11,%r10,8), %ymm5

    vxorpd  %ymm2, %ymm2, %ymm2     /* vector accumulator for q[i]      */
    vxorpd  %xmm6, %xmm6, %xmm6     /* scalar accumulator for q[i] tail */

    /* --- vector part: 4 j's per iteration --- */
    testq   %r14, %r14
    jz      .Ltail
    .p2align 4
.Lblk:
    vmovupd (%rbx), %ymm0           /* A[i][j .. j+3]                   */
    vmovupd (%r12), %ymm1           /* p[j .. j+3]                      */
    vmulpd  %ymm0, %ymm1, %ymm3     /* A * p                            */
    vaddpd  %ymm3, %ymm2, %ymm2     /* acc += A*p                       */
    vmulpd  %ymm5, %ymm0, %ymm3     /* r[i] * A                         */
    vmovupd (%r13), %ymm4           /* s[j .. j+3]                      */
    vaddpd  %ymm3, %ymm4, %ymm4     /* s += r[i]*A                      */
    vmovupd %ymm4, (%r13)
    addq    $32, %rbx
    addq    $32, %r12
    addq    $32, %r13
    decl    %r14d
    jnz     .Lblk

    /* --- scalar tail: remaining m % 4 elements --- */
.Ltail:
    testl   %r15d, %r15d
    jz      .Lreduce
    .p2align 4
.Ltl:
    vmovsd  (%rbx), %xmm0           /* a = A[i][j]                      */
    vmovsd  (%r12), %xmm1           /* p[j]                             */
    vmulsd  %xmm0, %xmm1, %xmm1     /* a * p[j]                         */
    vaddsd  %xmm1, %xmm6, %xmm6     /* scalar acc += a*p[j]             */
    vmulsd  %xmm5, %xmm0, %xmm0     /* a * r[i]                         */
    vmovsd  (%r13), %xmm2           /* s[j]                             */
    vaddsd  %xmm0, %xmm2, %xmm2     /* s[j] += a*r[i]                   */
    vmovsd  %xmm2, (%r13)
    addq    $8, %rbx
    addq    $8, %r12
    addq    $8, %r13
    decl    %r15d
    jnz     .Ltl

    /* --- reduce vector accumulator into scalar acc, store q[i] --- */
.Lreduce:
    vextractf128 $1, %ymm2, %xmm1   /* xmm1 = lanes 2,3                 */
    vaddpd  %xmm2, %xmm1, %xmm1     /* xmm1 = {l0+l2, l1+l3}            */
    vunpckhpd %xmm1, %xmm1, %xmm2   /* xmm2 = lane1 of xmm1             */
    vaddsd  %xmm1, %xmm6, %xmm6     /* += l0+l2                         */
    vaddsd  %xmm2, %xmm6, %xmm6     /* += l1+l3                         */
    vmovsd  %xmm6, (%r8)            /* q[i]                             */
    addq    $8, %r8

    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lrow

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   bicg, .-bicg
