/* gemver: x86-64 (SysV) AVX implementation
 *
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 *   A  = A + u1*v1' + u2*v2'
 *   x  = x + beta * A' * y + z
 *   w  = w + alpha * A * x
 *
 * Register map (after prologue):
 *   rdi = n            rsi = A (base)
 *   rdx = u1           rcx = v1
 *   r8  = u2           r9  = v2
 *   r12 = w            r13 = x
 *   r14 = y            r15 = z
 *   rbx = current row pointer      rbp = row stride in bytes (n*8)
 *   rax = row index    r10 = column index    r11 = loop bound
 *
 * Stack frame (56 bytes):
 *   0(%rsp)  = alpha
 *   8(%rsp)  = beta
 *  16(%rsp)  = n & ~7   (n8)
 *  24(%rsp)  = n & ~3   (n4)
 *  32(%rsp)  = n & ~15  (n16)
 *
 * The first two phases (rank-2 update of A, and the beta*A'*y accumulation
 * into x) are fused over the rows of A: row r is updated completely, then
 * immediately contributes  x[c] += (beta*A[r][c])*y[r]  for all c.  This is
 * exactly the order the scalar reference uses, while touching A only once.
 */

    .text
    .globl  gemver
    .type   gemver,@function
gemver:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    56(%rsp), %r12          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    subq    $56, %rsp

    vmovsd  %xmm0, (%rsp)           /* alpha */
    vmovsd  %xmm1, 8(%rsp)          /* beta  */

    movq    %rdi, %r11
    andq    $-8, %r11
    movq    %r11, 16(%rsp)          /* n8  */
    movq    %rdi, %r11
    andq    $-4, %r11
    movq    %r11, 24(%rsp)          /* n4  */
    movq    %rdi, %r11
    andq    $-16, %r11
    movq    %r11, 32(%rsp)          /* n16 */

    leaq    0(,%rdi,8), %rbp        /* row stride in bytes */

/* ------------------------------------------------------------------ */
/* Phase 1 (fused):  A += u1*v1' + u2*v2' ;  x += beta*A'*y           */
/* ------------------------------------------------------------------ */
    vbroadcastsd 8(%rsp), %ymm14    /* beta */
    movq    %rsi, %rbx              /* row pointer = A */
    xorq    %rax, %rax              /* r = 0 */

.L1row:
    vbroadcastsd (%rdx,%rax,8), %ymm0    /* u1[r] */
    vbroadcastsd (%r8,%rax,8),  %ymm1    /* u2[r] */
    vbroadcastsd (%r14,%rax,8), %ymm15   /* y[r]  */

    xorq    %r10, %r10
    movq    16(%rsp), %r11          /* n8 */

.L1j8:
    cmpq    %r11, %r10
    jae     .L1j4pre

    vmovupd (%rbx,%r10,8), %ymm2
    vmovupd 32(%rbx,%r10,8), %ymm3
    vmovupd (%rcx,%r10,8), %ymm4
    vmovupd 32(%rcx,%r10,8), %ymm5
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd (%r9,%r10,8), %ymm4
    vmovupd 32(%r9,%r10,8), %ymm5
    vmulpd  %ymm1, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm2, (%rbx,%r10,8)
    vmovupd %ymm3, 32(%rbx,%r10,8)

    vmulpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm14, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  (%r13,%r10,8), %ymm2, %ymm2
    vaddpd  32(%r13,%r10,8), %ymm3, %ymm3
    vmovupd %ymm2, (%r13,%r10,8)
    vmovupd %ymm3, 32(%r13,%r10,8)

    addq    $8, %r10
    jmp     .L1j8

.L1j4pre:
    movq    24(%rsp), %r11          /* n4 */
.L1j4:
    cmpq    %r11, %r10
    jae     .L1j1

    vmovupd (%rbx,%r10,8), %ymm2
    vmovupd (%rcx,%r10,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%r9,%r10,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%r10,8)

    vmulpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  (%r13,%r10,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r10,8)

    addq    $4, %r10
    jmp     .L1j4

.L1j1:
    cmpq    %rdi, %r10
    jae     .L1rowend

    vmovsd  (%rbx,%r10,8), %xmm2
    vmovsd  (%rcx,%r10,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  (%r9,%r10,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%r10,8)

    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  (%r13,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r10,8)

    incq    %r10
    jmp     .L1j1

.L1rowend:
    addq    %rbp, %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L1row

/* ------------------------------------------------------------------ */
/* Phase 2:  x += z                                                   */
/* ------------------------------------------------------------------ */
    xorq    %rax, %rax
    movq    24(%rsp), %r11          /* n4 */
.L2v:
    cmpq    %r11, %rax
    jae     .L2s
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  (%r15,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L2v
.L2s:
    cmpq    %rdi, %rax
    jae     .L3init
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  (%r15,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L2s

/* ------------------------------------------------------------------ */
/* Phase 3:  w += alpha * A * x                                       */
/* ------------------------------------------------------------------ */
.L3init:
    vbroadcastsd (%rsp), %ymm14     /* alpha */
    movq    %rsi, %rbx
    xorq    %rax, %rax

.L3row:
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    xorq    %r10, %r10
    movq    32(%rsp), %r11          /* n16 */

.L3j16:
    cmpq    %r11, %r10
    jae     .L3j16e

    vmovupd (%rbx,%r10,8), %ymm0
    vmovupd 32(%rbx,%r10,8), %ymm1
    vmovupd 64(%rbx,%r10,8), %ymm2
    vmovupd 96(%rbx,%r10,8), %ymm3
    vmulpd  (%r13,%r10,8), %ymm0, %ymm0
    vmulpd  32(%r13,%r10,8), %ymm1, %ymm1
    vmulpd  64(%r13,%r10,8), %ymm2, %ymm2
    vmulpd  96(%r13,%r10,8), %ymm3, %ymm3
    vaddpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm1, %ymm5, %ymm5
    vaddpd  %ymm2, %ymm6, %ymm6
    vaddpd  %ymm3, %ymm7, %ymm7

    addq    $16, %r10
    jmp     .L3j16

.L3j16e:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    movq    24(%rsp), %r11          /* n4 */
.L3j4:
    cmpq    %r11, %r10
    jae     .L3j4e
    vmovupd (%rbx,%r10,8), %ymm0
    vmulpd  (%r13,%r10,8), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    jmp     .L3j4

.L3j4e:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

.L3j1:
    cmpq    %rdi, %r10
    jae     .L3fin
    vmovsd  (%rbx,%r10,8), %xmm0
    vmulsd  (%r13,%r10,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %r10
    jmp     .L3j1

.L3fin:
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)

    addq    %rbp, %rbx
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L3row

/* ------------------------------------------------------------------ */
    vzeroupper
    addq    $56, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
