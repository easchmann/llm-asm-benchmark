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

    /* Initialize pointers to cells i-1, i, i+1 for i=0 */
    mov     r8, rsi                 /* r8 = &q[0]            (cell -1) */
    lea     r9, [rsi + 56]          /* r9 = &q[56]           (cell 0)  */
    lea     r10, [rsi + 112]        /* r10 = &q[112]         (cell 1)  */

    /* Constants */
    movsd   xmm1, xmm0              /* xmm1 = tiny */
    movabs  rax, 0x3fe0000000000000 /* 0.5 */
    movq    xmm2, rax
    movabs  rax, 0xbfb999999999999a /* -0.1 */
    movq    xmm3, rax
    movabs  rax, 0x7fffffffffffffff /* abs mask */
    movq    xmm4, rax

    test    rdi, rdi
    jz      .Lend

.Lloop:
    /* Load pressures for minp */
    movsd   xmm5, [r8 + 32]         /* p_im1 */
    movsd   xmm6, [r9 + 32]         /* p_i */
    movsd   xmm7, [r10 + 32]        /* p_ip1 */
    minsd   xmm5, xmm6
    minsd   xmm5, xmm7              /* xmm5 = minp */

    /* Sound speed for cell i-1 */
    movsd   xmm8, [r8 + 0]          /* dens */
    maxsd   xmm8, xmm1              /* max(dens, tiny) */
    movsd   xmm9, [r8 + 40]         /* gamma */
    movsd   xmm10, [r8 + 32]        /* pres */
    mulsd   xmm9, xmm10             /* gamma * pres */
    divsd   xmm9, xmm8
    sqrtsd  xmm9, xmm9              /* xmm9 = c_im1 */

    /* Sound speed for cell i */
    movsd   xmm8, [r9 + 0]
    maxsd   xmm8, xmm1
    movsd   xmm10, [r9 + 40]
    movsd   xmm11, [r9 + 32]
    mulsd   xmm10, xmm11
    divsd   xmm10, xmm8
    sqrtsd  xmm10, xmm10            /* xmm10 = c_i */

    /* Sound speed for cell i+1 */
    movsd   xmm8, [r10 + 0]
    maxsd   xmm8, xmm1
    movsd   xmm11, [r10 + 40]
    movsd   xmm12, [r10 + 32]
    mulsd   xmm11, xmm12
    divsd   xmm11, xmm8
    sqrtsd  xmm11, xmm11            /* xmm11 = c_ip1 */

    /* minc = min(c_im1, c_i, c_ip1) */
    minsd   xmm9, xmm10
    minsd   xmm9, xmm11             /* xmm9 = minc */

    /* divv = 0.5 * (velx_ip1 - velx_im1) */
    movsd   xmm10, [r10 + 8]        /* velx_ip1 */
    movsd   xmm11, [r8 + 8]         /* velx_im1 */
    subsd   xmm10, xmm11
    mulsd   xmm10, xmm2             /* xmm10 = divv */

    /* gradp = 0.5 * |p_ip1 - p_im1| */
    movsd   xmm11, [r10 + 32]       /* p_ip1 */
    movsd   xmm12, [r8 + 32]        /* p_im1 */
    subsd   xmm11, xmm12
    andpd   xmm11, xmm4             /* absolute value */
    mulsd   xmm11, xmm2             /* xmm11 = gradp */

    /* cond1 = (gradp >= 0.5 * minp) */
    mulsd   xmm5, xmm2              /* xmm5 = 0.5 * minp */
    ucomisd xmm11, xmm5
    setae   al
    movzx   eax, al                 /* eax = 1 if true else 0 */

    /* cond2 = (-0.1 * minc >= divv) */
    mulsd   xmm9, xmm3              /* xmm9 = -0.1 * minc */
    ucomisd xmm9, xmm10
    setae   dl
    movzx   edx, dl                 /* edx = 1 if true else 0 */

    and     eax, edx                /* eax = cond1 && cond2 */
    mov     [rdx], rax              /* store long (rax is 0 or 1) */

    /* Advance to next cell */
    add     r8, 56
    add     r9, 56
    add     r10, 56
    add     rdx, 8
    dec     rdi
    jnz     .Lloop

.Lend:
    ret

.size spark_shockdetect, .-spark_shockdetect
