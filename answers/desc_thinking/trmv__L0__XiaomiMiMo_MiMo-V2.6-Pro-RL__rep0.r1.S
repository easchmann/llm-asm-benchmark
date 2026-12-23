/*
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * Lower triangular matrix-vector product:  L is n x n, row-major, only the
 * entries with j <= i are part of the matrix and only those are read.
 *
 * System V AMD64 ABI:  %rdi = n, %rsi = L, %rdx = x, %rcx = y
 *
 * (fixed: all register names are written with the required '%' prefix and
 *  all immediates with '$')
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        movq    %rdi, %r10            /* r10 = n                */
        shlq    $3, %r10              /* r10 = 8*n = row stride */
        xorq    %r8, %r8              /* r8  = i = 0            */

        .p2align 5
.Lrow:
        leaq    1(%r8), %r9           /* r9 = i+1 = length of this dot product */
        xorq    %rax, %rax            /* rax = byte offset into row / x       */

        cmpq    $4, %r9
        jb      .Lsmall

        /* r11 = number of 4-element vectors, r9 = number of trailing scalars */
        movq    %r9, %r11
        shrq    $2, %r11
        andq    $3, %r9

        vxorpd  %ymm0, %ymm0, %ymm0          /* accumulator 0 */
        vxorpd  %ymm1, %ymm1, %ymm1          /* accumulator 1 */

        testq   $1, %r11
        jz      .Lpair_check

        /* peel one vector so the pair loop always runs an even count */
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rax
        decq    %r11

.Lpair_check:
        testq   %r11, %r11
        jz      .Lreduce

        .p2align 5
.Lpair_loop:
        vmovupd (%rsi,%rax), %ymm2
        vmovupd (%rdx,%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rsi,%rax), %ymm2
        vmovupd 32(%rdx,%rax), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    $64, %rax
        subq    $2, %r11
        jnz     .Lpair_loop

.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0
        vextractf128    $1, %ymm0, %xmm1
        vaddpd          %xmm1, %xmm0, %xmm0
        vunpckhpd       %xmm0, %xmm0, %xmm1
        vaddsd          %xmm1, %xmm0, %xmm0
        jmp     .Ltail

.Lsmall:
        vxorpd  %xmm0, %xmm0, %xmm0

.Ltail:
        testq   %r9, %r9
        jz      .Lstore

        .p2align 5
.Ltail_loop:
        vmovsd  (%rsi,%rax), %xmm2
        vmovsd  (%rdx,%rax), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rax
        decq    %r9
        jnz     .Ltail_loop

.Lstore:
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        addq    %r10, %rsi            /* advance L to next row */
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
