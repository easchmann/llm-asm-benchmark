/* call-id: 443815 */
/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   s[0..m-1] = A^T * r        (A is n x m, row-major)
 *   q[0..n-1] = A   * p
 *
 * Reference scalar form:
 *   for (j = 0; j < m; j++) s[j] = 0;
 *   for (i = 0; i < n; i++) {
 *       q[i] = 0;
 *       for (j = 0; j < m; j++) {
 *           s[j] += r[i] * A[i*m + j];
 *           q[i] += A[i*m + j] * p[j];
 *       }
 *   }
 *
 * Registers:
 *   rdi = m            rsi = remaining rows (n)
 *   rdx = A row base   rcx = s
 *   r8  = q (walks)    r9  = p
 *   r10 = r (walks)    r11 = m & ~7      rbx = m & ~3
 *   rax = j
 */

    .text
    .globl  bicg
    .type   bicg, @function
    .p2align 4
bicg:
    pushq   %rbx
    movq    16(%rsp), %r10          /* r (7th argument, on the stack) */

    testq   %rsi, %rsi
    jle     .Lret                   /* nothing to do if n <= 0      */

    /* ---- s[0..m-1] = 0 ---- */
    testq   %rdi, %rdi
    jle     .Lmasks
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lzero:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lzero

.Lmasks:
    movq    %rdi, %r11
    andq    $-8, %r11               /* m rounded down to multiple of 8 */
    movq    %rdi, %rbx
    andq    $-4, %rbx               /* m rounded down to multiple of 4 */

    /* ================= row loop ================= */
    .p2align 4
.Lrow:
    vbroadcastsd (%r10), %ymm15     /* r[i] in all lanes */
    vxorpd  %ymm13, %ymm13, %ymm13  /* q accumulator 0 */
    vxorpd  %ymm14, %ymm14, %ymm14  /* q accumulator 1 */
    xorl    %eax, %eax

    cmpq    %r11, %rax
    jae     .Lmid

    /* ---- 8 doubles per iteration ---- */
    .p2align 4
.Lby8:
    vmovupd (%rdx,%rax,8), %ymm0
    vmovupd 32(%rdx,%rax,8), %ymm1

    vmulpd  %ymm15, %ymm0, %ymm2            /* r[i]*A */
    vmulpd  %ymm15, %ymm1, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2     /* s += ...  */
    vaddpd  32(%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm2, (%rcx,%rax,8)
    vmovupd %ymm3, 32(%rcx,%rax,8)

    vmulpd  (%r9,%rax,8), %ymm0, %ymm0      /* A*p */
    vmulpd  32(%r9,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm0, %ymm13, %ymm13
    vaddpd  %ymm1, %ymm14, %ymm14

    addq    $8, %rax
    cmpq    %r11, %rax
    jb      .Lby8

.Lmid:
    vaddpd  %ymm14, %ymm13, %ymm13

    cmpq    %rbx, %rax
    jae     .Lhsum

    /* ---- 4 doubles per iteration ---- */
    .p2align 4
.Lby4:
    vmovupd (%rdx,%rax,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm2
    vaddpd  (%rcx,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm13, %ymm13
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lby4

.Lhsum:
    /* horizontal sum of ymm13 -> xmm13 (scalar) */
    vextractf128 $1, %ymm13, %xmm0
    vaddpd  %xmm0, %xmm13, %xmm13
    vunpckhpd %xmm13, %xmm13, %xmm0
    vaddsd  %xmm0, %xmm13, %xmm13

    cmpq    %rdi, %rax
    jae     .Lstore

    /* ---- scalar remainder (0..3 elements) ---- */
    .p2align 4
.Lby1:
    vmovsd  (%rdx,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm13, %xmm13
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lby1

.Lstore:
    vmovsd  %xmm13, (%r8)           /* q[i] */
    addq    $8, %r8
    addq    $8, %r10
    leaq    (%rdx,%rdi,8), %rdx     /* next row of A */
    decq    %rsi
    jnz     .Lrow

    vzeroupper
.Lret:
    popq    %rbx
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
