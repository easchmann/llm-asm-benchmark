/* bicg: s = A^T * r (accumulated), q = A * p
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * A is n x m, row major.  s,p have m elements; q,r have n elements.
 */

    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r15          /* r pointer (7th arg) */

/* ---------------- s[0..m-1] = 0 ---------------- */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rax
    andq    $-4, %rax               /* m rounded down to multiple of 4 */
    xorq    %rbx, %rbx
.Lzero4:
    cmpq    %rax, %rbx
    jae     .Lzero1
    vmovupd %ymm0, (%rcx,%rbx,8)
    addq    $4, %rbx
    jmp     .Lzero4
.Lzero1:
    cmpq    %rdi, %rbx
    jae     .Lzerodone
    vmovsd  %xmm0, (%rcx,%rbx,8)
    incq    %rbx
    jmp     .Lzero1
.Lzerodone:

    movq    %rdi, %r12
    andq    $-8, %r12               /* m8 = m & ~7  */
    movq    %rdi, %r13
    andq    $-4, %r13               /* m4 = m & ~3  */
    movq    %rdi, %r14
    shlq    $3, %r14                /* row stride in bytes = m*8 */

    movq    %rsi, %rbp
    andq    $-2, %rbp               /* n2 = n & ~1  */
    xorq    %r10, %r10              /* i = 0 */

/* ================ two rows at a time ================ */
.Lrow2:
    cmpq    %rbp, %r10
    jae     .Lrow1

    vbroadcastsd (%r15,%r10,8), %ymm0       /* r[i]   */
    vbroadcastsd 8(%r15,%r10,8), %ymm1      /* r[i+1] */
    vxorpd  %ymm2, %ymm2, %ymm2             /* q[i]   acc a */
    vxorpd  %ymm3, %ymm3, %ymm3             /* q[i]   acc b */
    vxorpd  %ymm4, %ymm4, %ymm4             /* q[i+1] acc a */
    vxorpd  %ymm5, %ymm5, %ymm5             /* q[i+1] acc b */
    leaq    (%rdx,%r14), %r11               /* pointer to row i+1 */
    xorq    %rbx, %rbx

.L2j8:
    cmpq    %r12, %rbx
    jae     .L2j4
    vmovupd (%rdx,%rbx,8), %ymm6
    vmovupd 32(%rdx,%rbx,8), %ymm7
    vmovupd (%r11,%rbx,8), %ymm8
    vmovupd 32(%r11,%rbx,8), %ymm9
    vmovupd (%rcx,%rbx,8), %ymm10
    vmovupd 32(%rcx,%rbx,8), %ymm11
    /* s += r[i]*A0 ; then s += r[i+1]*A1  (same order as reference) */
    vmulpd  %ymm0, %ymm6, %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vmulpd  %ymm0, %ymm7, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vmulpd  %ymm1, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vmulpd  %ymm1, %ymm9, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vmovupd %ymm10, (%rcx,%rbx,8)
    vmovupd %ymm11, 32(%rcx,%rbx,8)
    /* q accumulation */
    vmovupd (%r9,%rbx,8), %ymm13
    vmulpd  %ymm13, %ymm6, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm4, %ymm4
    vmovupd 32(%r9,%rbx,8), %ymm13
    vmulpd  %ymm13, %ymm7, %ymm12
    vaddpd  %ymm12, %ymm3, %ymm3
    vmulpd  %ymm13, %ymm9, %ymm12
    vaddpd  %ymm12, %ymm5, %ymm5
    addq    $8, %rbx
    jmp     .L2j8

.L2j4:
    cmpq    %r13, %rbx
    jae     .L2hsum
    vmovupd (%rdx,%rbx,8), %ymm6
    vmovupd (%r11,%rbx,8), %ymm8
    vmovupd (%rcx,%rbx,8), %ymm10
    vmulpd  %ymm0, %ymm6, %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vmulpd  %ymm1, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm10, %ymm10
    vmovupd %ymm10, (%rcx,%rbx,8)
    vmovupd (%r9,%rbx,8), %ymm13
    vmulpd  %ymm13, %ymm6, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm4, %ymm4
    addq    $4, %rbx
    jmp     .L2j4

.L2hsum:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

.L2jt:
    cmpq    %rdi, %rbx
    jae     .L2store
    vmovsd  (%rdx,%rbx,8), %xmm6
    vmovsd  (%r11,%rbx,8), %xmm8
    vmovsd  (%rcx,%rbx,8), %xmm10
    vmulsd  %xmm0, %xmm6, %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10
    vmulsd  %xmm1, %xmm8, %xmm12
    vaddsd  %xmm12, %xmm10, %xmm10
    vmovsd  %xmm10, (%rcx,%rbx,8)
    vmovsd  (%r9,%rbx,8), %xmm13
    vmulsd  %xmm13, %xmm6, %xmm12
    vaddsd  %xmm12, %xmm2, %xmm2
    vmulsd  %xmm13, %xmm8, %xmm12
    vaddsd  %xmm12, %xmm4, %xmm4
    incq    %rbx
    jmp     .L2jt

.L2store:
    vmovsd  %xmm2, (%r8,%r10,8)
    vmovsd  %xmm4, 8(%r8,%r10,8)
    leaq    (%rdx,%r14,2), %rdx
    addq    $2, %r10
    jmp     .Lrow2

/* ================ leftover single row ================ */
.Lrow1:
    cmpq    %rsi, %r10
    jae     .Ldone

    vbroadcastsd (%r15,%r10,8), %ymm0
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rbx, %rbx

.L1j8:
    cmpq    %r12, %rbx
    jae     .L1j4
    vmovupd (%rdx,%rbx,8), %ymm6
    vmovupd 32(%rdx,%rbx,8), %ymm7
    vmulpd  %ymm0, %ymm6, %ymm12
    vaddpd  (%rcx,%rbx,8), %ymm12, %ymm10
    vmulpd  %ymm0, %ymm7, %ymm12
    vaddpd  32(%rcx,%rbx,8), %ymm12, %ymm11
    vmovupd %ymm10, (%rcx,%rbx,8)
    vmovupd %ymm11, 32(%rcx,%rbx,8)
    vmulpd  (%r9,%rbx,8), %ymm6, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    vmulpd  32(%r9,%rbx,8), %ymm7, %ymm12
    vaddpd  %ymm12, %ymm3, %ymm3
    addq    $8, %rbx
    jmp     .L1j8

.L1j4:
    cmpq    %r13, %rbx
    jae     .L1hsum
    vmovupd (%rdx,%rbx,8), %ymm6
    vmulpd  %ymm0, %ymm6, %ymm12
    vaddpd  (%rcx,%rbx,8), %ymm12, %ymm10
    vmovupd %ymm10, (%rcx,%rbx,8)
    vmulpd  (%r9,%rbx,8), %ymm6, %ymm12
    vaddpd  %ymm12, %ymm2, %ymm2
    addq    $4, %rbx
    jmp     .L1j4

.L1hsum:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.L1jt:
    cmpq    %rdi, %rbx
    jae     .L1store
    vmovsd  (%rdx,%rbx,8), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm12
    vaddsd  (%rcx,%rbx,8), %xmm12, %xmm10
    vmovsd  %xmm10, (%rcx,%rbx,8)
    vmulsd  (%r9,%rbx,8), %xmm6, %xmm12
    vaddsd  %xmm12, %xmm2, %xmm2
    incq    %rbx
    jmp     .L1jt

.L1store:
    vmovsd  %xmm2, (%r8,%r10,8)

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
