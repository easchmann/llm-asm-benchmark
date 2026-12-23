/* bicg: s = A^T * r, q = A * p
 *
 *   void bicg(long m, long n, const double *A, double *s, double *q,
 *             const double *p, const double *r)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 *
 *   A is n x m, row-major: A[i*m + j]
 *   s,p : m elements    q,r : n elements
 *
 * Single pass over A:  for each row i
 *       q[i]  = sum_j A[i][j]*p[j]
 *       s[j] += A[i][j]*r[i]
 *
 * Uses AVX only (no FMA, no AVX-512).
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .align  16
bicg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    32(%rsp), %r10          /* r  (ret addr + 3 pushes = 32)      */

    /* ---- s[0..m-1] = 0 ---------------------------------------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rax, %rax
.Lzero:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero

    /* ---- loop constants --------------------------------------------- */
    movq    %rdi, %rbx
    shlq    $3, %rbx                /* row stride in bytes = m*8          */
    movq    %rdi, %r12
    andq    $-8, %r12               /* m rounded down to multiple of 8    */
    movq    %rdi, %r13
    andq    $-4, %r13               /* m rounded down to multiple of 4    */
    movq    %rsi, %r11              /* row counter i = n                  */

    /* ================================================================= */
    .align  16
.Lrow:
    vbroadcastsd (%r10), %ymm15     /* ymm15 = r[i] in all lanes          */
    vxorpd  %xmm0, %xmm0, %xmm0     /* q accumulators                     */
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm8, %xmm8, %xmm8     /* scalar tail accumulator            */
    xorq    %rax, %rax

    testq   %r12, %r12
    jz      .L4test

    .align  16
.L8:
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd 32(%rdx,%rax,8), %ymm5

    vmulpd  (%r9,%rax,8), %ymm4, %ymm6
    vmulpd  32(%r9,%rax,8), %ymm5, %ymm7
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1

    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm4, (%rcx,%rax,8)
    vmovupd %ymm5, 32(%rcx,%rax,8)

    addq    $8, %rax
    cmpq    %r12, %rax
    jb      .L8

.L4test:
    cmpq    %r13, %rax
    jae     .L1test
.L4:
    vmovupd (%rdx,%rax,8), %ymm4
    vmulpd  (%r9,%rax,8), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .L4

.L1test:
    cmpq    %rdi, %rax
    jae     .Lrowend
.L1:
    vmovsd  (%rdx,%rax,8), %xmm4
    vmulsd  (%r9,%rax,8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L1

.Lrowend:
    /* horizontal sum of ymm0 + ymm1 (+ scalar tail) -> q[i] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)

    addq    $8, %r8                 /* next q element                     */
    addq    $8, %r10                /* next r element                     */
    addq    %rbx, %rdx              /* next row of A                      */
    decq    %r11
    jnz     .Lrow

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
