.section .rodata
.align 16
const_13_12:     .double 1.0833333333333333
const_0_25:      .double 0.25
const_1e_36:     .double 1e-36
const_1:         .double 1.0
const_0_1:       .double 0.1
const_0_6:       .double 0.6
const_0_3:       .double 0.3
const_2_6:       .double 0.3333333333333333
const_m7_6:      .double -1.1666666666666667
const_11_6:      .double 1.8333333333333333
const_m1_6:      .double -0.16666666666666666
const_5_6:       .double 0.8333333333333333
const_0:         .double 0.0
const_abs_mask:  .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    sub     $256, %rsp            /* stack spill space */

    /* Arguments:
     * rdi = n
     * rsi = q
     * rdx = flat
     * xmm0 = smalldens
     * xmm1 = smallpres
     * r8 = qm
     * rcx = qp
     */

    /* save smalldens, smallpres */
    movsd   %xmm0, -8(%rbp)       /* smalldens */
    movsd   %xmm1, -16(%rbp)      /* smallpres */

    /* load frequently used constants into xmm8-xmm14 */
    movsd   const_13_12(%rip), %xmm8
    movsd   const_0_25(%rip), %xmm9
    movsd   const_1e_36(%rip), %xmm10
    movsd   const_1(%rip), %xmm11
    movsd   const_0_1(%rip), %xmm12
    movsd   const_0_6(%rip), %xmm13
    movsd   const_0_3(%rip), %xmm14

    xor     %r11, %r11            /* i = 0 */

.L_outer:
    cmp     %rdi, %r11
    jge     .L_outer_end

    /* compute 56*i = 7*i*8 using imul */
    mov     %r11, %rax
    imul    $7, %rax              /* 7*i */
    shl     $3, %rax              /* 56*i */
    mov     %rax, %r9             /* save in r9 */

    /* load flat factor f into xmm15 */
    movsd   (%rdx,%r11,8), %xmm15

    xor     %r10, %r10            /* v = 0 */

.L_inner:
    cmp     $7, %r10
    jge     .L_inner_end

    /* base offset = 56*i + 8*v */
    lea     (%r9,%r10,8), %rax

    /* load s0..s4 */
    movsd   (%rsi,%rax), %xmm0
    movsd   56(%rsi,%rax), %xmm1
    movsd   112(%rsi,%rax), %xmm2
    movsd   168(%rsi,%rax), %xmm3
    movsd   224(%rsi,%rax), %xmm4

    /* ---------- b1 ---------- */
    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5          /* 2*s1 */
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    movsd   %xmm6, -24(%rbp)      /* t */

    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm5          /* 4*s1 */
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm2, %xmm6          /* 3*s2 */
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, -32(%rbp)      /* u */

    /* b1 = 13/12 * t^2 + 0.25 * u^2 */
    movsd   -24(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   %xmm8, %xmm5          /* *13/12 */
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm6          /* *0.25 */
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -40(%rbp)      /* b1_orig */

    /* ---------- b2 ---------- */
    /* t = s1 - 2*s2 + s3 */
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    movsd   %xmm6, -24(%rbp)      /* t */

    /* u = s1 - s3 */
    movsd   %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    movsd   %xmm5, -32(%rbp)      /* u */

    /* b2 = 13/12 * t^2 + 0.25 * u^2 */
    movsd   -24(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -48(%rbp)      /* b2_orig */

    /* ---------- b3 ---------- */
    /* t = s2 - 2*s3 + s4 */
    movsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, -24(%rbp)      /* t */

    /* u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    addsd   %xmm2, %xmm5          /* 3*s2 */
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm6          /* 4*s3 */
    movsd   %xmm5, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7
    movsd   %xmm7, -32(%rbp)      /* u */

    /* b3 = 13/12 * t^2 + 0.25 * u^2 */
    movsd   -24(%rbp), %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   %xmm8, %xmm5
    movsd   -32(%rbp), %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -56(%rbp)      /* b3_orig */

    /* ---------- tau = |b1 - b3| ---------- */
    movsd   -40(%rbp), %xmm5
    subsd   -56(%rbp), %xmm5
    movsd   const_abs_mask(%rip), %xmm6
    andpd   %xmm6, %xmm5
    movsd   %xmm5, -64(%rbp)      /* tau */

    /* ---------- beta1 = 1 + tau/(b1+1e-36) ---------- */
    movsd   -40(%rbp), %xmm5
    addsd   %xmm10, %xmm5
    movsd   -64(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   %xmm11, %xmm6
    movsd   %xmm6, -72(%rbp)      /* beta1 */

    /* ---------- beta2 = 1 + tau/(b2+1e-36) ---------- */
    movsd   -48(%rbp), %xmm5
    addsd   %xmm10, %xmm5
    movsd   -64(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   %xmm11, %xmm6
    movsd   %xmm6, -80(%rbp)      /* beta2 */

    /* ---------- beta3 = 1 + tau/(b3+1e-36) ---------- */
    movsd   -56(%rbp), %xmm5
    addsd   %xmm10, %xmm5
    movsd   -64(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   %xmm11, %xmm6
    movsd   %xmm6, -88(%rbp)      /* beta3 */

    /* ---------- Weights for up (a1=0.1*beta1, a2=0.6*beta2, a3=0.3*beta3) ---------- */
    movsd   -72(%rbp), %xmm5
    mulsd   %xmm12, %xmm5         /* *0.1 */
    movsd   %xmm5, -96(%rbp)      /* a1_up */

    movsd   -80(%rbp), %xmm5
    mulsd   %xmm13, %xmm5         /* *0.6 */
    movsd   %xmm5, -104(%rbp)     /* a2_up */

    movsd   -88(%rbp), %xmm5
    mulsd   %xmm14, %xmm5         /* *0.3 */
    movsd   %xmm5, -112(%rbp)     /* a3_up */

    /* inv_up = 1/(a1_up + a2_up + a3_up) */
    movsd   -96(%rbp), %xmm5
    addsd   -104(%rbp), %xmm5
    addsd   -112(%rbp), %xmm5
    movsd   %xmm11, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -120(%rbp)     /* inv_up */

    /* ---------- Weights for um (a1=0.3*beta1, a2=0.6*beta2, a3=0.1*beta3) ---------- */
    movsd   -72(%rbp), %xmm5
    mulsd   %xmm14, %xmm5         /* *0.3 */
    movsd   %xmm5, -128(%rbp)     /* a1_um */

    movsd   -80(%rbp), %xmm5
    mulsd   %xmm13, %xmm5         /* *0.6 */
    movsd   %xmm5, -136(%rbp)     /* a2_um */

    movsd   -88(%rbp), %xmm5
    mulsd   %xmm12, %xmm5         /* *0.1 */
    movsd   %xmm5, -144(%rbp)     /* a3_um */

    /* inv_um = 1/(a1_um + a2_um + a3_um) */
    movsd   -128(%rbp), %xmm5
    addsd   -136(%rbp), %xmm5
    addsd   -144(%rbp), %xmm5
    movsd   %xmm11, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -152(%rbp)     /* inv_um */

    /* ---------- up ---------- */
    /* term1 = inv_up * a1_up * (2/6 s0 -7/6 s1 +11/6 s2) */
    movsd   const_2_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_m7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   -96(%rbp), %xmm5      /* *a1_up */
    mulsd   -120(%rbp), %xmm5     /* *inv_up */
    movsd   %xmm5, -160(%rbp)     /* up = term1 */

    /* term2 = inv_up * a2_up * (-1/6 s1 +5/6 s2 +2/6 s3) */
    movsd   const_m1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_2_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   -104(%rbp), %xmm5     /* *a2_up */
    mulsd   -120(%rbp), %xmm5     /* *inv_up */
    movsd   -160(%rbp), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -160(%rbp)     /* up += term2 */

    /* term3 = inv_up * a3_up * (2/6 s2 +5/6 s3 -1/6 s4) */
    movsd   const_2_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_m1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   -112(%rbp), %xmm5     /* *a3_up */
    mulsd   -120(%rbp), %xmm5     /* *inv_up */
    movsd   -160(%rbp), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -160(%rbp)     /* up += term3 */

    /* up = f*up + (1-f)*s2 */
    movsd   -160(%rbp), %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm11, %xmm6
    subsd   %xmm15, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -160(%rbp)     /* up */

    /* ---------- um ---------- */
    /* term1 = inv_um * a1_um * (-1/6 s0 +5/6 s1 +2/6 s2) */
    movsd   const_m1_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_2_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   -128(%rbp), %xmm5     /* *a1_um */
    mulsd   -152(%rbp), %xmm5     /* *inv_um */
    movsd   %xmm5, -168(%rbp)     /* um = term1 */

    /* term2 = inv_um * a2_um * (2/6 s1 +5/6 s2 -1/6 s3) */
    movsd   const_2_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_m1_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   -136(%rbp), %xmm5     /* *a2_um */
    mulsd   -152(%rbp), %xmm5     /* *inv_um */
    movsd   -168(%rbp), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -168(%rbp)     /* um += term2 */

    /* term3 = inv_um * a3_um * (11/6 s2 -7/6 s3 +2/6 s4) */
    movsd   const_11_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_m7_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_2_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   -144(%rbp), %xmm5     /* *a3_um */
    mulsd   -152(%rbp), %xmm5     /* *inv_um */
    movsd   -168(%rbp), %xmm7
    addsd   %xmm5, %xmm7
    movsd   %xmm7, -168(%rbp)     /* um += term3 */

    /* um = f*um + (1-f)*s2 */
    movsd   -168(%rbp), %xmm5
    mulsd   %xmm15, %xmm5
    movsd   %xmm11, %xmm6
    subsd   %xmm15, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -168(%rbp)     /* um */

    /* ---------- monotonicity check ---------- */
    /* if ((up - s2) * (s2 - um) <= 0) up = s2; um = s2; */
    movsd   -160(%rbp), %xmm5
    subsd   %xmm2, %xmm5          /* up - s2 */
    movsd   %xmm2, %xmm6
    subsd   -168(%rbp), %xmm6     /* s2 - um */
    mulsd   %xmm6, %xmm5
    ucomisd const_0(%rip), %xmm5
    ja      .L_mono_skip          /* product > 0, skip clamp */
    movsd   %xmm2, -160(%rbp)
    movsd   %xmm2, -168(%rbp)
.L_mono_skip:

    /* store results */
    movsd   -160(%rbp), %xmm5
    movsd   -168(%rbp), %xmm6
    movsd   %xmm5, (%r8,%rax)     /* qp */
    movsd   %xmm6, (%rcx,%rax)    /* qm */

    inc     %r10
    jmp     .L_inner
.L_inner_end:

    /* ---------- enforce minimum density and pressure ---------- */
    /* reload smalldens and smallpres */
    movsd   -8(%rbp), %xmm13      /* smalldens */
    movsd   -16(%rbp), %xmm14     /* smallpres */

    /* density (v=0) at offset 0, pressure (v=4) at offset 32 */
    /* qp density */
    movsd   (%r8,%r9), %xmm5
    ucomisd %xmm13, %xmm5
    jae     .L_qp_dens_ok
    movsd   %xmm13, (%r8,%r9)
.L_qp_dens_ok:
    /* qp pressure */
    movsd   32(%r8,%r9), %xmm5
    ucomisd %xmm14, %xmm5
    jae     .L_qp_pres_ok
    movsd   %xmm14, 32(%r8,%r9)
.L_qp_pres_ok:
    /* qm density */
    movsd   (%rcx,%r9), %xmm5
    ucomisd %xmm13, %xmm5
    jae     .L_qm_dens_ok
    movsd   %xmm13, (%rcx,%r9)
.L_qm_dens_ok:
    /* qm pressure */
    movsd   32(%rcx,%r9), %xmm5
    ucomisd %xmm14, %xmm5
    jae     .L_qm_pres_ok
    movsd   %xmm14, 32(%rcx,%r9)
.L_qm_pres_ok:

    inc     %r11
    jmp     .L_outer
.L_outer_end:

    leave
    ret

.size spark_weno, .-spark_weno
