.section .rodata
.align 16
c_1e_99:    .double 1e-99
c_0p85:     .double 0.85
c_10:       .double 10.0
c_0p75:     .double 0.75
c_2:        .double 2.0
c_1:        .double 1.0
c_0:        .double 0.0
sign_mask:  .quad 0x7fffffffffffffff

.section .text
.align 16
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Arguments:
     *   %rdi = n (long)
     *   %rsi = q (const double*)
     *   %rdx = flat (double*)
     */

    /* Load constants into XMM registers (broadcast to both lanes) */
    movsd   c_1e_99(%rip), %xmm8
    unpcklpd %xmm8, %xmm8
    movsd   c_1(%rip), %xmm9
    unpcklpd %xmm9, %xmm9
    movsd   c_0(%rip), %xmm10
    unpcklpd %xmm10, %xmm10
    movsd   sign_mask(%rip), %xmm11
    unpcklpd %xmm11, %xmm11
    movsd   c_0p85(%rip), %xmm12
    unpcklpd %xmm12, %xmm12
    movsd   c_10(%rip), %xmm13
    unpcklpd %xmm13, %xmm13
    movsd   c_0p75(%rip), %xmm14
    unpcklpd %xmm14, %xmm14
    movsd   c_2(%rip), %xmm15
    unpcklpd %xmm15, %xmm15

    /* Set up base pointers for cell 0:
     *   q_pres = q + 152 (PRES index 5: 7*(0+2)+5 = 19, *8 = 152)
     *   q_gamc = q + 160 (GAMC index 6: 7*(0+2)+6 = 20, *8 = 160)
     *   q_velx = q + 120 (VELX index 1: 7*(0+2)+1 = 15, *8 = 120)
     */
    leaq    152(%rsi), %r8      /* q_pres */
    leaq    160(%rsi), %r9      /* q_gamc */
    leaq    120(%rsi), %r10     /* q_velx */
    movq    %rdx, %r11          /* flat pointer */
    movq    %rdi, %rcx          /* loop counter */

.Lloop:
    /* Load data for cell i */
    movsd   -112(%r8), %xmm0      /* pres_i_m2 */
    movsd   -56(%r8), %xmm1       /* pres_i_m1 */
    movsd   (%r8), %xmm2          /* pres_i */
    movsd   56(%r8), %xmm3        /* pres_i_p1 */
    movsd   112(%r8), %xmm4       /* pres_i_p2 */
    movsd   (%r9), %xmm5          /* gamc_i */
    movsd   (%r10), %xmm6         /* velx_i */
    movsd   56(%r10), %xmm7       /* velx_i_p1 */

    /* dp = pres_i_p1 - pres_i_m1 */
    movapd  %xmm3, %xmm3
    subsd   %xmm1, %xmm3          /* xmm3 = dp */
    /* dp2 = pres_i_p2 - pres_i_m2 */
    movapd  %xmm4, %xmm4
    subsd   %xmm0, %xmm4          /* xmm4 = dp2 */

    /* Absolute values */
    andpd   %xmm11, %xmm3
    andpd   %xmm11, %xmm4

    /* Keep copy of dp for z computation */
    movapd  %xmm3, %xmm0          /* xmm0 = |dp| */

    /* b = dp / max(dp2, 1e-99) */
    maxsd   %xmm8, %xmm4
    divsd   %xmm4, %xmm3          /* xmm3 = b */

    /* z = dp / (gamc * pres_i) */
    mulsd   %xmm2, %xmm5          /* xmm5 = gamc * pres_i */
    divsd   %xmm5, %xmm0          /* xmm0 = z */

    /* a = (0.85 - b) * 10.0, clamp [0,1] */
    movapd  %xmm12, %xmm4         /* xmm4 = 0.85 */
    subsd   %xmm3, %xmm4          /* xmm4 = 0.85 - b */
    mulsd   %xmm13, %xmm4         /* xmm4 = a */
    maxsd   %xmm10, %xmm4
    minsd   %xmm9, %xmm4          /* xmm4 = a clamped */

    /* fz = (0.75 - z) * 2.0, min 1.0 */
    movapd  %xmm14, %xmm5         /* xmm5 = 0.75 */
    subsd   %xmm0, %xmm5          /* xmm5 = 0.75 - z */
    mulsd   %xmm15, %xmm5         /* xmm5 = fz */
    minsd   %xmm9, %xmm5          /* xmm5 = fz */

    /* f_true = max(a, fz) clamped to 1.0 */
    maxsd   %xmm5, %xmm4
    minsd   %xmm9, %xmm4          /* xmm4 = f_true */

    /* Condition: velx_i_p1 < velx_i */
    ucomisd %xmm6, %xmm7          /* compare velx_i_p1 (xmm7) and velx_i (xmm6) */
    jb      .Luse_ftrue           /* if velx_i_p1 < velx_i (CF=1) */
    movapd  %xmm9, %xmm0          /* f = 1.0 */
    jmp     .Lstore_f
.Luse_ftrue:
    movapd  %xmm4, %xmm0          /* f = f_true */
.Lstore_f:
    /* Store result */
    movsd   %xmm0, (%r11)

    /* Advance pointers by one cell (56 bytes) */
    addq    $56, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $8, %r11
    decq    %rcx
    jne     .Lloop

    ret

.size ni_flattening, .-ni_flattening
