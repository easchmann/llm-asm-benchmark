.code64
.text
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    /* Arguments:
       rdi = n (long)
       rsi = q (const double*)
       xmm0 = tiny (double)
       rdx = shock (long*)
    */

    /* Save shock pointer in a caller-saved register */
    movq    %rdx, %r11

    /* Initialize pointers to cells i-1, i, i+1 for i=0 */
    movq    %rsi, %r8                 /* r8 = &q[0]            (cell -1) */
    leaq    56(%rsi), %r9             /* r9 = &q[56]           (cell 0)  */
    leaq    112(%rsi), %r10           /* r10 = &q[112]         (cell 1)  */

    /* Load constants */
    movsd   %xmm0, %xmm1              /* xmm1 = tiny */
    movsd   .LC0(%rip), %xmm2         /* xmm2 = 0.5 */
    movsd   .LC1(%rip), %xmm3         /* xmm3 = -0.1 */
    movdqa  .LC2(%rip), %xmm4         /* xmm4 = abs mask */

    testq   %rdi, %rdi
    jz      .Lend

.Lloop:
    /* Load pressures for minp */
    movsd   32(%r8), %xmm5            /* p_im1 */
    movsd   32(%r9), %xmm6            /* p_i */
    movsd   32(%r10), %xmm7           /* p_ip1 */
    minsd   %xmm6, %xmm5
    minsd   %xmm7, %xmm5              /* xmm5 = minp */

    /* Sound speed for cell i-1 */
    movsd   0(%r8), %xmm8             /* dens */
    maxsd   %xmm1, %xmm8              /* max(dens, tiny) */
    movsd   40(%r8), %xmm9            /* gamma */
    movsd   32(%r8), %xmm10           /* pres */
    mulsd   %xmm10, %xmm9             /* gamma * pres */
    divsd   %xmm8, %xmm9
    sqrtsd  %xmm9, %xmm9              /* xmm9 = c_im1 */

    /* Sound speed for cell i */
    movsd   0(%r9), %xmm8
    maxsd   %xmm1, %xmm8
    movsd   40(%r9), %xmm10
    movsd   32(%r9), %xmm11
    mulsd   %xmm11, %xmm10
    divsd   %xmm8, %xmm10
    sqrtsd  %xmm10, %xmm10            /* xmm10 = c_i */

    /* Sound speed for cell i+1 */
    movsd   0(%r10), %xmm8
    maxsd   %xmm1, %xmm8
    movsd   40(%r10), %xmm11
    movsd   32(%r10), %xmm12
    mulsd   %xmm12, %xmm11
    divsd   %xmm8, %xmm11
    sqrtsd  %xmm11, %xmm11            /* xmm11 = c_ip1 */

    /* minc = min(c_im1, c_i, c_ip1) */
    minsd   %xmm10, %xmm9
    minsd   %xmm11, %xmm9             /* xmm9 = minc */

    /* divv = 0.5 * (velx_ip1 - velx_im1) */
    movsd   8(%r10), %xmm10           /* velx_ip1 */
    movsd   8(%r8), %xmm11            /* velx_im1 */
    subsd   %xmm11, %xmm10
    mulsd   %xmm2, %xmm10             /* xmm10 = divv */

    /* gradp = 0.5 * |p_ip1 - p_im1| */
    movsd   32(%r10), %xmm11          /* p_ip1 */
    movsd   32(%r8), %xmm12           /* p_im1 */
    subsd   %xmm12, %xmm11
    andpd   %xmm4, %xmm11             /* absolute value */
    mulsd   %xmm2, %xmm11             /* xmm11 = gradp */

    /* cond1 = (gradp >= 0.5 * minp) */
    mulsd   %xmm2, %xmm5              /* xmm5 = 0.5 * minp */
    ucomisd %xmm5, %xmm11
    setae   %al
    movzbl  %al, %eax                 /* eax = 1 if true else 0 */

    /* cond2 = (-0.1 * minc >= divv) */
    mulsd   %xmm3, %xmm9              /* xmm9 = -0.1 * minc */
    ucomisd %xmm10, %xmm9
    setae   %dl
    movzbl  %dl, %edx                 /* edx = 1 if true else 0 */

    andl    %edx, %eax                /* eax = cond1 && cond2 */
    movq    %rax, (%r11)              /* store long (rax is 0 or 1) */

    /* Advance to next cell */
    addq    $56, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $8, %r11
    decq    %rdi
    jnz     .Lloop

.Lend:
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.LC0:
    .double 0.5
.LC1:
    .double -0.1
.LC2:
    .long 0xffffffff, 0x7fffffff, 0xffffffff, 0xffffffff  # abs mask for double (low 64 bits)
