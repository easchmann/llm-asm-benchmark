/* trmv: y[i] = sum_{j=0..i} L[i][j] * x[j],  L row-major n x n, lower triangle only.
 *
 * System V ABI:  rdi = n, rsi = L, rdx = x, rcx = y
 * Only caller-saved registers are used; no stack frame, no calls.
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        xorl    %r8d, %r8d              /* i = 0 */
        movq    %rdi, %rax
        shlq    $3, %rax                /* rax = 8*n = row stride in bytes */

        .p2align 4
.Lrow:
        cmpq    %rdi, %r8               /* i < n ? */
        jge     .Ldone

        leaq    1(%r8), %r10            /* r10 = i + 1 = used entries in row i */
        movq    %r10, %r11
        andq    $-4, %r11               /* r11 = (i+1) & -4 : vectorized part */
        movq    %r11, %r12
        andq    $-8, %r12               /* r12 = (i+1) & -8 : 8-wide unroll */

        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = 0 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = 0 */
        xorl    %r9d, %r9d              /* j = 0 */

        testq   %r12, %r12
        jz      .Lvec4

        .p2align 4
.Lvec8:                                 /* 8 elements per iteration */
        vmovupd (%rsi,%r9,8), %ymm2
        vmulpd  (%rdx,%r9,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rsi,%r9,8), %ymm3
        vmulpd  32(%rdx,%r9,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %r9
        cmpq    %r12, %r9
        jb      .Lvec8

        .p2align 4
.Lvec4:                                 /* optional trailing block of 4 */
        cmpq    %r11, %r9
        jae     .Lreduce
        vmovupd (%rsi,%r9,8), %ymm2
        vmulpd  (%rdx,%r9,8), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r9

.Lreduce:                               /* horizontal sum of the vector part */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* low element = total sum */

        .p2align 4
.Lscalar:                               /* j = r11 .. i (never crosses diagonal) */
        cmpq    %r10, %r9
        jae     .Lstore
        vmovsd  (%rsi,%r9,8), %xmm1
        vmulsd  (%rdx,%r9,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %r9
        jmp     .Lscalar

.Lstore:
        vmovsd  %xmm0, (%rcx,%r8,8)     /* y[i] = sum */
        addq    %rax, %rsi              /* next row of L */
        incq    %r8                     /* i++ */
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
