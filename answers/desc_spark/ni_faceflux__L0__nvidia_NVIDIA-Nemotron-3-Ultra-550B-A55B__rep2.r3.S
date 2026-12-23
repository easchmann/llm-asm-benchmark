.section .rodata
/* Constants for flattening */
CONST_ABS_MASK: .quad 0x7fffffffffffffff
CONST_1e_99: .double 1e-99
CONST_0_85: .double 0.85
CONST_0_10: .double 0.10
CONST_0_75: .double 0.75
CONST_0_50: .double 0.50
CONST_1_0: .double 1.0
CONST_0_0: .double 0.0

/* Constants for reconstruct */
CONST_13_12: .double 1.0833333333333333
CONST_0_25: .double 0.25
CONST_0_1: .double 0.1
CONST_0_6: .double 0.6
CONST_0_3: .double 0.3
CONST_1e_36: .double 1e-36
CONST_0_5: .double 0.5
CONST_2_0: .double 2.0
CONST_4_0: .double 4.0
CONST_5_0: .double 5.0
CONST_6_0: .double 6.0
CONST_7_0: .double 7.0
CONST_11_0: .double 11.0
CONST_3_0: .double 3.0
CONST_MINUS_1_0: .double -1.0
CONST_MINUS_2_0: .double -2.0
CONST_MINUS_3_0: .double -3.0
CONST_MINUS_4_0: .double -4.0
CONST_MINUS_5_0: .double -5.0
CONST_MINUS_7_0: .double -7.0
CONST_MINUS_11_0: .double -11.0
CONST_1_5: .double 1.5
CONST_MINUS_0_5: .double -0.5

/* Constants for riemann/cons/phys */
CONST_0_5_HALF: .double 0.5
CONST_2_0_D: .double 2.0

.section .text
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    /* Prologue: Save callee-saved registers */
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    /* Stack frame for locals (aligned to 16 bytes) */
    subq $1088, %rsp        /* 1088 % 16 == 0 */

    /* Save arguments to registers/stack */
    movq %rdi, %r12         /* n */
    movq %rsi, %r13         /* q */
    movq %rdx, %r14         /* shock */
    movq %rcx, %r15         /* hybrid */
    movsd %xmm0, -56(%rbp)  /* tiny */
    movsd %xmm1, -64(%rbp)  /* smalldens */
    movsd %xmm2, -72(%rbp)  /* smallpres */
    movsd %xmm3, -80(%rbp)  /* cvisc */
    movq %r8, -88(%rbp)     /* flux */

    /* Loop initialization: c = -1 */
    movq $-1, %rbx          /* c */
    /* Base pointer for cell c: q + 56*(c+3). For c=-1: q + 56*2 = q + 112 */
    leaq 112(%r13), %rdi    /* rdi = &q[7*(c+3)] */

    /* Main loop over c = -1 .. n */
.loop_c:
    /* ==================== flattening(q, c) ==================== */
    /* rdi points to cell c (Q(c,0) at offset 0) */
    /* dp = Q(c+1, PRES) - Q(c-1, PRES) */
    /* Q(c+1, PRES) at 56+32=88, Q(c-1, PRES) at -56+32=-24 */
    movsd 88(%rdi), %xmm0
    movsd -24(%rdi), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm1
    andpd CONST_ABS_MASK(%rip), %xmm1   /* |dp| in xmm1 */

    /* dp2 = Q(c+2, PRES) - Q(c-2, PRES) */
    /* Q(c+2, PRES) at 112+32=144, Q(c-2, PRES) at -112+32=-80 */
    movsd 144(%rdi), %xmm2
    movsd -80(%rdi), %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, %xmm3
    andpd CONST_ABS_MASK(%rip), %xmm3   /* |dp2| in xmm3 */

    /* b = |dp| / max(|dp2|, 1e-99) */
    movsd CONST_1e_99(%rip), %xmm4
    maxsd %xmm4, %xmm3
    divsd %xmm3, %xmm1            /* xmm1 = b */

    /* z = |dp| / (Q(c, GAMC) * Q(c, PRES)) */
    /* |dp| is in xmm1? No, xmm1 is now b. Need original |dp|. */
    /* Recompute |dp| or save it. Save to stack. */
    movsd %xmm1, -360(%rbp)       /* save b */
    /* Recompute |dp| */
    movsd 88(%rdi), %xmm0
    movsd -24(%rdi), %xmm1
    subsd %xmm1, %xmm0
    andpd CONST_ABS_MASK(%rip), %xmm0   /* |dp| in xmm0 */
    movsd 32(%rdi), %xmm2         /* PRES */
    movsd 40(%rdi), %xmm3         /* GAMC */
    mulsd %xmm2, %xmm3
    divsd %xmm3, %xmm0            /* xmm0 = z */
    movsd %xmm0, -368(%rbp)       /* save z */

    /* a = (0.85 - b) / 0.10 */
    movsd -360(%rbp), %xmm1       /* b */
    movsd CONST_0_85(%rip), %xmm2
    subsd %xmm1, %xmm2
    movsd CONST_0_10(%rip), %xmm3
    divsd %xmm3, %xmm2            /* xmm2 = a */

    /* clamp a to [0,1] */
    movsd CONST_0_0(%rip), %xmm3
    maxsd %xmm3, %xmm2
    movsd CONST_1_0(%rip), %xmm3
    minsd %xmm3, %xmm2            /* xmm2 = a_clamped */

    /* f = 1.0 */
    movsd CONST_1_0(%rip), %xmm6  /* f in xmm6 */

    /* if (Q(c+1, VELX) < Q(c, VELX)) */
    /* Q(c+1, VELX) at 56+8=64, Q(c, VELX) at 8 */
    movsd 64(%rdi), %xmm3
    movsd 8(%rdi), %xmm4
    ucomisd %xmm4, %xmm3
    jae .flattening_done
    /* fz = (0.75 - z) / 0.50 */
    movsd -368(%rbp), %xmm5       /* z */
    movsd CONST_0_75(%rip), %xmm7
    subsd %xmm5, %xmm7
    movsd CONST_0_50(%rip), %xmm8
    divsd %xmm8, %xmm7
    /* clamp fz to [0,1] */
    movsd CONST_0_0(%rip), %xmm8
    maxsd %xmm8, %xmm7
    movsd CONST_1_0(%rip), %xmm8
    minsd %xmm8, %xmm7
    /* f = max(a, fz) */
    maxsd %xmm2, %xmm7
    movsd %xmm7, %xmm6
.flattening_done:
    movsd %xmm6, -352(%rbp)       /* save f */

    /* ==================== reconstruct(q, c, f, smalldens, smallpres, qm, qp) ==================== */
    /* Base pointers for cells c-2, c-1, c, c+1, c+2 */
    movq %rdi, %rsi               /* base_i = c */
    leaq -112(%rdi), %rdx         /* base_i2 = c-2 */
    leaq -56(%rdi), %rcx          /* base_i1 = c-1 */
    leaq 56(%rdi), %r8            /* base_ip1 = c+1 */
    leaq 112(%rdi), %r9           /* base_ip2 = c+2 */

    movsd -352(%rbp), %xmm6       /* f */
    movsd -64(%rbp), %xmm7        /* smalldens */
    movsd -72(%rbp), %xmm8        /* smallpres */

    xorl %eax, %eax               /* v = 0 (byte offset) */
.reconstruct_loop:
    /* Load s0..s4 for variable v (v in %rax, scaled by 8) */
    movsd (%rdx, %rax, 8), %xmm0  /* s0 */
    movsd (%rcx, %rax, 8), %xmm1  /* s1 */
    movsd (%rsi, %rax, 8), %xmm2  /* s2 */
    movsd (%r8, %rax, 8), %xmm3   /* s3 */
    movsd (%r9, %rax, 8), %xmm4   /* s4 */

    /* Save s2 to stack (will be clobbered) */
    movsd %xmm2, -392(%rbp)

    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd CONST_2_0(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd CONST_MINUS_7_0(%rip), %xmm9
    mulsd %xmm1, %xmm9
    addsd %xmm9, %xmm5
    movsd CONST_11_0(%rip), %xmm9
    mulsd %xmm2, %xmm9
    addsd %xmm9, %xmm5
    divsd CONST_6_0(%rip), %xmm5   /* cp1 in xmm5 */

    /* cp2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd CONST_MINUS_1_0(%rip), %xmm9
    mulsd %xmm1, %xmm9
    movsd CONST_5_0(%rip), %xmm10
    mulsd %xmm2, %xmm10
    addsd %xmm10, %xmm9
    movsd CONST_2_0(%rip), %xmm10
    mulsd %xmm3, %xmm10
    addsd %xmm10, %xmm9
    divsd CONST_6_0(%rip), %xmm9   /* cp2 in xmm9 */

    /* cp3 = (2*s2 + 5*s3 - s4) / 6 */
    movsd CONST_2_0(%rip), %xmm10
    mulsd %xmm2, %xmm10
    movsd CONST_5_0(%rip), %xmm11
    mulsd %xmm3, %xmm11
    addsd %xmm11, %xmm10
    subsd %xmm4, %xmm10
    divsd CONST_6_0(%rip), %xmm10  /* cp3 in xmm10 */

    /* cm1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd CONST_MINUS_1_0(%rip), %xmm11
    mulsd %xmm0, %xmm11
    movsd CONST_5_0(%rip), %xmm12
    mulsd %xmm1, %xmm12
    addsd %xmm12, %xmm11
    movsd CONST_2_0(%rip), %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    divsd CONST_6_0(%rip), %xmm11  /* cm1 in xmm11 */

    /* cm2 = (2*s1 + 5*s2 - s3) / 6 */
    movsd CONST_2_0(%rip), %xmm12
    mulsd %xmm1, %xmm12
    movsd CONST_5_0(%rip), %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm3, %xmm12
    divsd CONST_6_0(%rip), %xmm12  /* cm2 in xmm12 */

    /* cm3 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd CONST_11_0(%rip), %xmm13
    mulsd %xmm2, %xmm13
    movsd CONST_MINUS_7_0(%rip), %xmm14
    mulsd %xmm3, %xmm14
    addsd %xmm14, %xmm13
    movsd CONST_2_0(%rip), %xmm14
    mulsd %xmm4, %xmm14
    addsd %xmm14, %xmm13
    divsd CONST_6_0(%rip), %xmm13  /* cm3 in xmm13 */

    /* Smoothness indicators b1, b2, b3 */
    /* b1: t = s0 - 2*s1 + s2; u = s0 - 4*s1 + 3*s2 */
    movsd %xmm0, %xmm14
    movsd CONST_MINUS_2_0(%rip), %xmm15
    mulsd %xmm1, %xmm15
    addsd %xmm15, %xmm14
    addsd %xmm2, %xmm14           /* t in xmm14 */
    movsd %xmm0, %xmm15
    movsd CONST_MINUS_4_0(%rip), %xmm0
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm15
    movsd CONST_3_0(%rip), %xmm0
    mulsd %xmm2, %xmm0
    addsd %xmm0, %xmm15           /* u in xmm15 */
    /* b1 = 13/12 * t^2 + 1/4 * u^2 */
    mulsd %xmm14, %xmm14
    mulsd %xmm15, %xmm15
    movsd CONST_13_12(%rip), %xmm0
    mulsd %xmm14, %xmm0
    movsd CONST_0_25(%rip), %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0           /* b1 in xmm0 */
    movsd %xmm0, -376(%rbp)       /* save b1 */

    /* b2: t = s1 - 2*s2 + s3; u = s1 - s3 */
    movsd %xmm1, %xmm14
    movsd CONST_MINUS_2_0(%rip), %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14
    addsd %xmm3, %xmm14           /* t in xmm14 */
    movsd %xmm1, %xmm15
    subsd %xmm3, %xmm15           /* u in xmm15 */
    mulsd %xmm14, %xmm14
    mulsd %xmm15, %xmm15
    movsd CONST_13_12(%rip), %xmm0
    mulsd %xmm14, %xmm0
    movsd CONST_0_25(%rip), %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0           /* b2 in xmm0 */
    movsd %xmm0, -384(%rbp)       /* save b2 */

    /* b3: t = s2 - 2*s3 + s4; u = 3*s2 - 4*s3 + s4 */
    movsd %xmm2, %xmm14
    movsd CONST_MINUS_2_0(%rip), %xmm15
    mulsd %xmm3, %xmm15
    addsd %xmm15, %xmm14
    addsd %xmm4, %xmm14           /* t in xmm14 */
    movsd CONST_3_0(%rip), %xmm15
    mulsd %xmm2, %xmm15
    movsd CONST_MINUS_4_0(%rip), %xmm0
    mulsd %xmm3, %xmm0
    addsd %xmm0, %xmm15
    addsd %xmm4, %xmm15           /* u in xmm15 */
    mulsd %xmm14, %xmm14
    mulsd %xmm15, %xmm15
    movsd CONST_13_12(%rip), %xmm0
    mulsd %xmm14, %xmm0
    movsd CONST_0_25(%rip), %xmm14
    mulsd %xmm15, %xmm14
    addsd %xmm14, %xmm0           /* b3 in xmm0 */
    movsd %xmm0, -392(%rbp)       /* save b3 (overwrites s2 save, ok) */

    /* Load b1, b2, b3 */
    movsd -376(%rbp), %xmm14      /* b1 */
    movsd -384(%rbp), %xmm15      /* b2 */
    movsd -392(%rbp), %xmm0       /* b3 */

    /* tau = |b1 - b3| */
    movsd %xmm14, %xmm1
    subsd %xmm0, %xmm1
    andpd CONST_ABS_MASK(%rip), %xmm1   /* tau in xmm1 */

    /* b1 = 1.0 + tau / (b1 + 1e-36) */
    movsd CONST_1e_36(%rip), %xmm0
    addsd %xmm14, %xmm0
    divsd %xmm0, %xmm1
    addsd CONST_1_0(%rip), %xmm1
    movsd %xmm1, -376(%rbp)       /* new b1 */

    /* b2 = 1.0 + tau / (b2 + 1e-36) */
    movsd CONST_1e_36(%rip), %xmm0
    addsd %xmm15, %xmm0
    divsd %xmm0, %xmm1
    addsd CONST_1_0(%rip), %xmm1
    movsd %xmm1, -384(%rbp)       /* new b2 */

    /* b3 = 1.0 + tau / (b3 + 1e-36) */
    movsd CONST_1e_36(%rip), %xmm0
    addsd -392(%rbp), %xmm0
    divsd %xmm0, %xmm1
    addsd CONST_1_0(%rip), %xmm1
    movsd %xmm1, -392(%rbp)       /* new b3 */

    /* Load new b1, b2, b3 */
    movsd -376(%rbp), %xmm14      /* b1 */
    movsd -384(%rbp), %xmm15      /* b2 */
    movsd -392(%rbp), %xmm0       /* b3 */

    /* up weights: w1 = 0.1*b1, w2 = 0.6*b2, w3 = 0.3*b3 */
    movsd CONST_0_1(%rip), %xmm1
    mulsd %xmm14, %xmm1           /* w1 */
    movsd CONST_0_6(%rip), %xmm2
    mulsd %xmm15, %xmm2           /* w2 */
    movsd CONST_0_3(%rip), %xmm3
    mulsd %xmm0, %xmm3            /* w3 */
    movsd %xmm1, %xmm4
    addsd %xmm2, %xmm4
    addsd %xmm3, %xmm4            /* sum in xmm4 */
    divsd %xmm4, %xmm1
    divsd %xmm4, %xmm2
    divsd %xmm4, %xmm3
    /* up = w1*cp1 + w2*cp2 + w3*cp3 */
    mulsd %xmm5, %xmm1
    mulsd %xmm9, %xmm2
    mulsd %xmm10, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1            /* up in xmm1 */

    /* um weights: w1 = 0.3*b1, w2 = 0.6*b2, w3 = 0.1*b3 */
    movsd CONST_0_3(%rip), %xmm2
    mulsd %xmm14, %xmm2           /* w1 */
    movsd CONST_0_6(%rip), %xmm3
    mulsd %xmm15, %xmm3           /* w2 */
    movsd CONST_0_1(%rip), %xmm4
    mulsd %xmm0, %xmm4            /* w3 */
    movsd %xmm2, %xmm5
    addsd %xmm3, %xmm5
    addsd %xmm4, %xmm5            /* sum in xmm5 */
    divsd %xmm5, %xmm2
    divsd %xmm5, %xmm3
    divsd %xmm5, %xmm4
    /* um = w1*cm1 + w2*cm2 + w3*cm3 */
    mulsd %xmm11, %xmm2
    mulsd %xmm12, %xmm3
    mulsd %xmm13, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2            /* um in xmm2 */

    /* um = f*um + (1-f)*s2; up = f*up + (1-f)*s2 */
    movsd %xmm6, %xmm3            /* f */
    movsd CONST_1_0(%rip), %xmm4
    subsd %xmm3, %xmm4            /* 1-f */
    mulsd %xmm3, %xmm2            /* f*um */
    movsd -392(%rbp), %xmm0       /* reload s2 (saved at -392 before b3 calc? Wait -392 used for b3. Need separate slot.) */
    /* Use -400 for s2 save */
    movsd -400(%rbp), %xmm0       /* s2 */
    mulsd %xmm4, %xmm0            /* (1-f)*s2 */
    addsd %xmm0, %xmm2            /* um in xmm2 */
    /* up */
    mulsd %xmm3, %xmm1            /* f*up */
    movsd -400(%rbp), %xmm0       /* s2 */
    mulsd %xmm4, %xmm0            /* (1-f)*s2 */
    addsd %xmm0, %xmm1            /* up in xmm1 */

    /* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
    movsd %xmm1, %xmm3
    movsd -400(%rbp), %xmm0       /* s2 */
    subsd %xmm0, %xmm3            /* up - s2 */
    movsd -400(%rbp), %xmm4       /* s2 */
    subsd %xmm2, %xmm4            /* s2 - um */
    mulsd %xmm4, %xmm3
    ucomisd CONST_0_0(%rip), %xmm3
    ja .reconstruct_store
    /* condition true: set both to s2 */
    movsd -400(%rbp), %xmm1
    movsd %xmm1, %xmm2
.reconstruct_store:
    /* Store qm[v] = um, qp[v] = up */
    /* qm at -272(%rbp), qp at -344(%rbp) */
    movsd %xmm2, -272(%rbp, %rax, 1)   /* qm */
    movsd %xmm1, -344(%rbp, %rax, 1)   /* qp */

    addq $8, %rax
    cmpq $56, %rax
    jne .reconstruct_loop

    /* Apply floor to density and pressure in qm and qp */
    /* DENS=0, PRES=4 (offset 32) */
    movsd -272(%rbp), %xmm0       /* qm[DENS] */
    movsd -64(%rbp), %xmm1        /* smalldens */
    maxsd %xmm1, %xmm0
    movsd %xmm0, -272(%rbp)
    movsd -240(%rbp), %xmm0       /* qm[PRES] (-272+32) */
    movsd -72(%rbp), %xmm1        /* smallpres */
    maxsd %xmm1, %xmm0
    movsd %xmm0, -240(%rbp)

    movsd -344(%rbp), %xmm0       /* qp[DENS] */
    movsd -64(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -344(%rbp)
    movsd -312(%rbp), %xmm0       /* qp[PRES] (-344+32) */
    movsd -72(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, -312(%rbp)

    /* ==================== if (c >= 0) riemann and viscosity ==================== */
    testq %rbx, %rbx
    jl .skip_riemann

    /* Compute hll = hybrid && (shock[c] || shock[c+1]) */
    movq %r15, %rax               /* hybrid */
    testq %rax, %rax
    jz .hll_false
    movq %r14, %rdx               /* shock */
    movl (%rdx, %rbx, 8), %eax    /* shock[c] */
    testl %eax, %eax
    jnz .hll_true
    movl 8(%rdx, %rbx, 8), %eax   /* shock[c+1] */
    testl %eax, %eax
    jz .hll_false
.hll_true:
    movq $1, %rax
    jmp .hll_done
.hll_false:
    movq $0, %rax
.hll_done:
    movq %rax, -408(%rbp)         /* hll */

    /* ==================== riemann(prevp, qm, hll, tiny, F) ==================== */
    /* L = prevp (-200), R = qm (-272), hll in -408, tiny in -56, F = flux + 5*c */
    /* We'll use stack slots for ul, ur, fl, fr, us (5 doubles each) */
    /* ul: -448 .. -408, ur: -488 .. -448, fl: -528 .. -488, fr: -568 .. -528, us: -608 .. -568 */
    /* m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
    movsd -200(%rbp), %xmm0       /* L[DENS] */
    movsd -272(%rbp), %xmm1       /* R[DENS] */
    minsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1       /* L[PRES] (-200+32) */
    minsd %xmm1, %xmm0
    movsd -240(%rbp), %xmm1       /* R[PRES] (-272+32) */
    minsd %xmm1, %xmm0            /* m in xmm0 */
    movsd -56(%rbp), %xmm1        /* tiny */
    ucomisd %xmm1, %xmm0
    ja .riemann_nonzero           /* if m >= tiny */
    /* m < tiny: F = 0 */
    movq -88(%rbp), %rax          /* flux */
    leaq (%rax, %rbx, 8), %rdx    /* flux + 5*c? Wait flux is double*, 5*c elements. */
    /* flux[5*c + v]. c in rbx. 5*c*8 = 40*c bytes. */
    leaq (%rax, %rbx, 8), %rdx    /* This is flux + c*8. Wrong. Need flux + 40*c. */
    /* rbx is c. Compute 40*c = c*32 + c*8. */
    leaq (%rax, %rbx, 8), %rdx    /* flux + 8*c */
    leaq (%rdx, %rbx, 4), %rdx    /* flux + 8*c + 32*c = 40*c. Correct. */
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdx)
    movsd %xmm0, 8(%rdx)
    movsd %xmm0, 16(%rdx)
    movsd %xmm0, 24(%rdx)
    movsd %xmm0, 32(%rdx)
    jmp .riemann_done

.riemann_nonzero:
    /* al = sqrt(L[GAMC] * L[PRES] / L[DENS]) */
    movsd -160(%rbp), %xmm1       /* L[GAMC] (-200+40) */
    movsd -168(%rbp), %xmm2       /* L[PRES] */
    mulsd %xmm2, %xmm1
    movsd -200(%rbp), %xmm2       /* L[DENS] */
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1           /* al in xmm1 */

    /* ar = sqrt(R[GAMC] * R[PRES] / R[DENS]) */
    movsd -232(%rbp), %xmm2       /* R[GAMC] (-272+40) */
    movsd -240(%rbp), %xmm3       /* R[PRES] */
    mulsd %xmm3, %xmm2
    movsd -272(%rbp), %xmm3       /* R[DENS] */
    divsd %xmm3, %xmm2
    sqrtsd %xmm2, %xmm2           /* ar in xmm2 */

    /* sl = min(L[VELX] - al, R[VELX] - ar) */
    movsd -192(%rbp), %xmm3       /* L[VELX] (-200+8) */
    subsd %xmm1, %xmm3
    movsd -264(%rbp), %xmm4       /* R[VELX] (-272+8) */
    subsd %xmm2, %xmm4
    minsd %xmm4, %xmm3            /* sl in xmm3 */

    /* sr = max(L[VELX] + al, R[VELX] + ar) */
    movsd -192(%rbp), %xmm4       /* L[VELX] */
    addsd %xmm1, %xmm4
    movsd -264(%rbp), %xmm5       /* R[VELX] */
    addsd %xmm2, %xmm5
    maxsd %xmm5, %xmm4            /* sr in xmm4 */

    /* cons(L, ul) -> ul at -448 */
    /* u[0] = dens */
    movsd -200(%rbp), %xmm0
    movsd %xmm0, -448(%rbp)
    /* u[1] = dens * velx */
    movsd -192(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -440(%rbp)
    /* u[2] = dens * vely */
    movsd -184(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -432(%rbp)
    /* u[3] = dens * velz */
    movsd -176(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -424(%rbp)
    /* u[4] = 0.5*dens*(velx^2+vely^2+velz^2) + rhoe */
    movsd -192(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    movsd -184(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd -176(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd CONST_0_5_HALF(%rip), %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -152(%rbp), %xmm6       /* L[RHOE] (-200+48) */
    addsd %xmm6, %xmm5
    movsd %xmm5, -416(%rbp)

    /* cons(R, ur) -> ur at -488 */
    movsd -272(%rbp), %xmm0
    movsd %xmm0, -488(%rbp)
    movsd -264(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -480(%rbp)
    movsd -256(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -472(%rbp)
    movsd -248(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -464(%rbp)
    movsd -264(%rbp), %xmm5
    mulsd %xmm5, %xmm5
    movsd -256(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd -248(%rbp), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd CONST_0_5_HALF(%rip), %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd -224(%rbp), %xmm6       /* R[RHOE] */
    addsd %xmm6, %xmm5
    movsd %xmm5, -456(%rbp)

    /* phys(L, ul, fl) -> fl at -528 */
    /* un = L[VELX] */
    movsd -192(%rbp), %xmm0       /* un */
    /* f[v] = u[v] * un */
    movsd -448(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -528(%rbp)
    movsd -440(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -520(%rbp)
    movsd -432(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -512(%rbp)
    movsd -424(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -504(%rbp)
    movsd -416(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -496(%rbp)
    /* f[1] += L[PRES] */
    movsd -168(%rbp), %xmm1
    addsd %xmm1, -520(%rbp)
    /* f[4] = (u[4] + L[PRES]) * un */
    movsd -416(%rbp), %xmm1
    addsd -168(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -496(%rbp)

    /* phys(R, ur, fr) -> fr at -568 */
    movsd -264(%rbp), %xmm0       /* un */
    movsd -488(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -568(%rbp)
    movsd -480(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -560(%rbp)
    movsd -472(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -552(%rbp)
    movsd -464(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -544(%rbp)
    movsd -456(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -536(%rbp)
    movsd -240(%rbp), %xmm1
    addsd %xmm1, -560(%rbp)
    movsd -456(%rbp), %xmm1
    addsd -240(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -536(%rbp)

    /* Branch on hll */
    movq -408(%rbp), %rax
    testq %rax, %rax
    jz .riemann_exact

    /* HLL branch */
    /* if (sl > 0) F = fl */
    ucomisd CONST_0_0(%rip), %xmm3
    ja .riemann_F_fl
    /* else if (sr < 0) F = fr */
    ucomisd %xmm4, CONST_0_0(%rip)
    ja .riemann_F_fr
    /* else F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl) */
    movsd %xmm4, %xmm5            /* sr */
    mulsd -528(%rbp), %xmm5       /* sr*fl[0] */
    movsd %xmm3, %xmm6            /* sl */
    mulsd -568(%rbp), %xmm6       /* sl*fr[0] */
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6            /* sr*sl */
    movsd -488(%rbp), %xmm7       /* ur[0] */
    subsd -448(%rbp), %xmm7       /* ur[0]-ul[0] */
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    movsd %xmm4, %xmm6
    subsd %xmm3, %xmm6            /* sr-sl */
    divsd %xmm6, %xmm5
    /* Store F[0] and loop for v=1..4 */
    movq -88(%rbp), %rax
    leaq (%rax, %rbx, 8), %rdx
    leaq (%rdx, %rbx, 4), %rdx
    movsd %xmm5, (%rdx)
    /* v=1 */
    movsd %xmm4, %xmm5
    mulsd -520(%rbp), %xmm5
    movsd %xmm3, %xmm6
    mulsd -560(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    movsd -480(%rbp), %xmm7
    subsd -440(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    divsd %xmm6, %xmm5
    movsd %xmm5, 8(%rdx)
    /* v=2 */
    movsd %xmm4, %xmm5
    mulsd -512(%rbp), %xmm5
    movsd %xmm3, %xmm6
    mulsd -552(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    movsd -472(%rbp), %xmm7
    subsd -432(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    divsd %xmm6, %xmm5
    movsd %xmm5, 16(%rdx)
    /* v=3 */
    movsd %xmm4, %xmm5
    mulsd -504(%rbp), %xmm5
    movsd %xmm3, %xmm6
    mulsd -544(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    movsd -464(%rbp), %xmm7
    subsd -424(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    divsd %xmm6, %xmm5
    movsd %xmm5, 24(%rdx)
    /* v=4 */
    movsd %xmm4, %xmm5
    mulsd -496(%rbp), %xmm5
    movsd %xmm3, %xmm6
    mulsd -536(%rbp), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd %xmm3, %xmm6
    movsd -456(%rbp), %xmm7
    subsd -416(%rbp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5
    divsd %xmm6, %xmm5
    movsd %xmm5, 32(%rdx)
    jmp .riemann_done

.riemann_F_fl:
    /* F = fl */
    movq -88(%rbp), %rax
    leaq (%rax, %rbx, 8), %rdx
    leaq (%rdx, %rbx, 4), %rdx
    movsd -528(%rbp), %xmm0
    movsd %xmm0, (%rdx)
    movsd -520(%rbp), %xmm0
    movsd %xmm0, 8(%rdx)
    movsd -512(%rbp), %xmm0
    movsd %xmm0, 16(%rdx)
    movsd -504(%rbp), %xmm0
    movsd %xmm0, 24(%rdx)
    movsd -496(%rbp), %xmm0
    movsd %xmm0, 32(%rdx)
    jmp .riemann_done

.riemann_F_fr:
    /* F = fr */
    movq -88(%rbp), %rax
    leaq (%rax, %rbx, 8), %rdx
    leaq (%rdx, %rbx, 4), %rdx
    movsd -568(%rbp), %xmm0
    movsd %xmm0, (%rdx)
    movsd -560(%rbp), %xmm0
    movsd %xmm0, 8(%rdx)
    movsd -552(%rbp), %xmm0
    movsd %xmm0, 16(%rdx)
    movsd -544(%rbp), %xmm0
    movsd %xmm0, 24(%rdx)
    movsd -536(%rbp), %xmm0
    movsd %xmm0, 32(%rdx)
    jmp .riemann_done

.riemann_exact:
    /* Exact Riemann solver */
    /* if (sl >= 0) F = fl */
    ucomisd CONST_0_0(%rip), %xmm3
    jbe .riemann_F_fl
    /* else if (sr < 0) F = fr */
    ucomisd %xmm4, CONST_0_0(%rip)
    ja .riemann_F_fr
    /* else */
    /* lm = L[DENS] * (sl - L[VELX]) */
    movsd -200(%rbp), %xmm5       /* L[DENS] */
    movsd %xmm3, %xmm6            /* sl */
    subsd -192(%rbp), %xmm6       /* sl - L[VELX] */
    mulsd %xmm6, %xmm5            /* lm in xmm5 */
    /* rm = R[DENS] * (sr - R[VELX]) */
    movsd -272(%rbp), %xmm6       /* R[DENS] */
    movsd %xmm4, %xmm7            /* sr */
    subsd -264(%rbp), %xmm7       /* sr - R[VELX] */
    mulsd %xmm7, %xmm6            /* rm in xmm6 */
    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm) */
    movsd %xmm6, %xmm0
    mulsd -264(%rbp), %xmm0       /* rm*R[VELX] */
    movsd %xmm5, %xmm1
    mulsd -192(%rbp), %xmm1       /* lm*L[VELX] */
    subsd %xmm1, %xmm0
    movsd -168(%rbp), %xmm1       /* L[PRES] */
    addsd %xmm1, %xmm0
    movsd -240(%rbp), %xmm1       /* R[PRES] */
    subsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1            /* rm - lm */
    divsd %xmm1, %xmm0            /* contact in xmm0 */
    /* pstar = lm * (contact - L[VELX]) + L[PRES] */
    movsd %xmm0, %xmm1
    subsd -192(%rbp), %xmm1
    mulsd %xmm5, %xmm1
    addsd -168(%rbp), %xmm1       /* pstar in xmm1 */
    /* if (contact >= 0) */
    ucomisd CONST_0_0(%rip), %xmm0
    jb .riemann_star_R
    /* star(L, ul, sl, contact, pstar, us) -> us at -608 */
    /* us[0] = L[DENS] * (sl - L[VELX]) / (sl - contact) */
    movsd -200(%rbp), %xmm2
    movsd %xmm3, %xmm5            /* sl */
    subsd -192(%rbp), %xmm5       /* sl - L[VELX] */
    movsd %xmm3, %xmm6            /* sl */
    subsd %xmm0, %xmm6            /* sl - contact */
    divsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -608(%rbp)       /* us[0] */
    /* us[2] = ul[2] * (sl - L[VELX]) / (sl - contact) */
    movsd -432(%rbp), %xmm2       /* ul[2] */
    mulsd %xmm5, %xmm2            /* xmm5 has numer/denom */
    movsd %xmm2, -592(%rbp)       /* us[2] */
    /* us[3] = ul[3] * ... */
    movsd -424(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, -584(%rbp)       /* us[3] */
    /* us[1] = us[0] * contact */
    movsd %xmm5, %xmm2            /* us[0] */
    mulsd %xmm0, %xmm2
    movsd %xmm2, -600(%rbp)       /* us[1] */
    /* us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom */
    /* numer = sl - L[VELX] (in xmm5 before mult? xmm5 = numer/denom * L[DENS]? No) */
    /* Recompute numer/denom */
    movsd %xmm3, %xmm5
    subsd -192(%rbp), %xmm5       /* numer */
    movsd %xmm3, %xmm6
    subsd %xmm0, %xmm6            /* denom */
    movsd -416(%rbp), %xmm2       /* ul[4] */
    mulsd %xmm5, %xmm2
    movsd %xmm1, %xmm7            /* pstar */
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm2
    movsd -168(%rbp), %xmm7       /* L[PRES] */
    mulsd -192(%rbp), %xmm7       /* L[PRES]*L[VELX] */
    subsd %xmm7, %xmm2
    divsd %xmm6, %xmm2
    movsd %xmm2, -576(%rbp)       /* us[4] */
    /* F = fl + sl * (us - ul) */
    movq -88(%rbp), %rax
    leaq (%rax, %rbx, 8), %rdx
    leaq (%rdx, %rbx, 4), %rdx
    /* v=0 */
    movsd -608(%rbp), %xmm2       /* us[0] */
    subsd -448(%rbp), %xmm2       /* us[0]-ul[0] */
    mulsd %xmm3, %xmm2            /* sl*(us-ul) */
    addsd -528(%rbp), %xmm2       /* +fl[0] */
    movsd %xmm2, (%rdx)
    /* v=1 */
    movsd -600(%rbp), %xmm2
    subsd -440(%rbp), %xmm2
    mulsd %xmm3, %xmm2
    addsd -520(%rbp), %xmm2
    movsd %xmm2, 8(%rdx)
    /* v=2 */
    movsd -592(%rbp), %xmm2
    subsd -432(%rbp), %xmm2
    mulsd %xmm3, %xmm2
    addsd -512(%rbp), %xmm2
    movsd %xmm2, 16(%rdx)
    /* v=3 */
    movsd -584(%rbp), %xmm2
    subsd -424(%rbp), %xmm2
    mulsd %xmm3, %xmm2
    addsd -504(%rbp), %xmm2
    movsd %xmm2, 24(%rdx)
    /* v=4 */
    movsd -576(%rbp), %xmm2
    subsd -416(%rbp), %xmm2
    mulsd %xmm3, %xmm2
    addsd -496(%rbp), %xmm2
    movsd %xmm2, 32(%rdx)
    jmp .riemann_done

.riemann_star_R:
    /* star(R, ur, sr, contact, pstar, us) */
    /* us[0] = R[DENS] * (sr - R[VELX]) / (sr - contact) */
    movsd -272(%rbp), %xmm2
    movsd %xmm4, %xmm5            /* sr */
    subsd -264(%rbp), %xmm5       /* sr - R[VELX] */
    movsd %xmm4, %xmm6            /* sr */
    subsd %xmm0, %xmm6            /* sr - contact */
    divsd %xmm6, %xmm5
    mulsd %xmm2, %xmm5
    movsd %xmm5, -608(%rbp)
    /* us[2] = ur[2] * ... */
    movsd -472(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, -592(%rbp)
    /* us[3] = ur[3] * ... */
    movsd -464(%rbp), %xmm2
    mulsd %xmm5, %xmm2
    movsd %xmm2, -584(%rbp)
    /* us[1] = us[0] * contact */
    movsd %xmm5, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -600(%rbp)
    /* us[4] = (ur[4]*numer + pstar*contact - R[PRES]*R[VELX]) / denom */
    movsd %xmm4, %xmm5
    subsd -264(%rbp), %xmm5       /* numer */
    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6            /* denom */
    movsd -456(%rbp), %xmm2       /* ur[4] */
    mulsd %xmm5, %xmm2
    movsd %xmm1, %xmm7            /* pstar */
    mulsd %xmm0, %xmm7
    addsd %xmm7, %xmm2
    movsd -240(%rbp), %xmm7       /* R[PRES] */
    mulsd -264(%rbp), %xmm7
    subsd %xmm7, %xmm2
    divsd %xmm6, %xmm2
    movsd %xmm2, -576(%rbp)
    /* F = fr + sr * (us - ur) */
    movq -88(%rbp), %rax
    leaq (%rax, %rbx, 8), %rdx
    leaq (%rdx, %rbx, 4), %rdx
    /* v=0 */
    movsd -608(%rbp), %xmm2
    subsd -488(%rbp), %xmm2
    mulsd %xmm4, %xmm2
    addsd -568(%rbp), %xmm2
    movsd %xmm2, (%rdx)
    /* v=1 */
    movsd -600(%rbp), %xmm2
    subsd -480(%rbp), %xmm2
    mulsd %xmm4, %xmm2
    addsd -560(%rbp), %xmm2
    movsd %xmm2, 8(%rdx)
    /* v=2 */
    movsd -592(%rbp), %xmm2
    subsd -472(%rbp), %xmm2
    mulsd %xmm4, %xmm2
    addsd -552(%rbp), %xmm2
    movsd %xmm2, 16(%rdx)
    /* v=3 */
    movsd -584(%rbp), %xmm2
    subsd -464(%rbp), %xmm2
    mulsd %xmm4, %xmm2
    addsd -544(%rbp), %xmm2
    movsd %xmm2, 24(%rdx)
    /* v=4 */
    movsd -576(%rbp), %xmm2
    subsd -456(%rbp), %xmm2
    mulsd %xmm4, %xmm2
    addsd -536(%rbp), %xmm2
    movsd %xmm2, 32(%rdx)

.riemann_done:

    /* ==================== Viscosity ==================== */
    movsd -80(%rbp), %xmm0        /* cvisc */
    ucomisd CONST_0_0(%rip), %xmm0
    je .skip_viscosity
    /* cvisc != 0 */
    /* a = Q(c-1) at rdi-56, b = Q(c) at rdi */
    /* d = a[VELX] - b[VELX] */
    movsd -48(%rdi), %xmm1        /* a[VELX] (offset -56+8) */
    movsd 8(%rdi), %xmm2          /* b[VELX] */
    subsd %xmm2, %xmm1            /* d */
    maxsd CONST_0_0(%rip), %xmm1  /* max(d, 0) */
    mulsd %xmm0, %xmm1            /* nu = cvisc * max(d,0) in xmm1 */
    /* cons(a, ua) -> ua at -648 */
    leaq -56(%rdi), %rax          /* a */
    movsd (%rax), %xmm0           /* dens */
    movsd %xmm0, -648(%rbp)
    movsd 8(%rax), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -640(%rbp)
    movsd 16(%rax), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -632(%rbp)
    movsd 24(%rax), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -624(%rbp)
    movsd 8(%rax), %xmm5
    mulsd %xmm5, %xmm5
    movsd 16(%rax), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rax), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd CONST_0_5_HALF(%rip), %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd 48(%rax), %xmm6         /* rhoe */
    addsd %xmm6, %xmm5
    movsd %xmm5, -616(%rbp)
    /* cons(b, ub) -> ub at -688 */
    movsd (%rdi), %xmm0
    movsd %xmm0, -688(%rbp)
    movsd 8(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -680(%rbp)
    movsd 16(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -672(%rbp)
    movsd 24(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -664(%rbp)
    movsd 8(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    movsd 16(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 24(%rdi), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd CONST_0_5_HALF(%rip), %xmm6
    mulsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    movsd 48(%rdi), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, -656(%rbp)
    /* F[v] += nu * (ua[v] - ub[v]) */
    movq -88(%rbp), %rax
    leaq (%rax, %rbx, 8), %rdx
    leaq (%rdx, %rbx, 4), %rdx
    /* v=0 */
    movsd -648(%rbp), %xmm0
    subsd -688(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    addsd (%rdx), %xmm0
    movsd %xmm0, (%rdx)
    /* v=1 */
    movsd -640(%rbp), %xmm0
    subsd -680(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    addsd 8(%rdx), %xmm0
    movsd %xmm0, 8(%rdx)
    /* v=2 */
    movsd -632(%rbp), %xmm0
    subsd -672(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    addsd 16(%rdx), %xmm0
    movsd %xmm0, 16(%rdx)
    /* v=3 */
    movsd -624(%rbp), %xmm0
    subsd -664(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    addsd 24(%rdx), %xmm0
    movsd %xmm0, 24(%rdx)
    /* v=4 */
    movsd -616(%rbp), %xmm0
    subsd -656(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    addsd 32(%rdx), %xmm0
    movsd %xmm0, 32(%rdx)

.skip_viscosity:

    /* ==================== Update prevp = qp ==================== */
    movq $0, %rax
.prevp_copy:
    movsd -344(%rbp, %rax, 1), %xmm0
    movsd %xmm0, -200(%rbp, %rax, 1)
    addq $8, %rax
    cmpq $56, %rax
    jne .prevp_copy

.skip_riemann:
    /* Increment c and base pointer */
    addq $1, %rbx
    addq $56, %rdi
    cmpq %r12, %rbx
    jle .loop_c

    /* Epilogue */
    addq $1088, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size ni_faceflux, .-ni_faceflux
