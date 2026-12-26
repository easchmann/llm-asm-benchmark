/* combo_matvec: out = a1 * (P * xv) + b2 * (Q * xv)
 *
 * void combo_matvec(double *out,       // rdi
 *                   const double *Q,   // rsi
 *                   double b2,         // xmm0
 *                   long n,            // rdx
 *                   double *work,      // rcx  (unused: scratch only)
 *                   const double *P,   // r8
 *                   double a1,         // xmm1
 *                   const double *xv)  // r9
 *
 * P and Q are n x n column-major: (i,j) at j*n + i.
 *
 * Strategy: row blocking.  For a block of rows we keep the partial
 * dot products for both matrices in YMM registers and sweep over all
 * columns j, loading the (contiguous) 4/8 doubles of each column that
 * belong to the block.  Each matrix is therefore read exactly once and
 * no intermediate vector has to be written to memory.
 */

        .text
        .globl  combo_matvec
        .type   combo_matvec, @function
combo_matvec:
        pushq   %r12
        pushq   %r13

        testq   %rdx, %rdx
        jle     .Lret                   /* n <= 0 : nothing to do */

        vbroadcastsd %xmm1, %ymm14      /* a1 in all lanes */
        vbroadcastsd %xmm0, %ymm15      /* b2 in all lanes */

        xorq    %rax, %rax              /* i = 0 */
        movq    %rdx, %r10
        andq    $-8, %r10               /* n & ~7 */

/* ---------------- blocks of 8 rows ---------------- */
.Lblk8:
        cmpq    %r10, %rax
        jge     .Lblk4_init

        vxorpd  %ymm0, %ymm0, %ymm0     /* accP[0..3] */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accP[4..7] */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accQ[0..3] */
        vxorpd  %ymm3, %ymm3, %ymm3     /* accQ[4..7] */

        leaq    (%r8,%rax,8), %r11      /* &P[0*n + i] */
        leaq    (%rsi,%rax,8), %r12     /* &Q[0*n + i] */
        xorq    %r13, %r13              /* j = 0 */
.Lj8:
        vbroadcastsd (%r9,%r13,8), %ymm4        /* xv[j] */

        vmovupd (%r11), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vmovupd 32(%r11), %ymm6
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd (%r12), %ymm7
        vmulpd  %ymm4, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        vmovupd 32(%r12), %ymm8
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3

        leaq    (%r11,%rdx,8), %r11     /* next column of P */
        leaq    (%r12,%rdx,8), %r12     /* next column of Q */
        incq    %r13
        cmpq    %rdx, %r13
        jl      .Lj8

        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)

        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rdi,%rax,8)

        addq    $8, %rax
        jmp     .Lblk8

/* ---------------- one block of 4 rows ---------------- */
.Lblk4_init:
        movq    %rdx, %r10
        andq    $-4, %r10               /* n & ~3 */
.Lblk4:
        cmpq    %r10, %rax
        jge     .Lblk1

        vxorpd  %ymm0, %ymm0, %ymm0     /* accP */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accQ */

        leaq    (%r8,%rax,8), %r11
        leaq    (%rsi,%rax,8), %r12
        xorq    %r13, %r13
.Lj4:
        vbroadcastsd (%r9,%r13,8), %ymm4

        vmovupd (%r11), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vmovupd (%r12), %ymm7
        vmulpd  %ymm4, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2

        leaq    (%r11,%rdx,8), %r11
        leaq    (%r12,%rdx,8), %r12
        incq    %r13
        cmpq    %rdx, %r13
        jl      .Lj4

        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)

        addq    $4, %rax
        jmp     .Lblk4

/* ---------------- remaining rows, one at a time ---------------- */
.Lblk1:
        cmpq    %rdx, %rax
        jge     .Ldone

        vxorpd  %xmm0, %xmm0, %xmm0     /* accP */
        vxorpd  %xmm2, %xmm2, %xmm2     /* accQ */

        leaq    (%r8,%rax,8), %r11
        leaq    (%rsi,%rax,8), %r12
        xorq    %r13, %r13
.Lj1:
        vmovsd  (%r9,%r13,8), %xmm4

        vmovsd  (%r11), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        vmovsd  (%r12), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2

        leaq    (%r11,%rdx,8), %r11
        leaq    (%r12,%rdx,8), %r12
        incq    %r13
        cmpq    %rdx, %r13
        jl      .Lj1

        vmulsd  %xmm14, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)

        incq    %rax
        jmp     .Lblk1

.Ldone:
        vzeroupper
.Lret:
        popq    %r13
        popq    %r12
        ret

        .size   combo_matvec, .-combo_matvec
        .section .note.GNU-stack,"",@progbits
