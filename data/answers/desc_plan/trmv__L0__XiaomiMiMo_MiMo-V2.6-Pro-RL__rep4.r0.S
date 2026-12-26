/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 * y[i] = sum_{j=0..i} L[i*n + j] * x[j],  i = 0..n-1
 * L is n x n row-major; only the lower triangle (j <= i) is read.
 *
 * System V AMD64:  rdi = n, rsi = L, rdx = x, rcx = y
 * Leaf function: no calls, no stack usage, only caller-saved registers.
 * ISA: SSE2 / AVX / AVX2 (no FMA, no AVX-512).
 */

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        .cfi_startproc

        leaq    (,%rdi,8), %r8          /* r8 = 8*n = one row of L in bytes */
        xorl    %eax, %eax              /* rax = i = 0 */

.Lrow:
        leaq    1(%rax), %r9            /* r9  = i + 1 = elements still to do */
        movq    %rsi, %r10              /* r10 -> L[i*n + j]  (walking) */
        movq    %rdx, %r11              /* r11 -> x[j]        (walking) */

        vxorpd  %ymm0, %ymm0, %ymm0     /* accA = 0 (4 lanes) */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accB = 0 (4 lanes) */
        vxorpd  %xmm7, %xmm7, %xmm7     /* tail accumulator = 0 */

        cmpq    $8, %r9
        jb      .Ltail_start            /* row shorter than 8 -> scalar only */

/* ---- vector phase: 8 doubles (2 x 4) per iteration ------------------- */
.Lvec:
        vmovupd (%r10), %ymm2           /* L[i,j .. j+3]  */
        vmovupd 32(%r10), %ymm3         /* L[i,j+4..j+7]  */
        vmovupd (%r11), %ymm4           /* x[j .. j+3]    */
        vmovupd 32(%r11), %ymm5         /* x[j+4..j+7]    */
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r10
        addq    $64, %r11
        subq    $8, %r9
        cmpq    $8, %r9
        jae     .Lvec

/* ---- scalar tail: 0..7 elements (never 8: would read j > i) --------- */
.Ltail_start:
        testq   %r9, %r9
        jz      .Lreduce

.Ltail:
        vmovsd  (%r10), %xmm8
        vmulsd  (%r11), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        addq    $8, %r10
        addq    $8, %r11
        decq    %r9
        jnz     .Ltail

/* ---- horizontal reduction and store of y[i] ------------------------- */
.Lreduce:
        vaddpd      %ymm1, %ymm0, %ymm0         /* 4 lanes */
        vextractf128 $1, %ymm0, %xmm2           /* high 128 -> low 128 */
        vaddpd      %xmm2, %xmm0, %xmm0         /* 2 lanes */
        vpermilpd   $1, %xmm0, %xmm2            /* swap the two lanes */
        vaddpd      %xmm2, %xmm0, %xmm0         /* 1 lane  = full sum */
        vaddsd      %xmm7, %xmm0, %xmm0         /* add the tail sum */
        vmovsd      %xmm0, (%rcx)               /* y[i] = ... */

/* ---- next row ------------------------------------------------------- */
        addq    %r8, %rsi               /* next row base of L (stride 8*n) */
        addq    $8, %rcx                /* &y[i+1] */
        incq    %rax                    /* i++ */
        cmpq    %rdi, %rax
        jb      .Lrow

        vzeroupper
        ret

        .cfi_endproc
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
