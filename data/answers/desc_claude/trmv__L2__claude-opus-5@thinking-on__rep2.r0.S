/* call-id: 200928
 * void trmv(long n, const double *L, const double *x, double *y)
 * y = L*x, L lower triangular (row-major, n x n), strict upper part ignored.
 *
 * y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
 *
 * Args: rdi = n, rsi = L, rdx = x, rcx = y
 */

        .text
        .globl  trmv
        .type   trmv, @function
trmv:
        test    %rdi, %rdi
        jle     .Ldone

        xorq    %r8, %r8                /* i = 0 */
        movq    %rsi, %r9               /* row = L + i*n*8 */

.Lrow:
        leaq    1(%r8), %r10            /* len = i + 1 */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        xorq    %rax, %rax              /* j = 0 */

        /* ---- main loop: 8 elements per iteration ---- */
        movq    %r10, %r11
        andq    $-8, %r11               /* len8 = len & ~7 */
        jz      .Lv4
.Lv8:
        vmovupd (%r9,%rax,8), %ymm1
        vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%r9,%rax,8), %ymm3
        vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Lv8

.Lv4:
        vaddpd  %ymm2, %ymm0, %ymm0

        /* ---- at most one block of 4 remains ---- */
        movq    %r10, %r11
        andq    $-4, %r11               /* len4 = len & ~3 */
        cmpq    %r11, %rax
        jae     .Lhsum
        vmovupd (%r9,%rax,8), %ymm1
        vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rax

.Lhsum:
        /* horizontal sum of ymm0 into xmm0 (scalar low lane) */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* ---- scalar tail: j = rax .. len-1 ---- */
.Ltail:
        cmpq    %r10, %rax
        jae     .Lstore
        vmovsd  (%r9,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)

        leaq    (%r9,%rdi,8), %r9       /* row += n doubles */
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow

        vzeroupper
.Ldone:
        ret
        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
