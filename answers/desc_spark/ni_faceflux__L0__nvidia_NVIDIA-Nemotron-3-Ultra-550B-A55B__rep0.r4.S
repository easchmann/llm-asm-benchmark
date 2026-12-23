.section .rodata
.align 32
.Lc_0_85:        .double 0.85
.Lc_0_10:        .double 0.10
.Lc_0_75:        .double 0.75
.Lc_0_50:        .double 0.50
.Lc_1_0:         .double 1.0
.Lc_0_0:         .double 0.0
.Lc_1e_99:       .double 1e-99
.Lc_1e_36:       .double 1e-36
.Lc_13_12:       .double 1.0833333333333333
.Lc_0_25:        .double 0.25
.Lc_2:           .double 2.0
.Lc_3:           .double 3.0
.Lc_4:           .double 4.0
.Lc_5:           .double 5.0
.Lc_6:           .double 6.0
.Lc_7:           .double 7.0
.Lc_11:          .double 11.0
.Lc_m1:          .double -1.0
.Lc_0_1:         .double 0.1
.Lc_0_6:         .double 0.6
.Lc_0_3:         .double 0.3
.Lc_0_5:         .double 0.5
.Lc_half:        .double 0.5
.Labs_mask:      .quad 0x7fffffffffffffff

.section .text
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Save arguments */
    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* q */
    movq %rdx, %r14          /* shock */
    movq %rcx, %r15          /* hybrid */
    movq %r8, %rbx           /* flux */

    /* Stack frame: align to 32 bytes */
    subq $16, %rsp
    movq %rsp, %rbp
    subq $768, %rsp          /* local storage */

    /* Save XMM6-XMM15 (callee-saved) */
    movaps %xmm6, -768(%rbp)
    movaps %xmm7, -752(%rbp)
    movaps %xmm8, -736(%rbp)
    movaps %xmm9, -720(%rbp)
    movaps %xmm10, -704(%rbp)
    movaps %xmm11, -688(%rbp)
    movaps %xmm12, -672(%rbp)
    movaps %xmm13, -656(%rbp)
    movaps %xmm14, -640(%rbp)
    movaps %xmm15, -624(%rbp)

    /* Save double arguments (xmm0-xmm3) */
    movsd %xmm0, -8(%rbp)    /* tiny */
    movsd %xmm1, -16(%rbp)   /* smalldens */
    movsd %xmm2, -24(%rbp)   /* smallpres */
    movsd %xmm3, -32(%rbp)   /* cvisc */

    /* Load constants into XMM12-XMM15 for quick access */
    movsd -16(%rbp), %xmm12  /* smalldens */
    movsd -24(%rbp), %xmm13  /* smallpres */
    movsd -8(%rbp),  %xmm14  /* tiny */
    movsd -32(%rbp), %xmm15  /* cvisc */

    /* Initialize base pointers for c = -1 */
    /* Cells: -3, -2, -1, 0, 1 */
    movq %r13, %r8           /* base_c_minus_2 (cell -3) */
    leaq 56(%r13), %r9       /* base_c_minus_1 (cell -2) */
    leaq 112(%r13), %r10     /* base_c (cell -1) */
    leaq 168(%r13), %r11     /* base_c_plus_1 (cell 0) */
    leaq 224(%r13), %rax     /* base_c_plus_2 (cell 1) */

    /* Flux pointer: starts at flux - 40 (so after first increment it points to flux for c=0) */
    leaq -40(%rbx), %rsi

    /* Loop counter c in %rdi */
    movq $-1, %rdi
    jmp .Loop_c_entry

.Loop_c:
    /* Advance base pointers by one cell (56 bytes) */
    addq $56, %r8
    addq $56, %r9
    addq $56, %r10
    addq $56, %r11
    addq $56, %rax
    /* Advance flux pointer by 40 bytes (5 doubles) */
    addq $40, %rsi
    incq %rdi

.Loop_c_entry:
    cmpq %r12, %rdi
    jg .Loop_end

    /* ==================== FLATTENING ==================== */
    /* dp = Q(c+1, PRES) - Q(c-1, PRES) */
    movsd 32(%r11), %xmm0    /* Q(c+1, PRES) */
    movsd 32(%r9),  %xmm1    /* Q(c-1, PRES) */
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm2
    andpd .Labs_mask(%rip), %xmm2   /* |dp| in xmm2 */

    /* dp2 = Q(c+2, PRES) - Q(c-2, PRES) */
    movsd 32(%rax), %xmm0    /* Q(c+2, PRES) */
    movsd 32(%r8),  %xmm1    /* Q(c-2, PRES) */
    subsd %xmm1, %xmm0
    movsd %xmm0, %xmm3
    andpd .Labs_mask(%rip), %xmm3   /* |dp2| in xmm3 */

    /* b = |dp| / max(|dp2|, 1e-99) */
    movsd .Lc_1e_99(%rip), %xmm4
    comisd %xmm4, %xmm3
    ja .Ldp2_gt
    movsd %xmm4, %xmm3
.Ldp2_gt:
    movsd %xmm2, %xmm5       /* copy |dp| */
    divsd %xmm3, %xmm5       /* b = |dp|/|dp2| in xmm5 */

    /* z = |dp| / (GAMC * PRES) */
    movsd 40(%r10), %xmm0    /* GAMC */
    movsd 32(%r10), %xmm1    /* PRES */
    mulsd %xmm1, %xmm0
    divsd %xmm0, %xmm2       /* z in xmm2 */

    /* a = (0.85 - b) / 0.10 */
    movsd .Lc_0_85(%rip), %xmm0
    subsd %xmm5, %xmm0
    movsd .Lc_0_10(%rip), %xmm1
    divsd %xmm1, %xmm0
    /* clamp a to [0,1] */
    movsd .Lc_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, %xmm7       /* a in xmm7 */

    /* f = 1.0 */
    movsd .Lc_1_0(%rip), %xmm9

    /* if Q(c+1, VELX) < Q(c, VELX) */
    movsd 8(%r11), %xmm0     /* Q(c+1, VELX) */
    movsd 8(%r10), %xmm1     /* Q(c, VELX) */
    comisd %xmm1, %xmm0
    jae .Lskip_fz
    /* fz = (0.75 - z) / 0.50 */
    movsd .Lc_0_75(%rip), %xmm0
    subsd %xmm2, %xmm0
    movsd .Lc_0_50(%rip), %xmm1
    divsd %xmm1, %xmm0
    /* fz = min(fz, 1.0) */
    movsd .Lc_1_0(%rip), %xmm1
    minsd %xmm1, %xmm0
    /* f = max(a, fz) */
    maxsd %xmm0, %xmm7
    movsd %xmm7, %xmm9
.Lskip_fz:
    /* f = min(f, 1.0) */
    movsd .Lc_1_0(%rip), %xmm0
    minsd %xmm0, %xmm9
    /* f now in xmm9 */
    movsd %xmm9, -40(%rbp)   /* save f */

    /* ==================== RECONSTRUCT ==================== */
    /* Loop v = 0..6 */
    movq $0, %rcx
.Reconstruct_loop:
    cmpq $7, %rcx
    jge .Reconstruct_end

    /* Load s0..s4 from the five cells for variable v */
    movsd (%r8, %rcx, 8), %xmm0    /* s0 */
    movsd (%r9, %rcx, 8), %xmm1    /* s1 */
    movsd (%r10, %rcx, 8), %xmm2   /* s2 */
    movsd (%r11, %rcx, 8), %xmm3   /* s3 */
    movsd (%rax, %rcx, 8), %xmm4   /* s4 */

    /* cp1 = (2*s0 -7*s1 +11*s2)/6 */
    movsd %xmm0, %xmm5
    mulsd .Lc_2(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd .Lc_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd .Lc_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lc_6(%rip), %xmm5       /* cp1 in xmm5 */

    /* cp2 = (-s1 +5*s2 +2*s3)/6 */
    movsd %xmm1, %xmm6
    mulsd .Lc_m1(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd .Lc_5(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm3, %xmm7
    mulsd .Lc_2(%rip), %xmm7
    addsd %xmm7, %xmm6
    divsd .Lc_6(%rip), %xmm6       /* cp2 in xmm6 */

    /* cp3 = (2*s2 +5*s3 -s4)/6 */
    movsd %xmm2, %xmm7
    mulsd .Lc_2(%rip), %xmm7
    movsd %xmm3, %xmm8
    mulsd .Lc_5(%rip), %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm4, %xmm8
    mulsd .Lc_m1(%rip), %xmm8
    addsd %xmm8, %xmm7
    divsd .Lc_6(%rip), %xmm7       /* cp3 in xmm7 */

    /* cm1 = (-s0 +5*s1 +2*s2)/6 */
    movsd %xmm0, %xmm8
    mulsd .Lc_m1(%rip), %xmm8
    movsd %xmm1, %xmm9
    mulsd .Lc_5(%rip), %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm2, %xmm9
    mulsd .Lc_2(%rip), %xmm9
    addsd %xmm9, %xmm8
    divsd .Lc_6(%rip), %xmm8       /* cm1 in xmm8 */

    /* cm2 = (2*s1 +5*s2 -s3)/6 */
    movsd %xmm1, %xmm9
    mulsd .Lc_2(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd .Lc_5(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    mulsd .Lc_m1(%rip), %xmm10
    addsd %xmm10, %xmm9
    divsd .Lc_6(%rip), %xmm9       /* cm2 in xmm9 */

    /* cm3 = (11*s2 -7*s3 +2*s4)/6 */
    movsd %xmm2, %xmm10
    mulsd .Lc_11(%rip), %xmm10
    movsd %xmm3, %xmm11
    mulsd .Lc_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movsd %xmm4, %xmm11
    mulsd .Lc_2(%rip), %xmm11
    addsd %xmm11, %xmm10
    divsd .Lc_6(%rip), %xmm10      /* cm3 in xmm10 */

    /* b1: t = s0 -2*s1 +s2; u = s0 -4*s1 +3*s2 */
    movsd %xmm0, %xmm11
    movsd %xmm1, %xmm12
    mulsd .Lc_2(%rip), %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm2, %xmm11            /* t in xmm11 */
    movsd %xmm0, %xmm12
    movsd %xmm1, %xmm13
    mulsd .Lc_4(%rip), %xmm13
    subsd %xmm13, %xmm12
    movsd %xmm2, %xmm13
    mulsd .Lc_3(%rip), %xmm13
    addsd %xmm13, %xmm12           /* u in xmm12 */
    /* b1 = 13/12*t^2 + 0.25*u^2 */
    mulsd %xmm11, %xmm11
    mulsd .Lc_13_12(%rip), %xmm11
    mulsd %xmm12, %xmm12
    mulsd .Lc_0_25(%rip), %xmm12
    addsd %xmm12, %xmm11           /* b1 in xmm11 */

    /* b2: t = s1 -2*s2 +s3; u = s1 - s3 */
    movsd %xmm1, %xmm12
    movsd %xmm2, %xmm13
    mulsd .Lc_2(%rip), %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm3, %xmm12            /* t in xmm12 */
    movsd %xmm1, %xmm13
    subsd %xmm3, %xmm13            /* u in xmm13 */
    mulsd %xmm12, %xmm12
    mulsd .Lc_13_12(%rip), %xmm12
    mulsd %xmm13, %xmm13
    mulsd .Lc_0_25(%rip), %xmm13
    addsd %xmm13, %xmm12           /* b2 in xmm12 */

    /* b3: t = s2 -2*s3 +s4; u = 3*s2 -4*s3 +s4 */
    movsd %xmm2, %xmm13
    movsd %xmm3, %xmm14
    mulsd .Lc_2(%rip), %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm4, %xmm13            /* t in xmm13 */
    movsd %xmm2, %xmm14
    mulsd .Lc_3(%rip), %xmm14
    movsd %xmm3, %xmm15
    mulsd .Lc_4(%rip), %xmm15
    subsd %xmm15, %xmm14
    addsd %xmm4, %xmm14            /* u in xmm14 */
    mulsd %xmm13, %xmm13
    mulsd .Lc_13_12(%rip), %xmm13
    mulsd %xmm14, %xmm14
    mulsd .Lc_0_25(%rip), %xmm14
    addsd %xmm14, %xmm13           /* b3 in xmm13 */

    /* tau = |b1 - b3| */
    movsd %xmm11, %xmm14
    subsd %xmm13, %xmm14
    andpd .Labs_mask(%rip), %xmm14 /* tau in xmm14 */
    movsd %xmm14, -48(%rbp)        /* save tau */

    /* b1 = 1 + tau/(b1 + 1e-36) */
    movsd %xmm11, %xmm15
    addsd .Lc_1e_36(%rip), %xmm15
    movsd -48(%rbp), %xmm0         /* tau */
    divsd %xmm15, %xmm0
    addsd .Lc_1_0(%rip), %xmm0
    movsd %xmm0, %xmm11            /* new b1 */

    /* b2 = 1 + tau/(b2 + 1e-36) */
    movsd %xmm12, %xmm15
    addsd .Lc_1e_36(%rip), %xmm15
    movsd -48(%rbp), %xmm0         /* tau */
    divsd %xmm15, %xmm0
    addsd .Lc_1_0(%rip), %xmm0
    movsd %xmm0, %xmm12            /* new b2 */

    /* b3 = 1 + tau/(b3 + 1e-36) */
    movsd %xmm13, %xmm15
    addsd .Lc_1e_36(%rip), %xmm15
    movsd -48(%rbp), %xmm0         /* tau */
    divsd %xmm15, %xmm0
    addsd .Lc_1_0(%rip), %xmm0
    movsd %xmm0, %xmm13            /* new b3 */

    /* up = (0.1*b1*cp1 + 0.6*b2*cp2 + 0.3*b3*cp3) / (0.1*b1 + 0.6*b2 + 0.3*b3) */
    movsd %xmm11, %xmm0            /* b1 */
    mulsd .Lc_0_1(%rip), %xmm0     /* 0.1*b1 */
    movsd %xmm5, %xmm1             /* cp1 */
    mulsd %xmm0, %xmm1             /* 0.1*b1*cp1 */
    movsd %xmm12, %xmm0            /* b2 */
    mulsd .Lc_0_6(%rip), %xmm0     /* 0.6*b2 */
    movsd %xmm6, %xmm2             /* cp2 */
    mulsd %xmm0, %xmm2             /* 0.6*b2*cp2 */
    addsd %xmm2, %xmm1
    movsd %xmm13, %xmm0            /* b3 */
    mulsd .Lc_0_3(%rip), %xmm0     /* 0.3*b3 */
    movsd %xmm7, %xmm2             /* cp3 */
    mulsd %xmm0, %xmm2             /* 0.3*b3*cp3 */
    addsd %xmm2, %xmm1             /* numerator in xmm1 */

    movsd %xmm11, %xmm0
    mulsd .Lc_0_1(%rip), %xmm0
    movsd %xmm12, %xmm2
    mulsd .Lc_0_6(%rip), %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm13, %xmm2
    mulsd .Lc_0_3(%rip), %xmm2
    addsd %xmm2, %xmm0             /* denominator in xmm0 */
    divsd %xmm0, %xmm1             /* up in xmm1 */

    /* um = (0.3*b1*cm1 + 0.6*b2*cm2 + 0.1*b3*cm3) / (0.3*b1 + 0.6*b2 + 0.1*b3) */
    movsd %xmm11, %xmm0            /* b1 */
    mulsd .Lc_0_3(%rip), %xmm0     /* 0.3*b1 */
    movsd %xmm8, %xmm2             /* cm1 */
    mulsd %xmm0, %xmm2             /* 0.3*b1*cm1 */
    movsd %xmm12, %xmm0            /* b2 */
    mulsd .Lc_0_6(%rip), %xmm0     /* 0.6*b2 */
    movsd %xmm9, %xmm3             /* cm2 */
    mulsd %xmm0, %xmm3             /* 0.6*b2*cm2 */
    addsd %xmm3, %xmm2
    movsd %xmm13, %xmm0            /* b3 */
    mulsd .Lc_0_1(%rip), %xmm0     /* 0.1*b3 */
    movsd %xmm10, %xmm3            /* cm3 */
    mulsd %xmm0, %xmm3             /* 0.1*b3*cm3 */
    addsd %xmm3, %xmm2             /* numerator in xmm2 */

    movsd %xmm11, %xmm0
    mulsd .Lc_0_3(%rip), %xmm0
    movsd %xmm12, %xmm3
    mulsd .Lc_0_6(%rip), %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm13, %xmm3
    mulsd .Lc_0_1(%rip), %xmm3
    addsd %xmm3, %xmm0             /* denominator in xmm0 */
    divsd %xmm0, %xmm2             /* um in xmm2 */

    /* Apply flattening: um = f*um + (1-f)*s2; up = f*up + (1-f)*s2 */
    movsd -40(%rbp), %xmm0         /* f */
    movsd %xmm2, %xmm3             /* um */
    mulsd %xmm0, %xmm3             /* f*um */
    movsd .Lc_1_0(%rip), %xmm4
    subsd %xmm0, %xmm4             /* 1-f */
    movsd (%r10, %rcx, 8), %xmm5   /* s2 */
    mulsd %xmm5, %xmm4             /* (1-f)*s2 */
    addsd %xmm4, %xmm3             /* new um in xmm3 */

    movsd %xmm1, %xmm4             /* up */
    mulsd %xmm0, %xmm4             /* f*up */
    mulsd %xmm5, %xmm0             /* (1-f)*s2 (reuse xmm0 for 1-f) */
    addsd %xmm0, %xmm4             /* new up in xmm4 */

    /* if (up - s2) * (s2 - um) <= 0 then um = s2, up = s2 */
    movsd %xmm4, %xmm0             /* up */
    subsd %xmm5, %xmm0             /* up - s2 */
    movsd %xmm5, %xmm1             /* s2 */
    subsd %xmm3, %xmm1             /* s2 - um */
    mulsd %xmm1, %xmm0             /* product */
    ucomisd .Lc_0_0(%rip), %xmm0
    ja .Lno_clip
    /* clip */
    movsd %xmm5, %xmm3             /* um = s2 */
    movsd %xmm5, %xmm4             /* up = s2 */
.Lno_clip:

    /* Store um to qm[v], up to qp[v] */
    /* qm at -104(%rbp) (56 bytes), qp at -160(%rbp) */
    movsd %xmm3, -104(%rbp, %rcx, 8)
    movsd %xmm4, -160(%rbp, %rcx, 8)

    incq %rcx
    jmp .Reconstruct_loop
.Reconstruct_end:

    /* Reload smalldens, smallpres from stack (they were in xmm12,xmm13 but got clobbered) */
    movsd -16(%rbp), %xmm12  /* smalldens */
    movsd -24(%rbp), %xmm13  /* smallpres */

    /* Apply density/pressure floors to qm and qp */
    /* qm[DENS] = max(qm[DENS], smalldens) */
    movsd -104(%rbp), %xmm0        /* qm[0] */
    maxsd %xmm12, %xmm0            /* smalldens in xmm12 */
    movsd %xmm0, -104(%rbp)
    /* qm[PRES] = max(qm[PRES], smallpres) */
    movsd -104+32(%rbp), %xmm0     /* qm[4] */
    maxsd %xmm13, %xmm0            /* smallpres in xmm13 */
    movsd %xmm0, -104+32(%rbp)
    /* qp[DENS] */
    movsd -160(%rbp), %xmm0
    maxsd %xmm12, %xmm0
    movsd %xmm0, -160(%rbp)
    /* qp[PRES] */
    movsd -160+32(%rbp), %xmm0
    maxsd %xmm13, %xmm0
    movsd %xmm0, -160+32(%rbp)

    /* ==================== RIEMANN & FLUX ==================== */
    /* Only if c >= 0 */
    testq %rdi, %rdi
    jl .Skip_flux

    /* Compute hll = hybrid && (shock[c] || shock[c+1]) */
    movq %r15, %rax                /* hybrid */
    testq %rax, %rax
    jz .hll_false
    movq %r14, %rax                /* shock base */
    movb (%rax, %rdi, 8), %al      /* shock[c] */
    testb %al, %al
    jnz .hll_true
    movb 8(%rax, %rdi, 8), %al     /* shock[c+1] */
    testb %al, %al
    jz .hll_false
.hll_true:
    movq $1, %rax
    jmp .hll_done
.hll_false:
    movq $0, %rax
.hll_done:
    /* hll in %rax (0 or 1) */

    /* Riemann solver inline */
    /* Inputs: L = prevp (at -216(%rbp)), R = qm (at -104(%rbp)), hll in %rax, tiny in %xmm14 */
    /* Output: F at %rsi (flux + 5*c) */

    /* Load L and R */
    /* m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
    movsd -216(%rbp), %xmm0        /* L[DENS] */
    movsd -104(%rbp), %xmm1        /* R[DENS] */
    minsd %xmm1, %xmm0
    movsd -216+32(%rbp), %xmm1     /* L[PRES] */
    minsd %xmm1, %xmm0
    movsd -104+32(%rbp), %xmm1     /* R[PRES] */
    minsd %xmm1, %xmm0
    /* if m < tiny => zero flux */
    ucomisd %xmm14, %xmm0          /* tiny in xmm14 */
    ja .Flux_zero

    /* al = sqrt(L[GAMC]*L[PRES]/L[DENS]) */
    movsd -216+40(%rbp), %xmm1     /* L[GAMC] */
    movsd -216+32(%rbp), %xmm2     /* L[PRES] */
    mulsd %xmm2, %xmm1
    movsd -216(%rbp), %xmm2        /* L[DENS] */
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1            /* al in xmm1 */

    /* ar = sqrt(R[GAMC]*R[PRES]/R[DENS]) */
    movsd -104+40(%rbp), %xmm2     /* R[GAMC] */
    movsd -104+32(%rbp), %xmm3     /* R[PRES] */
    mulsd %xmm3, %xmm2
    movsd -104(%rbp), %xmm3        /* R[DENS] */
    divsd %xmm3, %xmm2
    sqrtsd %xmm2, %xmm2            /* ar in xmm2 */

    /* sl = min(L[VELX]-al, R[VELX]-ar) */
    movsd -216+8(%rbp), %xmm3      /* L[VELX] */
    subsd %xmm1, %xmm3
    movsd -104+8(%rbp), %xmm4      /* R[VELX] */
    subsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    minsd %xmm4, %xmm5             /* sl in xmm5 */

    /* sr = max(L[VELX]+al, R[VELX]+ar) */
    movsd -216+8(%rbp), %xmm3      /* L[VELX] */
    addsd %xmm1, %xmm3
    movsd -104+8(%rbp), %xmm4      /* R[VELX] */
    addsd %xmm2, %xmm4
    movsd %xmm3, %xmm6
    maxsd %xmm4, %xmm6             /* sr in xmm6 */

    /* cons(L) -> ul[5] at -256(%rbp) */
    movsd -216(%rbp), %xmm0
    movsd %xmm0, -256(%rbp)        /* ul[0] */
    movsd -216(%rbp), %xmm0
    mulsd -216+8(%rbp), %xmm0
    movsd %xmm0, -248(%rbp)        /* ul[1] */
    movsd -216(%rbp), %xmm0
    mulsd -216+16(%rbp), %xmm0
    movsd %xmm0, -240(%rbp)        /* ul[2] */
    movsd -216(%rbp), %xmm0
    mulsd -216+24(%rbp), %xmm0
    movsd %xmm0, -232(%rbp)        /* ul[3] */
    movsd -216+8(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -216+16(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -216+24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc_half(%rip), %xmm0
    mulsd -216(%rbp), %xmm0
    addsd -216+48(%rbp), %xmm0     /* L[RHOE] */
    movsd %xmm0, -224(%rbp)        /* ul[4] */

    /* cons(R) -> ur[5] at -296(%rbp) */
    movsd -104(%rbp), %xmm0
    movsd %xmm0, -296(%rbp)        /* ur[0] */
    movsd -104(%rbp), %xmm0
    mulsd -104+8(%rbp), %xmm0
    movsd %xmm0, -288(%rbp)        /* ur[1] */
    movsd -104(%rbp), %xmm0
    mulsd -104+16(%rbp), %xmm0
    movsd %xmm0, -280(%rbp)        /* ur[2] */
    movsd -104(%rbp), %xmm0
    mulsd -104+24(%rbp), %xmm0
    movsd %xmm0, -272(%rbp)        /* ur[3] */
    movsd -104+8(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd -104+16(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd -104+24(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lc_half(%rip), %xmm0
    mulsd -104(%rbp), %xmm0
    addsd -104+48(%rbp), %xmm0
    movsd %xmm0, -264(%rbp)        /* ur[4] */

    /* phys(L) -> fl[5] at -336(%rbp) */
    movsd -256(%rbp), %xmm0        /* ul[0] */
    mulsd -216+8(%rbp), %xmm0
    movsd %xmm0, -336(%rbp)        /* fl[0] */
    movsd -248(%rbp), %xmm0        /* ul[1] */
    mulsd -216+8(%rbp), %xmm0
    addsd -216+32(%rbp), %xmm0
    movsd %xmm0, -328(%rbp)        /* fl[1] */
    movsd -240(%rbp), %xmm0
    mulsd -216+8(%rbp), %xmm0
    movsd %xmm0, -320(%rbp)        /* fl[2] */
    movsd -232(%rbp), %xmm0
    mulsd -216+8(%rbp), %xmm0
    movsd %xmm0, -312(%rbp)        /* fl[3] */
    movsd -224(%rbp), %xmm0
    addsd -216+32(%rbp), %xmm0
    mulsd -216+8(%rbp), %xmm0
    movsd %xmm0, -304(%rbp)        /* fl[4] */

    /* phys(R) -> fr[5] at -376(%rbp) */
    movsd -296(%rbp), %xmm0        /* ur[0] */
    mulsd -104+8(%rbp), %xmm0
    movsd %xmm0, -376(%rbp)        /* fr[0] */
    movsd -288(%rbp), %xmm0        /* ur[1] */
    mulsd -104+8(%rbp), %xmm0
    addsd -104+32(%rbp), %xmm0
    movsd %xmm0, -368(%rbp)        /* fr[1] */
    movsd -280(%rbp), %xmm0
    mulsd -104+8(%rbp), %xmm0
    movsd %xmm0, -360(%rbp)        /* fr[2] */
    movsd -272(%rbp), %xmm0
    mulsd -104+8(%rbp), %xmm0
    movsd %xmm0, -352(%rbp)        /* fr[3] */
    movsd -264(%rbp), %xmm0        /* ur[4] */
    addsd -104+32(%rbp), %xmm0
    mulsd -104+8(%rbp), %xmm0
    movsd %xmm0, -344(%rbp)        /* fr[4] */

    /* HLL or exact Riemann */
    testq %rax, %rax
    jnz .Riemann_hll

    /* Exact Riemann (original) */
    /* if sl >= 0 => F = fl */
    ucomisd .Lc_0_0(%rip), %xmm5
    jae .Flux_fl_exact
    /* if sr < 0 => F = fr */
    ucomisd .Lc_0_0(%rip), %xmm6
    jb .Flux_fr_exact

    /* else two-shock */
    /* lm = L[DENS]*(sl - L[VELX]) */
    movsd -216(%rbp), %xmm0
    movsd %xmm5, %xmm1             /* sl */
    subsd -216+8(%rbp), %xmm1
    mulsd %xmm1, %xmm0             /* lm in xmm0 */
    /* rm = R[DENS]*(sr - R[VELX]) */
    movsd -104(%rbp), %xmm2
    movsd %xmm6, %xmm3             /* sr */
    subsd -104+8(%rbp), %xmm3
    mulsd %xmm3, %xmm2             /* rm in xmm2 */

    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm - lm) */
    movsd %xmm2, %xmm7             /* rm */
    mulsd -104+8(%rbp), %xmm7      /* rm*R[VELX] */
    movsd %xmm0, %xmm8             /* lm */
    mulsd -216+8(%rbp), %xmm8      /* lm*L[VELX] */
    subsd %xmm8, %xmm7
    movsd -216+32(%rbp), %xmm8     /* L[PRES] */
    addsd %xmm8, %xmm7
    movsd -104+32(%rbp), %xmm8     /* R[PRES] */
    subsd %xmm8, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm0, %xmm8             /* rm - lm */
    divsd %xmm8, %xmm7             /* contact in xmm7 */

    /* pstar = lm*(contact - L[VELX]) + L[PRES] */
    movsd %xmm7, %xmm8
    subsd -216+8(%rbp), %xmm8
    mulsd %xmm0, %xmm8
    addsd -216+32(%rbp), %xmm8     /* pstar in xmm8 */

    /* if contact >= 0 => use L star */
    ucomisd .Lc_0_0(%rip), %xmm7
    jae .Star_L_exact

    /* Star R */
    /* us[0] = R[DENS] * (sr - contact) / (sr - R[VELX]) */
    movsd -104(%rbp), %xmm0        /* R[DENS] */
    movsd %xmm6, %xmm1             /* sr */
    subsd %xmm7, %xmm1             /* sr - contact */
    movsd %xmm6, %xmm2
    subsd -104+8(%rbp), %xmm2      /* sr - R[VELX] */
    divsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -416(%rbp)        /* us[0] */
    /* us[1] = us[0] * contact */
    mulsd %xmm7, %xmm0
    movsd %xmm0, -408(%rbp)        /* us[1] */
    /* us[2] = ur[2] * (sr - contact) / (sr - R[VELX]) */
    movsd -280(%rbp), %xmm0        /* ur[2] */
    mulsd %xmm1, %xmm0
    movsd %xmm0, -400(%rbp)        /* us[2] */
    /* us[3] = ur[3] * ... */
    movsd -272(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -392(%rbp)        /* us[3] */
    /* us[4] = (ur[4]*(sr - contact) + pstar*contact - R[PRES]*R[VELX]) / (sr - R[VELX]) */
    movsd -264(%rbp), %xmm0        /* ur[4] */
    mulsd %xmm1, %xmm0
    movsd %xmm8, %xmm1             /* pstar */
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd -104+32(%rbp), %xmm1     /* R[PRES] */
    mulsd -104+8(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd -104+8(%rbp), %xmm1      /* sr - R[VELX] */
    divsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)        /* us[4] */
    jmp .Flux_exact_R

.Star_L_exact:
    /* us[0] = L[DENS] * (sl - contact) / (sl - L[VELX]) */
    movsd -216(%rbp), %xmm0        /* L[DENS] */
    movsd %xmm5, %xmm1             /* sl */
    subsd %xmm7, %xmm1             /* sl - contact */
    movsd %xmm5, %xmm2
    subsd -216+8(%rbp), %xmm2      /* sl - L[VELX] */
    divsd %xmm2, %xmm1
    mulsd %xmm1, %xmm0
    movsd %xmm0, -416(%rbp)        /* us[0] */
    /* us[1] = us[0] * contact */
    mulsd %xmm7, %xmm0
    movsd %xmm0, -408(%rbp)        /* us[1] */
    /* us[2] = ul[2] * ... */
    movsd -240(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -400(%rbp)        /* us[2] */
    /* us[3] = ul[3] * ... */
    movsd -232(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, -392(%rbp)        /* us[3] */
    /* us[4] = (ul[4]*(sl - contact) + pstar*contact - L[PRES]*L[VELX]) / (sl - L[VELX]) */
    movsd -224(%rbp), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm8, %xmm1
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    movsd -216+32(%rbp), %xmm1
    mulsd -216+8(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm5, %xmm1
    subsd -216+8(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -384(%rbp)        /* us[4] */

.Flux_exact_L:
    /* F = fl + sl*(us - ul) for v=0..4 */
    movq $0, %rcx
.Flux_exact_L_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -416(%rbp, %rcx, 8), %xmm0     /* us[v] */
    movsd -256(%rbp, %rcx, 8), %xmm1     /* ul[v] */
    subsd %xmm1, %xmm0                   /* us - ul */
    mulsd %xmm5, %xmm0                   /* sl*(us-ul) */
    movsd -336(%rbp, %rcx, 8), %xmm1     /* fl[v] */
    addsd %xmm1, %xmm0                   /* F[v] */
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Flux_exact_L_loop

.Flux_exact_R:
    /* F = fr + sr*(us - ur) for v=0..4 */
    movq $0, %rcx
.Flux_exact_R_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -416(%rbp, %rcx, 8), %xmm0     /* us[v] */
    movsd -296(%rbp, %rcx, 8), %xmm1     /* ur[v] */
    subsd %xmm1, %xmm0
    mulsd %xmm6, %xmm0                   /* sr*(us-ur) */
    movsd -376(%rbp, %rcx, 8), %xmm1     /* fr[v] */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Flux_exact_R_loop

.Flux_fl_exact:
    /* exact: sl >= 0 => F = fl */
    movq $0, %rcx
.Fl_fl_exact_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -336(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Fl_fl_exact_loop

.Flux_fr_exact:
    /* exact: sr < 0 => F = fr */
    movq $0, %rcx
.Fl_fr_exact_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -376(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Fl_fr_exact_loop

.Riemann_hll:
    /* HLL flux */
    /* if sl > 0 => F = fl */
    ucomisd .Lc_0_0(%rip), %xmm5
    ja .Flux_fl_hll
    /* if sr < 0 => F = fr */
    ucomisd .Lc_0_0(%rip), %xmm6
    jb .Flux_fr_hll
    /* else F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl) */
    movsd %xmm6, %xmm0             /* sr */
    mulsd %xmm5, %xmm0             /* sr*sl */
    movsd %xmm0, -424(%rbp)        /* sr*sl */

    movq $0, %rcx
.HLL_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -336(%rbp, %rcx, 8), %xmm0     /* fl[v] */
    mulsd %xmm6, %xmm0             /* sr*fl[v] */
    movsd -376(%rbp, %rcx, 8), %xmm1     /* fr[v] */
    mulsd %xmm5, %xmm1             /* sl*fr[v] */
    subsd %xmm1, %xmm0             /* sr*fl - sl*fr */
    movsd -296(%rbp, %rcx, 8), %xmm1     /* ur[v] */
    subsd -256(%rbp, %rcx, 8), %xmm1     /* ur - ul */
    mulsd -424(%rbp), %xmm1        /* sr*sl*(ur-ul) */
    addsd %xmm1, %xmm0
    movsd %xmm6, %xmm1
    subsd %xmm5, %xmm1             /* sr - sl */
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .HLL_loop

.Flux_fl_hll:
    movq $0, %rcx
.Fl_fl_hll_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -336(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Fl_fl_hll_loop

.Flux_fr_hll:
    movq $0, %rcx
.Fl_fr_hll_loop:
    cmpq $5, %rcx
    jge .Viscosity
    movsd -376(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Fl_fr_hll_loop

.Flux_zero:
    /* Zero flux for this face */
    movq $0, %rcx
.Zero_flux_loop:
    cmpq $5, %rcx
    jge .Skip_flux
    movsd .Lc_0_0(%rip), %xmm0
    movsd %xmm0, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Zero_flux_loop

.Skip_flux:
    /* Still need to update prevp = qp even if c<0? For c=-1, we don't compute flux but we still need to set prevp for next iteration. */
    jmp .Update_prevp

.Viscosity:
    /* if cvisc != 0.0 */
    ucomisd .Lc_0_0(%rip), %xmm15
    je .Skip_viscosity

    /* d = a[VELX] - b[VELX] where a = Q(c-1), b = Q(c) */
    movsd 8(%r9), %xmm0          /* a[VELX] */
    movsd 8(%r10), %xmm1         /* b[VELX] */
    subsd %xmm1, %xmm0           /* d */
    ucomisd .Lc_0_0(%rip), %xmm0
    jbe .Skip_viscosity
    /* nu = cvisc * d */
    mulsd %xmm15, %xmm0          /* nu in xmm0 */

    /* ua = cons(a), ub = cons(b) */
    /* a = %r9, b = %r10 */
    /* ua[5] at -464(%rbp), ub[5] at -504(%rbp) */
    movsd (%r9), %xmm1
    movsd %xmm1, -464(%rbp)
    movsd (%r9), %xmm1
    mulsd 8(%r9), %xmm1
    movsd %xmm1, -456(%rbp)
    movsd (%r9), %xmm1
    mulsd 16(%r9), %xmm1
    movsd %xmm1, -448(%rbp)
    movsd (%r9), %xmm1
    mulsd 24(%r9), %xmm1
    movsd %xmm1, -440(%rbp)
    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r9), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_half(%rip), %xmm1
    mulsd (%r9), %xmm1
    addsd 48(%r9), %xmm1
    movsd %xmm1, -432(%rbp)

    movsd (%r10), %xmm1
    movsd %xmm1, -504(%rbp)
    movsd (%r10), %xmm1
    mulsd 8(%r10), %xmm1
    movsd %xmm1, -496(%rbp)
    movsd (%r10), %xmm1
    mulsd 16(%r10), %xmm1
    movsd %xmm1, -488(%rbp)
    movsd (%r10), %xmm1
    mulsd 24(%r10), %xmm1
    movsd %xmm1, -480(%rbp)
    movsd 8(%r10), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%r10), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lc_half(%rip), %xmm1
    mulsd (%r10), %xmm1
    addsd 48(%r10), %xmm1
    movsd %xmm1, -472(%rbp)

    /* F[v] += nu * (ua[v] - ub[v]) */
    movq $0, %rcx
.Visc_loop:
    cmpq $5, %rcx
    jge .Skip_viscosity
    movsd -464(%rbp, %rcx, 8), %xmm1   /* ua[v] */
    movsd -504(%rbp, %rcx, 8), %xmm2   /* ub[v] */
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1                 /* nu*(ua-ub) */
    addsd (%rsi, %rcx, 8), %xmm1
    movsd %xmm1, (%rsi, %rcx, 8)
    incq %rcx
    jmp .Visc_loop

.Skip_viscosity:

    /* ==================== UPDATE PREVP ==================== */
    /* prevp = qp (7 doubles) */
    /* prevp at -216(%rbp), qp at -160(%rbp) */
    movq $0, %rcx
.Update_prevp:
    cmpq $7, %rcx
    jge .Update_prevp_done
    movsd -160(%rbp, %rcx, 8), %xmm0
    movsd %xmm0, -216(%rbp, %rcx, 8)
    incq %rcx
    jmp .Update_prevp
.Update_prevp_done:

    /* Loop increment already done at top of loop */
    jmp .Loop_c

.Loop_end:
    /* Restore XMM6-XMM15 */
    movaps -768(%rbp), %xmm6
    movaps -752(%rbp), %xmm7
    movaps -736(%rbp), %xmm8
    movaps -720(%rbp), %xmm9
    movaps -704(%rbp), %xmm10
    movaps -688(%rbp), %xmm11
    movaps -672(%rbp), %xmm12
    movaps -656(%rbp), %xmm13
    movaps -640(%rbp), %xmm14
    movaps -624(%rbp), %xmm15

    /* Epilogue */
    addq $768, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size ni_faceflux, .-ni_faceflux
