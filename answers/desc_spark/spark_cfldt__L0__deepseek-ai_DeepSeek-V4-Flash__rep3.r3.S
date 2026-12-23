    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

spark_cfldt:
    /* rdi = n
       rsi = q
       xmm0 = dx
       xmm1 = cfl */

    /* Compute inv = 1.0 / dx */
    movsd   %xmm0, -8(%rsp)
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          /* xmm2 = inv */

    /* maxrate = 0.0 */
    xorpd   %xmm3, %xmm3

    /* Loop counter i = 0 */
    xorl    %eax, %eax
    testq   %rdi, %rdi
    jle     .Ldone

    /* Precompute 56 as constant for indexing */
    movq    $56, %r8

.Lloop:
    /* Compute offset = i * 56 */
    imulq   %r8, %rax, %rdx
    leaq    (%rsi,%rdx), %rcx

    /* Load u = |c[VELX]| (offset 1) */
    movsd   8(%rcx), %xmm4
    andpd   .Labsmask(%rip), %xmm4   /* clear sign bit */

    /* Load c[GAMC] (offset 5) */
    movsd   40(%rcx), %xmm5
    /* Load c[PRES] (offset 4) */
    movsd   32(%rcx), %xmm6
    /* Load c[DENS] (offset 0) */
    movsd   0(%rcx), %xmm7

    /* sqrt(gamma * pressure / density) */
    mulsd   %xmm6, %xmm5            /* gamma * pressure */
    divsd   %xmm7, %xmm5            /* / density */
    sqrtsd  %xmm5, %xmm5            /* sqrt */

    /* rate = (u + sqrt(...)) * inv */
    addsd   %xmm5, %xmm4
    mulsd   %xmm2, %xmm4            /* * inv */

    /* compare rate > maxrate (since cfl > 0, rate*cfl > maxrate*cfl iff rate > maxrate) */
    ucomisd %xmm3, %xmm4
    jbe     .Lskip

    /* update maxrate */
    movapd  %xmm4, %xmm3

.Lskip:
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    /* if maxrate != 0.0 return cfl/maxrate else DBL_MAX */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm3
    je      .Lret_max
    /* maxrate != 0 */
    movsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lret_max:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .section .rodata
.Lone:
    .double 1.0
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
.Ldblmax:
    .quad 0x7FEFFFFFFFFFFFFF   /* DBL_MAX */
    .text
    .size spark_cfldt, .-spark_cfldt
