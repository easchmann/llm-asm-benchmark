.section .rodata
.align 32
/* Constants */
LC_1P0:      .double 1.0
LC_0P0:      .double 0.0
LC_0P85:     .double 0.85
LC_0P10:     .double 0.10
LC_0P75:     .double 0.75
LC_0P50:     .double 0.50
LC_1E_99:    .double 1e-99
LC_13_12:    .double 1.0833333333333333
LC_0P25:     .double 0.25
LC_0P1:      .double 0.1
LC_0P6:      .double 0.6
LC_0P3:      .double 0.3
LC_0P5:      .double 0.5
LC_2P0:      .double 2.0
LC_5P0:      .double 5.0
LC_11P0:     .double 11.0
LC_7P0:      .double 7.0
LC_3P0:      .double 3.0
LC_4P0:      .double 4.0
LC_N1P0:     .double -1.0
LC_N2P0:     .double -2.0
LC_N3P0:     .double -3.0
LC_N4P0:     .double -4.0
LC_N5P0:     .double -5.0
LC_N7P0:     .double -7.0
LC_N11P0:    .double -11.0
LC_1_6:      .double 0.16666666666666666
LC_1E_36:    .double 1e-36
LC_ABS_MASK: .quad 0x7fffffffffffffff

.section .text
.align 32
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    /* Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $1024, %rsp            /* Stack frame for local arrays */

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r10             /* r10 = n */
    movq    %rsi, %r12             /* r12 = q */
    movq    %rdx, %r13             /* r13 = shock */
    movl    %ecx, %r14d            /* r14d = hybrid */
    movq    %r8,  %r15             /* r15 = flux */
    movsd   %xmm0, -16(%rbp)       /* tiny */
    movsd   %xmm1, -24(%rbp)       /* smalldens */
    movsd   %xmm2, -32(%rbp)       /* smallpres */
    movsd   %xmm3, -40(%rbp)       /* cvisc */

    /* Stack layout (relative to %rbp):
     * prevp: -216 .. -160 (7 doubles)
     * qm:    -160 .. -104 (7 doubles)
     * qp:    -104 ..  -48 (7 doubles)
     * ul:    -256 .. -216 (5 doubles)
     * ur:    -296 .. -256 (5 doubles)
     * fl:    -336 .. -296 (5 doubles)
     * fr:    -376 .. -336 (5 doubles)
     * us:    -416 .. -376 (5 doubles)
     * ua:    -456 .. -416 (5 doubles)
     * ub:    -496 .. -456 (5 doubles)
     */

    /* Initialize loop counter c = -1 */
    movq    $-1, %rbx

.Lmain_loop:
    /* Compute base pointers for cells c-2, c-1, c, c+1, c+2 */
    /* cell_ptr(i) = r12 + (i+3)*56 */
    movq    %rbx, %rax
    addq    $3, %rax
    imulq   $56, %rax, %rax        /* (c+3)*56 */
    addq    %r12, %rax             /* base_c in %rax */
    movq    %rax, %r11             /* r11 = base_c */
    leaq    -56(%r11), %r10        /* base_c-1 */
    leaq    -112(%r11), %r9        /* base_c-2 */
    leaq    56(%r11), %r8          /* base_c+1 */
    leaq    112(%r11), %rdx        /* base_c+2 */

    /* ===== flattening(q, c) ===== */
    /* dp = Q(c+1, PRES) - Q(c-1, PRES)  (PRES=4, offset 32) */
    movsd   32(%r8), %xmm0
    subsd   32(%r10), %xmm0
    /* dp2 = Q(c+2, PRES) - Q(c-2, PRES) */
    movsd   32(%rdx), %xmm1
    subsd   32(%r9), %xmm1
    /* absolute values */
    andpd   LC_ABS_MASK(%rip), %xmm0
    andpd   LC_ABS_MASK(%rip), %xmm1
    /* b = dp / max(dp2, 1e-99) */
    movsd   %xmm1, %xmm2
    maxsd   LC_1E_99(%rip), %xmm2
    divsd   %xmm2, %xmm0           /* xmm0 = b */
    movsd   %xmm0, %xmm2           /* save b in xmm2 */
    /* z = dp / (GAMC * PRES)  (GAMC=5 offset 40, PRES=4 offset 32) */
    /* need original dp (absolute) -> recompute */
    movsd   32(%r8), %xmm3
    subsd   32(%r10), %xmm3
    andpd   LC_ABS_MASK(%rip), %xmm3
    movsd   40(%r11), %xmm4        /* GAMC */
    mulsd   32(%r11), %xmm4        /* GAMC * PRES */
    divsd   %xmm4, %xmm3           /* xmm3 = z */
    /* a = (0.85 - b) / 0.10 */
    movsd   LC_0P85(%rip), %xmm4
    subsd   %xmm2, %xmm4
    divsd   LC_0P10(%rip), %xmm4
    /* clamp a to [0,1] */
    maxsd   LC_0P0(%rip), %xmm4
    minsd   LC_1P0(%rip), %xmm4    /* a in xmm4 */
    /* f = 1.0 */
    movsd   LC_1P0(%rip), %xmm5    /* f in xmm5 */
    /* if (Q(c+1, VELX) < Q(c, VELX))  (VELX=1 offset 8) */
    movsd   8(%r8), %xmm0
    movsd   8(%r11), %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lflattening_done
    /* fz = (0.75 - z) / 0.50 */
    movsd   LC_0P75(%rip), %xmm0
    subsd   %xmm3, %xmm0
    divsd   LC_0P50(%rip), %xmm0
    maxsd   LC_0P0(%rip), %xmm0
    minsd   LC_1P0(%rip), %xmm0    /* fz in xmm0 */
    /* f = max(a, fz) */
    maxsd   %xmm4, %xmm0
    movsd   %xmm0, %xmm5           /* f */
.Lflattening_done:
    /* f stays in xmm5 */

    /* ===== reconstruct(q, c, f, smalldens, smallpres, qm, qp) ===== */
    /* qm at -160(%rbp), qp at -104(%rbp) */
    /* Loop v = 0..6 */
    xorl    %ecx, %ecx
.Lreconstruct_loop:
    /* Load s0..s4 for variable v */
    movsd   (%r9,%rcx,8), %xmm0    /* s0 */
    movsd   (%r10,%rcx,8), %xmm1   /* s1 */
    movsd   (%r11,%rcx,8), %xmm2   /* s2 */
    movsd   (%r8,%rcx,8), %xmm3    /* s3 */
    movsd   (%rdx,%rcx,8), %xmm4   /* s4 */

    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movsd   %xmm0, %xmm6
    mulsd   LC_2P0(%rip), %xmm6
    movsd   %xmm1, %xmm7
    mulsd   LC_N7P0(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   LC_11P0(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   LC_1_6(%rip), %xmm6    /* cp1 in xmm6 */

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movsd   %xmm1, %xmm7
    mulsd   LC_N1P0(%rip), %xmm7
    movsd   %xmm2, %xmm8
    mulsd   LC_5P0(%rip), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   LC_2P0(%rip), %xmm8
    addsd   %xmm8, %xmm7
    mulsd   LC_1_6(%rip), %xmm7    /* cp2 in xmm7 */

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movsd   %xmm2, %xmm8
    mulsd   LC_2P0(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   LC_5P0(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    mulsd   LC_N1P0(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   LC_1_6(%rip), %xmm8    /* cp3 in xmm8 */

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movsd   %xmm0, %xmm9
    mulsd   LC_N1P0(%rip), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   LC_5P0(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   LC_2P0(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   LC_1_6(%rip), %xmm9    /* cm1 in xmm9 */

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movsd   %xmm1, %xmm10
    mulsd   LC_2P0(%rip), %xmm10
    movsd   %xmm2, %xmm11
    mulsd   LC_5P0(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   LC_N1P0(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   LC_1_6(%rip), %xmm10   /* cm2 in xmm10 */

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movsd   %xmm2, %xmm11
    mulsd   LC_11P0(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   LC_N7P0(%rip), %xmm12
    addsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   LC_2P0(%rip), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   LC_1_6(%rip), %xmm11   /* cm3 in xmm11 */

    /* Smoothness indicators b1, b2, b3 */
    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   %xmm0, %xmm12
    movsd   %xmm1, %xmm13
    mulsd   LC_2P0(%rip), %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm2, %xmm12
    movsd   %xmm0, %xmm13
    movsd   %xmm1, %xmm14
    mulsd   LC_4P0(%rip), %xmm14
    subsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   LC_3P0(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm12, %xmm12
    mulsd   %xmm13, %xmm13
    mulsd   LC_13_12(%rip), %xmm12
    mulsd   LC_0P25(%rip), %xmm13
    addsd   %xmm13, %xmm12         /* b1 in xmm12 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   LC_2P0(%rip), %xmm14
    subsd   %xmm14, %xmm13
    addsd   %xmm3, %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   LC_13_12(%rip), %xmm13
    mulsd   LC_0P25(%rip), %xmm14
    addsd   %xmm14, %xmm13         /* b2 in xmm13 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd   %xmm2, %xmm14
    movsd   %xmm3, %xmm0
    mulsd   LC_2P0(%rip), %xmm0
    subsd   %xmm0, %xmm14
    addsd   %xmm4, %xmm14
    movsd   %xmm2, %xmm0
    mulsd   LC_3P0(%rip), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   LC_4P0(%rip), %xmm1
    subsd   %xmm1, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm14, %xmm14
    mulsd   %xmm0, %xmm0
    mulsd   LC_13_12(%rip), %xmm14
    mulsd   LC_0P25(%rip), %xmm0
    addsd   %xmm0, %xmm14          /* b3 in xmm14 */

    /* tau = |b1 - b3| */
    movsd   %xmm12, %xmm0
    subsd   %xmm14, %xmm0
    andpd   LC_ABS_MASK(%rip), %xmm0
    /* b1 = 1 + tau/(b1 + 1e-36) */
    movsd   %xmm12, %xmm1
    addsd   LC_1E_36(%rip), %xmm1
    divsd   %xmm1, %xmm0
    addsd   LC_1P0(%rip), %xmm0
    movsd   %xmm0, %xmm12          /* b1 */
    /* b2 = 1 + tau/(b2 + 1e-36) */
    movsd   %xmm13, %xmm1
    addsd   LC_1E_36(%rip), %xmm1
    movsd   %xmm0, %xmm15          /* tau in xmm15 */
    divsd   %xmm1, %xmm15
    addsd   LC_1P0(%rip), %xmm15
    movsd   %xmm15, %xmm13         /* b2 */
    /* b3 = 1 + tau/(b3 + 1e-36) */
    movsd   %xmm14, %xmm1
    addsd   LC_1E_36(%rip), %xmm1
    movsd   %xmm0, %xmm15
    divsd   %xmm1, %xmm15
    addsd   LC_1P0(%rip), %xmm15
    movsd   %xmm15, %xmm14         /* b3 */

    /* Weights for up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 */
    movsd   %xmm12, %xmm0
    mulsd   LC_0P1(%rip), %xmm0    /* w1 */
    movsd   %xmm13, %xmm1
    mulsd   LC_0P6(%rip), %xmm1    /* w2 */
    movsd   %xmm14, %xmm2
    mulsd   LC_0P3(%rip), %xmm2    /* w3 */
    /* sum */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0           /* sum in xmm0 */
    /* up = (w1*cp1 + w2*cp2 + w3*cp3) / sum */
    movsd   %xmm12, %xmm3          /* b1 (reuse) */
    mulsd   LC_0P1(%rip), %xmm3    /* w1 */
    mulsd   %xmm6, %xmm3           /* w1*cp1 */
    movsd   %xmm13, %xmm4          /* b2 */
    mulsd   LC_0P6(%rip), %xmm4    /* w2 */
    mulsd   %xmm7, %xmm4           /* w2*cp2 */
    addsd   %xmm4, %xmm3
    movsd   %xmm14, %xmm4          /* b3 */
    mulsd   LC_0P3(%rip), %xmm4    /* w3 */
    mulsd   %xmm8, %xmm4           /* w3*cp3 */
    addsd   %xmm4, %xmm3
    divsd   %xmm0, %xmm3           /* up in xmm3 */

    /* Weights for um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 */
    movsd   %xmm12, %xmm0
    mulsd   LC_0P3(%rip), %xmm0    /* w1 */
    movsd   %xmm13, %xmm1
    mulsd   LC_0P6(%rip), %xmm1    /* w2 */
    movsd   %xmm14, %xmm2
    mulsd   LC_0P1(%rip), %xmm2    /* w3 */
    /* sum */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0           /* sum in xmm0 */
    /* um = (w1*cm1 + w2*cm2 + w3*cm3) / sum */
    movsd   %xmm12, %xmm4          /* b1 */
    mulsd   LC_0P3(%rip), %xmm4    /* w1 */
    mulsd   %xmm9, %xmm4           /* w1*cm1 */
    movsd   %xmm13, %xmm5          /* b2 */
    mulsd   LC_0P6(%rip), %xmm5    /* w2 */
    mulsd   %xmm10, %xmm5          /* w2*cm2 */
    addsd   %xmm5, %xmm4
    movsd   %xmm14, %xmm5          /* b3 */
    mulsd   LC_0P1(%rip), %xmm5    /* w3 */
    mulsd   %xmm11, %xmm5          /* w3*cm3 */
    addsd   %xmm5, %xmm4
    divsd   %xmm0, %xmm4           /* um in xmm4 */

    /* um = f * um + (1-f) * s2 */
    movsd   %xmm5, %xmm0           /* f (xmm5) */
    mulsd   %xmm4, %xmm0           /* f*um */
    movsd   LC_1P0(%rip), %xmm1
    subsd   %xmm5, %xmm1           /* 1-f */
    mulsd   %xmm2, %xmm1           /* (1-f)*s2 */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm4           /* um */

    /* up = f * up + (1-f) * s2 */
    movsd   %xmm5, %xmm0
    mulsd   %xmm3, %xmm0           /* f*up */
    mulsd   %xmm2, %xmm1           /* (1-f)*s2 (xmm1 already has it) */
    addsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm3           /* up */

    /* if ((up - s2) * (s2 - um) <= 0) um = up = s2 */
    movsd   %xmm3, %xmm0
    subsd   %xmm2, %xmm0           /* up - s2 */
    movsd   %xmm2, %xmm1
    subsd   %xmm4, %xmm1           /* s2 - um */
    mulsd   %xmm1, %xmm0
    ucomisd %xmm0, LC_0P0(%rip)    /* compare (up-s2)*(s2-um) with 0 */
    jbe     .Lstore_qmqp           /* jump if <= 0 */
    movsd   %xmm2, %xmm4
    movsd   %xmm2, %xmm3
.Lstore_qmqp:
    /* Store qm[v] = um, qp[v] = up */
    movsd   %xmm4, -160(%rbp,%rcx,8)
    movsd   %xmm3, -104(%rbp,%rcx,8)

    incq    %rcx
    cmpq    $7, %rcx
    jne     .Lreconstruct_loop

    /* Enforce minimum density and pressure on qm and qp */
    movsd   -24(%rbp), %xmm0       /* smalldens */
    movsd   -160(%rbp), %xmm1      /* qm[DENS] */
    ucomisd %xmm1, %xmm0
    jbe     .Lqm_dens_ok
    movsd   %xmm0, -160(%rbp)
.Lqm_dens_ok:
    movsd   -32(%rbp), %xmm0       /* smallpres */
    movsd   -160+32(%rbp), %xmm1   /* qm[PRES] */
    ucomisd %xmm1, %xmm0
    jbe     .Lqm_pres_ok
    movsd   %xmm0, -160+32(%rbp)
.Lqm_pres_ok:
    movsd   -24(%rbp), %xmm0
    movsd   -104(%rbp), %xmm1      /* qp[DENS] */
    ucomisd %xmm1, %xmm0
    jbe     .Lqp_dens_ok
    movsd   %xmm0, -104(%rbp)
.Lqp_dens_ok:
    movsd   -32(%rbp), %xmm0
    movsd   -104+32(%rbp), %xmm1   /* qp[PRES] */
    ucomisd %xmm1, %xmm0
    jbe     .Lqp_pres_ok
    movsd   %xmm0, -104+32(%rbp)
.Lqp_pres_ok:

    /* ===== if (c >= 0) ===== */
    testq   %rbx, %rbx
    jl      .Lskip_flux

    /* riemann(prevp, qm, hll, tiny, F) */
    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movl    %r14d, %eax
    testl   %eax, %eax
    jz      .Lhll_false
    movq    (%r13,%rbx,8), %rax
    testq   %rax, %rax
    jnz     .Lhll_true
    movq    8(%r13,%rbx,8), %rax
    testq   %rax, %rax
    jz      .Lhll_false
.Lhll_true:
    movl    $1, %edx
    jmp     .Lhll_done
.Lhll_false:
    movl    $0, %edx
.Lhll_done:

    /* Inline riemann */
    /* L = prevp at -216(%rbp), R = qm at -160(%rbp) */
    /* F = flux + 5*c */
    leaq    (,%rbx,4), %rcx
    addq    %rbx, %rcx             /* rcx = 5*c */
    leaq    (%r15,%rcx,8), %rdi    /* F in rdi */
    movsd   -16(%rbp), %xmm0       /* tiny */

    /* m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
    movsd   -216(%rbp), %xmm1
    movsd   -160(%rbp), %xmm2
    minsd   %xmm2, %xmm1
    movsd   -216+32(%rbp), %xmm2
    minsd   %xmm2, %xmm1
    movsd   -160+32(%rbp), %xmm2
    minsd   %xmm2, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lriemann_continue
    /* m < tiny: set F to zero */
    movsd   LC_0P0(%rip), (%rdi)
    movsd   LC_0P0(%rip), 8(%rdi)
    movsd   LC_0P0(%rip), 16(%rdi)
    movsd   LC_0P0(%rip), 24(%rdi)
    movsd   LC_0P0(%rip), 32(%rdi)
    jmp     .Lriemann_done
.Lriemann_continue:
    /* al = sqrt(L[GAMC] * L[PRES] / L[DENS]) */
    movsd   -216+40(%rbp), %xmm2
    mulsd   -216+32(%rbp), %xmm2
    divsd   -216(%rbp), %xmm2
    sqrtsd  %xmm2, %xmm2
    /* ar = sqrt(R[GAMC] * R[PRES] / R[DENS]) */
    movsd   -160+40(%rbp), %xmm3
    mulsd   -160+32(%rbp), %xmm3
    divsd   -160(%rbp), %xmm3
    sqrtsd  %xmm3, %xmm3
    /* sl = min(L[VELX]-al, R[VELX]-ar) */
    movsd   -216+8(%rbp), %xmm4
    subsd   %xmm2, %xmm4
    movsd   -160+8(%rbp), %xmm5
    subsd   %xmm3, %xmm5
    minsd   %xmm5, %xmm4
    /* sr = max(L[VELX]+al, R[VELX]+ar) */
    movsd   -216+8(%rbp), %xmm5
    addsd   %xmm2, %xmm5
    movsd   -160+8(%rbp), %xmm6
    addsd   %xmm3, %xmm6
    maxsd   %xmm6, %xmm5

    /* cons(L, ul) -> ul at -256(%rbp) */
    movsd   -216(%rbp), %xmm0
    movsd   %xmm0, -256(%rbp)
    movsd   -216+8(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -256+8(%rbp)
    movsd   -216+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -256+16(%rbp)
    movsd   -216+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -256+24(%rbp)
    movsd   -216+8(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -216+16(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216+24(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   LC_0P5(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -216+48(%rbp), %xmm1
    movsd   %xmm1, -256+32(%rbp)

    /* cons(R, ur) -> ur at -296(%rbp) */
    movsd   -160(%rbp), %xmm0
    movsd   %xmm0, -296(%rbp)
    movsd   -160+8(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -296+8(%rbp)
    movsd   -160+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -296+16(%rbp)
    movsd   -160+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -296+24(%rbp)
    movsd   -160+8(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   -160+16(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   -160+24(%rbp), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   LC_0P5(%rip), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -160+48(%rbp), %xmm1
    movsd   %xmm1, -296+32(%rbp)

    /* phys(L, ul, fl) -> fl at -336(%rbp) */
    movsd   -216+8(%rbp), %xmm0    /* un */
    movsd   -256(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -336(%rbp)
    movsd   -256+8(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -216+32(%rbp), %xmm1
    movsd   %xmm1, -336+8(%rbp)
    movsd   -256+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -336+16(%rbp)
    movsd   -256+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -336+24(%rbp)
    movsd   -256+32(%rbp), %xmm1
    addsd   -216+32(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -336+32(%rbp)

    /* phys(R, ur, fr) -> fr at -376(%rbp) */
    movsd   -160+8(%rbp), %xmm0    /* un */
    movsd   -296(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -376(%rbp)
    movsd   -296+8(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   -160+32(%rbp), %xmm1
    movsd   %xmm1, -376+8(%rbp)
    movsd   -296+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -376+16(%rbp)
    movsd   -296+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -376+24(%rbp)
    movsd   -296+32(%rbp), %xmm1
    addsd   -160+32(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -376+32(%rbp)

    /* HLL or exact Riemann */
    testl   %edx, %edx
    jz      .Lexact_riemann

    /* HLL */
    ucomisd %xmm4, LC_0P0(%rip)    /* sl > 0? */
    jbe     .Lhll_check_sr
    /* sl > 0: F = fl */
    movsd   -336(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -336+8(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -336+16(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -336+24(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -336+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lhll_check_sr:
    ucomisd %xmm5, LC_0P0(%rip)    /* sr < 0? */
    jae     .Lhll_middle
    /* sr < 0: F = fr */
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -376+8(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -376+16(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -376+24(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -376+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lhll_middle:
    /* F = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl) */
    movsd   %xmm4, %xmm0           /* sl */
    movsd   %xmm5, %xmm1           /* sr */
    subsd   %xmm0, %xmm1           /* sr-sl */
    movsd   %xmm1, -56(%rbp)
    movsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm1           /* sr*sl */
    movsd   %xmm1, -64(%rbp)
    xorl    %ecx, %ecx
.Lhll_loop:
    movsd   -336(%rbp,%rcx,8), %xmm0
    mulsd   %xmm5, %xmm0           /* sr*fl */
    movsd   -376(%rbp,%rcx,8), %xmm1
    mulsd   %xmm4, %xmm1           /* sl*fr */
    subsd   %xmm1, %xmm0
    movsd   -296(%rbp,%rcx,8), %xmm1
    movsd   -256(%rbp,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1           /* ur-ul */
    mulsd   -64(%rbp), %xmm1       /* sr*sl*(ur-ul) */
    addsd   %xmm1, %xmm0
    divsd   -56(%rbp), %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lhll_loop
    jmp     .Lriemann_done

.Lexact_riemann:
    ucomisd %xmm4, LC_0P0(%rip)    /* sl >= 0? */
    jb      .Lcheck_sr_neg
    /* sl >= 0: F = fl */
    movsd   -336(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -336+8(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -336+16(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -336+24(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -336+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lcheck_sr_neg:
    ucomisd %xmm5, LC_0P0(%rip)    /* sr < 0? */
    jae     .Lexact_middle
    /* sr < 0: F = fr */
    movsd   -376(%rbp), %xmm0
    movsd   %xmm0, (%rdi)
    movsd   -376+8(%rbp), %xmm0
    movsd   %xmm0, 8(%rdi)
    movsd   -376+16(%rbp), %xmm0
    movsd   %xmm0, 16(%rdi)
    movsd   -376+24(%rbp), %xmm0
    movsd   %xmm0, 24(%rdi)
    movsd   -376+32(%rbp), %xmm0
    movsd   %xmm0, 32(%rdi)
    jmp     .Lriemann_done
.Lexact_middle:
    /* lm = L[DENS] * (sl - L[VELX]) */
    movsd   -216(%rbp), %xmm0
    movsd   -216+8(%rbp), %xmm1
    movsd   %xmm4, %xmm2
    subsd   %xmm1, %xmm2
    mulsd   %xmm2, %xmm0           /* lm in xmm0 */
    /* rm = R[DENS] * (sr - R[VELX]) */
    movsd   -160(%rbp), %xmm1
    movsd   -160+8(%rbp), %xmm2
    movsd   %xmm5, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   %xmm3, %xmm1           /* rm in xmm1 */
    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm) */
    movsd   %xmm1, %xmm2
    mulsd   -160+8(%rbp), %xmm2
    movsd   %xmm0, %xmm3
    mulsd   -216+8(%rbp), %xmm3
    subsd   %xmm3, %xmm2
    addsd   -216+32(%rbp), %xmm2
    subsd   -160+32(%rbp), %xmm2
    movsd   %xmm1, %xmm3
    subsd   %xmm0, %xmm3           /* rm - lm */
    divsd   %xmm3, %xmm2           /* contact in xmm2 */
    /* pstar = lm*(contact - L[VELX]) + L[PRES] */
    movsd   %xmm2, %xmm3
    subsd   -216+8(%rbp), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   -216+32(%rbp), %xmm3   /* pstar in xmm3 */
    /* if (contact >= 0) */
    ucomisd %xmm2, LC_0P0(%rip)
    jb      .Lcontact_neg
    /* star(L, ul, sl, contact, pstar, us) -> us at -416(%rbp) */
    /* numer = sl - L[VELX], denom = sl - contact */
    movsd   %xmm4, %xmm0
    subsd   -216+8(%rbp), %xmm0
    movsd   %xmm0, -48(%rbp)       /* numer */
    movsd   %xmm4, %xmm1
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -56(%rbp)       /* denom */
    divsd   %xmm1, %xmm0           /* numer/denom */
    /* us[0] = L[DENS] * numer/denom */
    movsd   -216(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -416(%rbp)
    /* us[2] = ul[2] * numer/denom */
    movsd   -256+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -416+16(%rbp)
    /* us[3] = ul[3] * numer/denom */
    movsd   -256+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -416+24(%rbp)
    /* us[1] = us[0] * contact */
    movsd   -416(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -416+8(%rbp)
    /* us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom */
    movsd   -256+32(%rbp), %xmm0
    mulsd   -48(%rbp), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -216+32(%rbp), %xmm1
    mulsd   -216+8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   -56(%rbp), %xmm0
    movsd   %xmm0, -416+32(%rbp)
    /* F = fl + sl*(us - ul) */
    xorl    %ecx, %ecx
.Lflux_loop_pos:
    movsd   -336(%rbp,%rcx,8), %xmm0
    movsd   -416(%rbp,%rcx,8), %xmm1
    movsd   -256(%rbp,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lflux_loop_pos
    jmp     .Lriemann_done

.Lcontact_neg:
    /* star(R, ur, sr, contact, pstar, us) */
    movsd   %xmm5, %xmm0
    subsd   -160+8(%rbp), %xmm0
    movsd   %xmm0, -48(%rbp)
    movsd   %xmm5, %xmm1
    subsd   %xmm2, %xmm1
    movsd   %xmm1, -56(%rbp)
    divsd   %xmm1, %xmm0
    /* us[0] = R[DENS] * numer/denom */
    movsd   -160(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -416(%rbp)
    /* us[2] = ur[2] * numer/denom */
    movsd   -296+16(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -416+16(%rbp)
    /* us[3] = ur[3] * numer/denom */
    movsd   -296+24(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, -416+24(%rbp)
    /* us[1] = us[0] * contact */
    movsd   -416(%rbp), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, -416+8(%rbp)
    /* us[4] = (ur[4]*numer + pstar*contact - R[PRES]*R[VELX]) / denom */
    movsd   -296+32(%rbp), %xmm0
    mulsd   -48(%rbp), %xmm0
    movsd   %xmm3, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -160+32(%rbp), %xmm1
    mulsd   -160+8(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    divsd   -56(%rbp), %xmm0
    movsd   %xmm0, -416+32(%rbp)
    /* F = fr + sr*(us - ur) */
    xorl    %ecx, %ecx
.Lflux_loop_neg:
    movsd   -376(%rbp,%rcx,8), %xmm0
    movsd   -416(%rbp,%rcx,8), %xmm1
    movsd   -296(%rbp,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lflux_loop_neg

.Lriemann_done:
    /* Artificial viscosity */
    movsd   -40(%rbp), %xmm0
    ucomisd %xmm0, LC_0P0(%rip)
    je      .Lskip_visc
    movsd   8(%r10), %xmm1
    movsd   8(%r11), %xmm2
    subsd   %xmm2, %xmm1
    ucomisd %xmm1, LC_0P0(%rip)
    jbe     .Lskip_visc
    mulsd   %xmm0, %xmm1           /* nu in xmm1 */
    /* cons(a, ua) -> ua at -456(%rbp) */
    movsd   (%r10), %xmm0
    movsd   %xmm0, -456(%rbp)
    movsd   8(%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, -456+8(%rbp)
    movsd   16(%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, -456+16(%rbp)
    movsd   24(%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, -456+24(%rbp)
    movsd   8(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%r10), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%r10), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   LC_0P5(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   48(%r10), %xmm2
    movsd   %xmm2, -456+32(%rbp)
    /* cons(b, ub) -> ub at -496(%rbp) */
    movsd   (%r11), %xmm0
    movsd   %xmm0, -496(%rbp)
    movsd   8(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, -496+8(%rbp)
    movsd   16(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, -496+16(%rbp)
    movsd   24(%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, -496+24(%rbp)
    movsd   8(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   16(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   24(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   LC_0P5(%rip), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   48(%r11), %xmm2
    movsd   %xmm2, -496+32(%rbp)
    /* F[v] += nu * (ua[v] - ub[v]) */
    xorl    %ecx, %ecx
.Lvisc_loop:
    movsd   -456(%rbp,%rcx,8), %xmm0
    movsd   -496(%rbp,%rcx,8), %xmm2
    subsd   %xmm2, %xmm0
    mulsd   %xmm1, %xmm0
    movsd   (%rdi,%rcx,8), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdi,%rcx,8)
    addq    $8, %rcx
    cmpq    $40, %rcx
    jne     .Lvisc_loop
.Lskip_visc:

.Lskip_flux:
    /* Copy qp to prevp for next iteration */
    /* qp at -104(%rbp), prevp at -216(%rbp) */
    movsd   -104(%rbp), %xmm0
    movsd   %xmm0, -216(%rbp)
    movsd   -104+8(%rbp), %xmm0
    movsd   %xmm0, -216+8(%rbp)
    movsd   -104+16(%rbp), %xmm0
    movsd   %xmm0, -216+16(%rbp)
    movsd   -104+24(%rbp), %xmm0
    movsd   %xmm0, -216+24(%rbp)
    movsd   -104+32(%rbp), %xmm0
    movsd   %xmm0, -216+32(%rbp)
    movsd   -104+40(%rbp), %xmm0
    movsd   %xmm0, -216+40(%rbp)
    movsd   -104+48(%rbp), %xmm0
    movsd   %xmm0, -216+48(%rbp)

    incq    %rbx
    cmpq    %r10, %rbx
    jle     .Lmain_loop

    /* Epilogue */
    addq    $1024, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux
