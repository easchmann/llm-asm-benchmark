    .text
    .globl  dot
    .type   dot, @function
dot:
    /* System V AMD64: RDI = n, RSI = x, RDX = y */

    /* Zero the 4-lane vector accumulator */
    vxorpd      %ymm0, %ymm0, %ymm0

    /* ---- Main vector loop: 4 doubles per iteration ---- */
    cmp         $4, %rdi
    jb          .Ltail
.Lvec:
    vmovupd     (%rsi), %ymm1           /* x[i..i+3] */
    vmovupd     (%rdx), %ymm2           /* y[i..i+3] */
    vmulpd      %ymm2, %ymm1, %ymm1     /* lane-wise products */
    vaddpd      %ymm1, %ymm0, %ymm0     /* accumulate */
    add         $32, %rsi
    add         $32, %rdx
    sub         $4, %rdi
    cmp         $4, %rdi
    jae         .Lvec

.Ltail:
    /* ---- Scalar tail: remaining n % 4 elements (0..3) ---- */
    /* Tail accumulator lives in XMM3 so it does not disturb YMM0's lanes. */
    vxorpd      %xmm3, %xmm3, %xmm3
    test        %rdi, %rdi
    je          .Lreduce
.Ltail_loop:
    vmovsd      (%rsi), %xmm1           /* x[i] */
    vmulsd      (%rdx), %xmm1, %xmm1    /* x[i] * y[i] */
    vaddsd      %xmm1, %xmm3, %xmm3     /* s_tail += product */
    add         $8, %rsi
    add         $8, %rdx
    dec         %rdi
    jne         .Ltail_loop

.Lreduce:
    /* ---- Horizontal reduction of the 4 vector lanes ---- */
    vextractf128 $1, %ymm0, %xmm1        /* lanes 2,3 */
    vaddpd      %xmm1, %xmm0, %xmm0     /* s0+s2, s1+s3 */
    vunpckhpd   %xmm0, %xmm0, %xmm1     /* high lane (s1+s3) */
    vaddsd      %xmm1, %xmm0, %xmm0     /* full vector sum */
    vaddsd      %xmm3, %xmm0, %xmm0     /* add scalar tail sum */

    vzeroupper
    ret
    .size   dot, .-dot
