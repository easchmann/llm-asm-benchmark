/* call-id: 356991 */
/* void trmv(long n, const double *L, const double *x, double *y)
 *   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
 *
 * System V AMD64:
 *   rdi = n, rsi = L, rdx = x, rcx = y
 *
 * Uses AVX only (no FMA, no AVX-512).
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .align  16
trmv:
        testq   %rdi, %rdi
        jle     .Ldone                  /* n <= 0 : nothing to do */

        xorl    %r8d, %r8d              /* i = 0 */
        movq    %rsi, %r9               /* row = L (points at L + i*n) */

        .align  16
.Lrow:
        leaq    1(%r8), %r10            /* len = i + 1 */

        /* four independent accumulators (VEX xorpd also clears upper lane) */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        xorl    %r11d, %r11d            /* j = 0 */

        movq    %r10, %rax
        andq    $-16, %rax              /* len rounded down to 16 */
        jz      .Lv4setup

        .align  16
.Lv16:
        vmovupd (%r9,%r11,8),   %ymm4
        vmovupd 32(%r9,%r11,8), %ymm5
        vmovupd 64(%r9,%r11,8), %ymm6
        vmovupd 96(%r9,%r11,8), %ymm7
        vmulpd  (%rdx,%r11,8),   %ymm4, %ymm4
        vmulpd  32(%rdx,%r11,8), %ymm5, %ymm5
        vmulpd  64(%rdx,%r11,8), %ymm6, %ymm6
        vmulpd  96(%rdx,%r11,8), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $16, %r11
        cmpq    %rax, %r11
        jb      .Lv16

.Lv4setup:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        movq    %r10, %rax
        andq    $-4, %rax               /* len rounded down to 4 */
        cmpq    %rax, %r11
        jae     .Lhsum

        .align  16
.Lv4:
        vmovupd (%r9,%r11,8), %ymm4
        vmulpd  (%rdx,%r11,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lv4

.Lhsum:
        /* horizontal sum of ymm0 into xmm0 (scalar low) */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        /* remaining 0..3 elements, scalar */
        cmpq    %r10, %r11
        jae     .Lstore

.Lscal:
        vmovsd  (%r9,%r11,8), %xmm4
        vmulsd  (%rdx,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $1, %r11
        cmpq    %r10, %r11
        jb      .Lscal

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)

        addq    $1, %r8
        leaq    (%r9,%rdi,8), %r9       /* row += n doubles */
        cmpq    %rdi, %r8
        jb      .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
