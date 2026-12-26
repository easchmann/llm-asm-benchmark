/* call-id: 948453 */
/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)
 *
 * x1[i] += sum_j A[i*n+j] * y_1[j]
 * x2[i] += sum_j A[j*n+i] * y_2[j]
 *
 * Fused: single pass over A, row-major order.
 *   for i:
 *     acc = 0
 *     yi  = y_2[i]
 *     for j:
 *       a      = A[i*n+j]
 *       acc   += a * y_1[j]
 *       x2[j] += a * yi
 *     x1[i] += acc
 *
 * Registers (SysV):
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        testq   %rdi, %rdi
        jle     .Ldone

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r10              /* r10 = n                        */
        movq    %r9,  %r11              /* r11 = A row pointer            */
        xorq    %r12, %r12              /* r12 = i                        */

        leaq    (,%r10,8), %r13         /* r13 = n*8  (row stride bytes)  */

        /* j-loop trip counts for the unrolled-by-16 main body */
        movq    %r10, %r14
        andq    $-16, %r14              /* r14 = n & ~15  (vector limit)  */

.Lrow:
        /* yi = y_2[i], broadcast to ymm15 */
        vbroadcastsd    (%r8,%r12,8), %ymm15

        vxorpd  %xmm0, %xmm0, %xmm0     /* acc0..acc3 = 0 */
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        xorq    %rbx, %rbx              /* rbx = j */
        testq   %r14, %r14
        je      .Ltail_setup

/* ---- main j loop: 16 doubles (4 x ymm) per iteration ---- */
        .p2align 4
.Lvec16:
        vmovupd   (%r11,%rbx,8), %ymm4
        vmovupd 32(%r11,%rbx,8), %ymm5
        vmovupd 64(%r11,%rbx,8), %ymm6
        vmovupd 96(%r11,%rbx,8), %ymm7

        /* acc += A[i][j..] * y_1[j..] */
        vmovupd   (%rcx,%rbx,8), %ymm8
        vmovupd 32(%rcx,%rbx,8), %ymm9
        vmovupd 64(%rcx,%rbx,8), %ymm10
        vmovupd 96(%rcx,%rbx,8), %ymm11

        vmulpd  %ymm8,  %ymm4, %ymm8
        vmulpd  %ymm9,  %ymm5, %ymm9
        vmulpd  %ymm10, %ymm6, %ymm10
        vmulpd  %ymm11, %ymm7, %ymm11

        vaddpd  %ymm8,  %ymm0, %ymm0
        vaddpd  %ymm9,  %ymm1, %ymm1
        vaddpd  %ymm10, %ymm2, %ymm2
        vaddpd  %ymm11, %ymm3, %ymm3

        /* x2[j..] += A[i][j..] * yi */
        vmulpd  %ymm15, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7

        vaddpd    (%rdx,%rbx,8), %ymm4, %ymm4
        vaddpd  32(%rdx,%rbx,8), %ymm5, %ymm5
        vaddpd  64(%rdx,%rbx,8), %ymm6, %ymm6
        vaddpd  96(%rdx,%rbx,8), %ymm7, %ymm7

        vmovupd %ymm4,   (%rdx,%rbx,8)
        vmovupd %ymm5, 32(%rdx,%rbx,8)
        vmovupd %ymm6, 64(%rdx,%rbx,8)
        vmovupd %ymm7, 96(%rdx,%rbx,8)

        addq    $16, %rbx
        cmpq    %r14, %rbx
        jb      .Lvec16

.Ltail_setup:
        /* horizontal-reduce acc0..acc3 into xmm0 (scalar) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = scalar acc */

        /* ---- 4-wide tail ---- */
        movq    %r10, %r15
        andq    $-4, %r15               /* r15 = n & ~3 */
        cmpq    %r15, %rbx
        jae     .Lscalar_tail

        .p2align 4
.Lvec4:
        vmovupd (%r11,%rbx,8), %ymm4
        vmovupd (%rcx,%rbx,8), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm8

        /* horizontal add of ymm8 into scalar acc */
        vextractf128 $1, %ymm8, %xmm9
        vaddpd  %xmm9, %xmm8, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0

        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  (%rdx,%rbx,8), %ymm4, %ymm4
        vmovupd %ymm4, (%rdx,%rbx,8)

        addq    $4, %rbx
        cmpq    %r15, %rbx
        jb      .Lvec4

.Lscalar_tail:
        cmpq    %r10, %rbx
        jae     .Lrow_store

        .p2align 4
.Lscalar:
        vmovsd  (%r11,%rbx,8), %xmm4    /* a = A[i][j] */
        vmovsd  (%rcx,%rbx,8), %xmm8    /* y_1[j]      */
        vmulsd  %xmm4, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0

        vmulsd  %xmm15, %xmm4, %xmm4    /* a * yi      */
        vaddsd  (%rdx,%rbx,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%rbx,8)

        incq    %rbx
        cmpq    %r10, %rbx
        jb      .Lscalar

.Lrow_store:
        /* x1[i] += acc */
        vaddsd  (%rsi,%r12,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%r12,8)

        addq    %r13, %r11              /* A += n (next row) */
        incq    %r12
        cmpq    %r10, %r12
        jb      .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
.Ldone:
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
