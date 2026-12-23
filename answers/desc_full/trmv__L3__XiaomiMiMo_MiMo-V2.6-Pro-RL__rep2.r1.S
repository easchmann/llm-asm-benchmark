/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]      for i = 0 .. n-1
 *
 * L is a row-major n x n matrix; only the lower triangle (j <= i, including
 * the diagonal) is used, all other entries are ignored.  Vectorized with AVX
 * (256-bit, 4 doubles per register), four accumulators per row, scalar tail.
 *
 * System V AMD64 ABI:
 *   %rdi = n , %rsi = L , %rdx = x , %rcx = y
 *
 * Only caller-saved registers are used, no stack, no calls.
 */

        .text
        .globl  trmv
        .type   trmv,@function
        .p2align 5
trmv:
        testq   %rdi, %rdi              /* n >= 1 is guaranteed, but be safe */
        jle     .Lexit

        movq    %rdi, %r11
        shlq    $3, %r11                /* %r11 = n*8 = bytes per matrix row */
        movq    %rsi, %r8               /* %r8  = start of current row of L  */
        movq    %rdx, %r9               /* %r9  = base of x                  */
        xorl    %r10d, %r10d            /* %r10 = row index i                */

        .p2align 4
.Lrow:
        leaq    1(%r10), %rax           /* dot length for this row = i+1     */
        movq    %r8, %rsi               /* %rsi = read pointer into L        */
        movq    %r9, %rdx               /* %rdx = read pointer into x        */

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4 accumulators x 4 lanes each     */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        cmpq    $16, %rax               /* enough for a big block?           */
        jb      .Llt16

        .p2align 4
.Lblk16:                                /* 16 elements per iteration         */
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd 64(%rsi), %ymm6
        vmovupd 96(%rsi), %ymm7
        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm5, %ymm5
        vmulpd  64(%rdx), %ymm6, %ymm6
        vmulpd  96(%rdx), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rax
        cmpq    $16, %rax
        jae     .Lblk16

.Llt16:
        cmpq    $8, %rax                /* 8 elements                        */
        jb      .Llt8
        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmulpd  (%rdx), %ymm4, %ymm4
        vmulpd  32(%rdx), %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rax

.Llt8:
        cmpq    $4, %rax                /* 4 elements                        */
        jb      .Lscalar
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rax

.Lscalar:                               /* remaining 0..3 elements           */
        vxorpd  %xmm8, %xmm8, %xmm8
        testq   %rax, %rax
        jz      .Lreduce
.Lsc_loop:
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lsc_loop

.Lreduce:                               /* horizontal sum of all accumulators */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0     /* scalar remainder                  */
        vmovsd  %xmm0, (%rcx)           /* y[i] = result                     */

        addq    %r11, %r8               /* next row of L                     */
        addq    $8, %rcx                /* next element of y                 */
        incq    %r10                    /* i++                               */
        cmpq    %rdi, %r10
        jb      .Lrow

.Lexit:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
