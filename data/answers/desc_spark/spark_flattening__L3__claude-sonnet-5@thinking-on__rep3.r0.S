/* spark_flattening - x86-64 AVX implementation
 * void spark_flattening(long n, const double *q, double *flat)
 * SysV AMD64: rdi = n, rsi = q, rdx = flat
 */

        .section .rodata
        .align 8
.Labs_mask:
        .quad   0x7fffffffffffffff
        .align 8
.Leps:
        .double 1e-99
        .align 8
.Lc085:
        .double 0.85
        .align 8
.Lc010:
        .double 0.10
        .align 8
.Lc075:
        .double 0.75
        .align 8
.Lc050:
        .double 0.50
        .align 8
.Lzero:
        .double 0.0
        .align 8
.Lone:
        .double 1.0

/*
 * VALUE T, DST
 *   T   : GPR holding address of cell j's 7-double block
 *         (i.e. q + 56*j + 168)
 *   DST : xmm register that receives the resulting value
 *
 * Uses xmm0-xmm7 as scratch. Does not touch T or any GPR.
 */
        .macro VALUE T, DST
        vmovsd   88(\T), %xmm1          /* p(j+1) */
        vmovsd  -24(\T), %xmm2          /* p(j-1) */
        vsubsd   %xmm2, %xmm1, %xmm3    /* xmm3 = p(j+1) - p(j-1) */
        vandpd   .Labs_mask(%rip), %xmm3, %xmm3   /* d = |xmm3| */

        vmovsd  144(\T), %xmm4          /* p(j+2) */
        vmovsd  -80(\T), %xmm5          /* p(j-2) */
        vsubsd   %xmm5, %xmm4, %xmm4    /* xmm4 = p(j+2) - p(j-2) */
        vandpd   .Labs_mask(%rip), %xmm4, %xmm4   /* |diff2| */
        vmaxsd   .Leps(%rip), %xmm4, %xmm4         /* denom2 = max(|diff2|,1e-99) */

        vdivsd   %xmm4, %xmm3, %xmm6    /* beta = d / denom2 */

        vmovsd   32(\T), %xmm0          /* p(j) */
        vmovsd   40(\T), %xmm5          /* gamma(j) */
        vmulsd   %xmm5, %xmm0, %xmm0    /* gamma*p(j) */
        vdivsd   %xmm0, %xmm3, %xmm0    /* z = d / (gamma*p(j)) */

        /* t1 = clamp((0.85 - beta)/0.1, 0, 1) */
        vmovsd   .Lc085(%rip), %xmm1
        vsubsd   %xmm6, %xmm1, %xmm1    /* 0.85 - beta */
        vdivsd   .Lc010(%rip), %xmm1, %xmm1
        vmaxsd   .Lzero(%rip), %xmm1, %xmm1
        vminsd   .Lone(%rip), %xmm1, %xmm1   /* t1 */

        /* t2 = min((0.75 - z)/0.5, 1) */
        vmovsd   .Lc075(%rip), %xmm2
        vsubsd   %xmm0, %xmm2, %xmm2    /* 0.75 - z */
        vdivsd   .Lc050(%rip), %xmm2, %xmm2
        vminsd   .Lone(%rip), %xmm2, %xmm2   /* t2 */

        vmaxsd   %xmm2, %xmm1, %xmm7    /* candidate = max(t1,t2) */

        vmovsd   64(\T), %xmm4          /* vx(j+1) */
        vmovsd  -48(\T), %xmm5          /* vx(j-1) */
        vcmpsd   $1, %xmm5, %xmm4, %xmm6   /* mask = (vx(j+1) < vx(j-1)) */

        vmovsd   .Lone(%rip), %xmm3
        vblendvpd %xmm6, %xmm7, %xmm3, \DST   /* DST = mask ? candidate : 1.0 */
        .endm

        .section .text
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Ldone

        lea     168(%rsi), %r9     /* r9 = addr(0) = q + 56*0 + 168 */
        xorq    %r8, %r8           /* i = 0 */
        movq    %rdx, %r11         /* output pointer */

.Lloop:
        lea     -56(%r9), %rax     /* addr(i-1) */
        VALUE   %rax, %xmm8        /* value for j = i-1 */

        VALUE   %r9, %xmm9         /* value for j = i   */

        lea     56(%r9), %rax      /* addr(i+1) */
        VALUE   %rax, %xmm10       /* value for j = i+1 */

        vminsd  %xmm9, %xmm8, %xmm11
        vminsd  %xmm10, %xmm11, %xmm11

        vmovsd  %xmm11, (%r11)

        addq    $56, %r9
        addq    $8, %r11
        incq    %r8
        cmpq    %rdi, %r8
        jl      .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening
