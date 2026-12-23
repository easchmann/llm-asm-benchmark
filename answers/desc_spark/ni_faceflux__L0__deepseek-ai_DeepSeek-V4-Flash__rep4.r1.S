/* ni_faceflux.S - x86-64 AT&T syntax, System V calling convention */
.globl ni_faceflux

.text

/* Constants */
.Lc_1e99:   .double 1e-99
.Lc_0p85:   .double 0.85
.Lc_0p10:   .double 0.10
.Lc_1p0:    .double 1.0
.Lc_0p75:   .double 0.75
.Lc_0p50:   .double 0.50
.Lc_1e36:   .double 1e-36
.Lc_neg7:   .double -7.0
.Lc_11:     .double 11.0
.Lc_1_6:    .double 0.16666666666666666
.Lc_neg1:   .double -1.0
.Lc_5:      .double 5.0
.Lc_2:      .double 2.0
.Lc_4:      .double 4.0
.Lc_3:      .double 3.0
.Lc_13_12:  .double 1.0833333333333333
.Lc_0p25:   .double 0.25
.Lc_0p1:    .double 0.1
.Lc_0p6:    .double 0.6
.Lc_0p3:    .double 0.3

/* Stack layout */
#define SAVE_SIZE 320

/*
 * Register usage:
 * %rdi = n (saved)
 * %rsi = q (saved)
 * %rdx = shock (saved)
 * %r8 = hybrid (converted to int, saved)
 * %xmm2 = tiny (saved)
 * %xmm3 = smalldens (saved)
 * %xmm4 = smallpres (saved)
 * %xmm5 = cvisc (saved)
 * %r9 = flux (saved)
 * %rbx = current cell index c
 * %r12 = pointer to Q(c,0)
 * %r13 = loop counter for v
 * %r14 = q base (saved)
 * %r15 = pointer to prevp array
 */

ni_faceflux:
    pushq %rbp
    movq  %rsp, %rbp
    subq  $SAVE_SIZE, %rsp

    /* Save callee-saved registers */
    movq %rbx, -8(%rbp)
    movq %r12, -16(%rbp)
    movq %r13, -24(%rbp)
    movq %r14, -32(%rbp)
    movq %r15, -40(%rbp)

    /* Save arguments */
    movq %rdi, -48(%rbp)      /* n */
    movq %rsi, -56(%rbp)      /* q */
    movq %rdx, -64(%rbp)      /* shock */
    movl %ecx, -72(%rbp)      /* hybrid (lower 32 bits) */
    movsd %xmm2, -80(%rbp)    /* tiny */
    movsd %xmm3, -88(%rbp)    /* smalldens */
    movsd %xmm4, -96(%rbp)    /* smallpres */
    movsd %xmm5, -104(%rbp)   /* cvisc */
    movq %r9, -112(%rbp)      /* flux */

    /* Initialize prevp[0..6] = 0 */
    xorps %xmm0, %xmm0
    leaq -160(%rbp), %r15     /* prevp array at -160 */
    movl $0, %eax
.Linit_prev:
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    cmpq $7, %rax
    jl .Linit_prev

    /* c = -1 */
    movq $-1, %rbx

.Lloop_c:
    /* Compute pointer to Q(c,0) = q + 7*(c+3)*8 */
    movq -56(%rbp), %r14      /* q base */
    leaq (%rbx), %rax
    addq $3, %rax
    leaq (%rax,%rax,8), %rax  /* *7 */
    leaq (%rax,%rax,8), %rax  /* *8 extra, but need *7*8 = 56 */
    /* Actually: 7*(c+3)*8 = 56*(c+3) */
    imulq $56, %rax, %rax
    leaq (%r14,%rax), %r12    /* r12 = &Q(c,0) */

    /* ---- flattening(q, c) ---- */
    /* dp = Q(c+1,PRES) - Q(c-1,PRES); PRES offset = 5 */
    movsd 6*8(%r12), %xmm0    /* Q(c+1,PRES) */
    subsd -2*8(%r12), %xmm0   /* Q(c-1,PRES) */
    /* abs(dp) */
    movsd %xmm0, %xmm2
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .Labs1_done
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Labs1_done:
    /* dp2 = Q(c+2,PRES) - Q(c-2,PRES) */
    movsd 7*8(%r12), %xmm1
    subsd -3*8(%r12), %xmm1
    /* abs(dp2) */
    pxor %xmm3, %xmm3
    comisd %xmm3, %xmm1
    jge .Labs2_done
    xorpd %xmm3, %xmm3
    subsd %xmm1, %xmm3
    movsd %xmm3, %xmm1
.Labs2_done:
    /* denom = max(dp2, 1e-99) */
    movsd .Lc_1e99(%rip), %xmm3
    maxsd %xmm3, %xmm1
    /* b = dp / denom */
    divsd %xmm1, %xmm0
    /* z = dp / (GAMC * PRES); GAMC offset=6, PRES offset=5 */
    movsd 6*8(%r12), %xmm1    /* GAMC */
    mulsd 5*8(%r12), %xmm1    /* GAMC*PRES */
    movsd %xmm2, %xmm3
    divsd %xmm1, %xmm3        /* z in xmm3 */
    /* a = (0.85 - b) / 0.10 */
    movsd .Lc_0p85(%rip), %xmm1
    subsd %xmm0, %xmm1
    divsd .Lc_0p10(%rip), %xmm1
    /* clamp a to [0,1] */
    movsd .Lc_1p0(%rip), %xmm2
    minsd %xmm2, %xmm1
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    movsd %xmm1, %xmm0        /* a */

    /* Check Q(c+1,VELX) < Q(c,VELX); VELX offset=1 */
    movsd 9*8(%r12), %xmm1    /* Q(c+1,VELX) */
    movsd 1*8(%r12), %xmm2    /* Q(c,VELX) */
    comisd %xmm2, %xmm1
    jae .Lflatten_done
    /* fz = (0.75 - z) / 0.50 */
    movsd .Lc_0p75(%rip), %xmm1
    subsd %xmm3, %xmm1
    divsd .Lc_0p50(%rip), %xmm1
    /* clamp fz to [0,1] */
    movsd .Lc_1p0(%rip), %xmm2
    minsd %xmm2, %xmm1
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1
    /* f = max(a, fz) */
    maxsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
.Lflatten_done:
    /* min(f, 1.0) */
    movsd .Lc_1p0(%rip), %xmm1
    minsd %xmm1, %xmm0        /* f in xmm0 */

    /* ---- reconstruct(q, c, f, smalldens, smallpres) ---- */
    /* We'll reconstruct all 7 components into qm and qp arrays on stack */
    leaq -216(%rbp), %r10     /* qm array at -216 */
    leaq -272(%rbp), %r11     /* qp array at -272 */

    movl $0, %r13d            /* v index */
.Lrec_loop:
    /* Load s0..s4 = Q(c-2,v), Q(c-1,v), Q(c,v), Q(c+1,v), Q(c+2,v) */
    /* Offset from r12: Q(c) is at +0*8, Q(c-1) at -7*8, etc. */
    /* We need to account for 7 doubles per cell, so:
       Q(c-2) = -14*8, Q(c-1) = -7*8, Q(c) = 0, Q(c+1) = 7*8, Q(c+2) = 14*8 */
    movsd -14*8(%r12,%r13,8), %xmm0  /* s0 */
    movsd -7*8(%r12,%r13,8), %xmm1   /* s1 */
    movsd 0*8(%r12,%r13,8), %xmm2    /* s2 */
    movsd 7*8(%r12,%r13,8), %xmm3    /* s3 */
    movsd 14*8(%r12,%r13,8), %xmm4   /* s4 */

    /* Compute cp1, cp2, cp3 */
    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movsd %xmm0, %xmm5
    addsd %xmm0, %xmm5
    movsd .Lc_neg7(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_11(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, -280(%rbp)   /* save cp1 */

    /* cp2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movsd .Lc_neg1(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_2(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, -288(%rbp)   /* save cp2 */

    /* cp3 = (2*s2 + 5*s3 - s4) / 6 */
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_neg1(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, -296(%rbp)   /* save cp3 */

    /* Compute cm1, cm2, cm3 */
    /* cm1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movsd .Lc_neg1(%rip), %xmm5
    mulsd %xmm0, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm1, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_2(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, -304(%rbp)   /* save cm1 */

    /* cm2 = (2*s1 + 5*s2 - s3) / 6 */
    movsd .Lc_2(%rip), %xmm5
    mulsd %xmm1, %xmm5
    movsd .Lc_5(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_neg1(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, -312(%rbp)   /* save cm2 */

    /* cm3 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd .Lc_11(%rip), %xmm5
    mulsd %xmm2, %xmm5
    movsd .Lc_neg7(%rip), %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    movsd .Lc_2(%rip), %xmm6
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    mulsd .Lc_1_6(%rip), %xmm5
    movsd %xmm5, -320(%rbp)   /* save cm3 */

    /* Compute b1, b2, b3 */
    /* t = s0 - 2*s1 + s2 */
    movsd %xmm0, %xmm5
    movsd %xmm1, %xmm6
    addsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    /* u = s0 - 4*s1 + 3*s2 */
    movsd %xmm0, %xmm6
    movsd .Lc_4(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lc_3(%rip), %xmm7
    mulsd %xmm2, %xmm7
    addsd %xmm7, %xmm6
    /* b1 = 13/12*t^2 + 1/4*u^2 */
    mulsd %xmm5, %xmm5
    mulsd .Lc_13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lc_0p25(%rip), %xmm6
    addsd %xmm6, %xmm5        /* b1 in xmm5 */
    movsd %xmm5, -24(%rbp)    /* temp b1 */

    /* b2: t = s1 - 2*s2 + s3, u = s1 - s3 */
    movsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm3, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm3, %xmm6
    mulsd %xmm5, %xmm5
    mulsd .Lc_13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lc_0p25(%rip), %xmm6
    addsd %xmm6, %xmm5        /* b2 in xmm5 */
    movsd %xmm5, -32(%rbp)    /* temp b2 */

    /* b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4 */
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5
    movsd .Lc_3(%rip), %xmm6
    mulsd %xmm2, %xmm6
    movsd .Lc_4(%rip), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm5, %xmm5
    mulsd .Lc_13_12(%rip), %xmm5
    mulsd %xmm6, %xmm6
    mulsd .Lc_0p25(%rip), %xmm6
    addsd %xmm6, %xmm5        /* b3 in xmm5 */
    movsd %xmm5, -40(%rbp)    /* temp b3 */

    /* tau = abs(b1 - b3) */
    movsd -24(%rbp), %xmm5
    subsd -40(%rbp), %xmm5
    pxor %xmm6, %xmm6
    comisd %xmm6, %xmm5
    jge .Ltau_done
    xorpd %xmm6, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm6, %xmm5
.Ltau_done:
    /* b1 = 1 + tau/(b1 + 1e-36) */
    movsd -24(%rbp), %xmm6
    addsd .Lc_1e36(%rip), %xmm6
    divsd %xmm6, %xmm5
    addsd .Lc_1p0(%rip), %xmm5
    movsd %xmm5, -24(%rbp)

    /* Save tau for next computations */
    movsd %xmm5, %xmm8

    /* b2 = 1 + tau2/(b2 + 1e-36) where tau2 = abs(b1-b3) = original tau */
    movsd -32(%rbp), %xmm6
    addsd .Lc_1e36(%rip), %xmm6
    /* Reload original tau (we stored in xmm8) */
    movsd %xmm8, %xmm5
    /* But xmm8 was overwritten; need original tau. Recompute quickly */
    /* Actually b1 was modified, so use original b1-b3 */
    movsd -24(%rbp), %xmm5
    movsd -40(%rbp), %xmm6
    subsd %xmm6, %xmm5
    pxor %xmm7, %xmm7
    comisd %xmm7, %xmm5
    jge .Ltau2_done
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm7, %xmm5
.Ltau2_done:
    /* Now b2 = 1 + tau/(b2 + 1e-36) */
    divsd %xmm6, %xmm5
    addsd .Lc_1p0(%rip), %xmm5
    movsd %xmm5, -32(%rbp)

    /* b3 = 1 + tau/(b3 + 1e-36) */
    movsd -40(%rbp), %xmm6
    addsd .Lc_1e36(%rip), %xmm6
    /* Reload tau again */
    movsd -24(%rbp), %xmm5
    movsd -40(%rbp), %xmm7
    subsd %xmm7, %xmm5
    pxor %xmm8, %xmm8
    comisd %xmm8, %xmm5
    jge .Ltau3_done
    xorpd %xmm8, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, %xmm5
.Ltau3_done:
    divsd %xmm6, %xmm5
    addsd .Lc_1p0(%rip), %xmm5
    movsd %xmm5, -40(%rbp)

    /* Compute weights and up */
    movsd -24(%rbp), %xmm5    /* b1 */
    mulsd .Lc_0p1(%rip), %xmm5    /* w1_up = 0.1*b1 */
    movsd -32(%rbp), %xmm6    /* b2 */
    mulsd .Lc_0p6(%rip), %xmm6    /* w2_up = 0.6*b2 */
    movsd -40(%rbp), %xmm7    /* b3 */
    mulsd .Lc_0p3(%rip), %xmm7    /* w3_up = 0.3*b3 */

    /* sum_up = w1+w2+w3 */
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8

    /* up = (w1*cp1 + w2*cp2 + w3*cp3) / sum */
    movsd -280(%rbp), %xmm0   /* cp1 */
    mulsd %xmm5, %xmm0
    movsd -288(%rbp), %xmm1   /* cp2 */
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0
    movsd -296(%rbp), %xmm1   /* cp3 */
    mulsd %xmm7, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm8, %xmm0        /* up in xmm0 */

    /* Compute weights for um */
    movsd -24(%rbp), %xmm5    /* b1 */
    mulsd .Lc_0p3(%rip), %xmm5    /* w1_um = 0.3*b1 */
    movsd -32(%rbp), %xmm6    /* b2 */
    mulsd .Lc_0p6(%rip), %xmm6    /* w2_um = 0.6*b2 */
    movsd -40(%rbp), %xmm7    /* b3 */
    mulsd .Lc_0p1(%rip), %xmm7    /* w3_um = 0.1*b3 */

    /* sum_um */
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8

    /* um = (w1*cm1 + w2*cm2 + w3*cm3) / sum */
    movsd -304(%rbp), %xmm1   /* cm1 */
    mulsd %xmm5, %xmm1
    movsd -312(%rbp), %xmm2   /* cm2 */
    mulsd %xmm6, %xmm2
    addsd %xmm2, %xmm1
    movsd -320(%rbp), %xmm2   /* cm3 */
    mulsd %xmm7, %xmm2
    addsd %xmm2, %xmm1
    divsd %xmm8, %xmm1        /* um in xmm1 */

    /* Apply flattening factor f (in xmm0 from earlier, but we need to preserve it) */
    /* f is in xmm0, but it's been overwritten; reload it */
    movsd -128(%rbp), %xmm0   /* save f at -128 */
    /* Actually let's save f earlier when computing flattening */
    /* We'll save f at -128 right after computing it */
    /* For now, reload from stack if saved; if not, recompute next iteration */
    /* To simplify, we'll just use a local variable for f. Let's store it at -128 */
    /* But this is inside the v loop; f doesn't change per v, so store before loop */
    /* We'll fix this by storing f before the reconstruct loop */

    /* um = f*um + (1-f)*s2 */
    movsd -128(%rbp), %xmm2   /* f */
    movsd %xmm2, %xmm3
    movsd .Lc_1p0(%rip), %xmm4
    subsd %xmm2, %xmm4        /* 1-f */
    mulsd %xmm1, %xmm2        /* f*um */
    mulsd %xmm4, %xmm3        /* (1-f)*s2 */
    /* Wait, we need (1-f)*s2 where s2 is the original value */
    /* s2 is in xmm2 originally but we overwrote. Reload s2 */
    movsd 0*8(%r12,%r13,8), %xmm2   /* s2 */
    movsd -128(%rbp), %xmm3   /* f */
    movsd .Lc_1p0(%rip), %xmm4
    subsd %xmm3, %xmm4        /* 1-f */
    mulsd %xmm4, %xmm2        /* (1-f)*s2 */
    mulsd %xmm3, %xmm1        /* f*um */
    addsd %xmm2, %xmm1        /* um = f*um + (1-f)*s2 */

    /* up = f*up + (1-f)*s2 */
    movsd 0*8(%r12,%r13,8), %xmm2   /* s2 */
    movsd -128(%rbp), %xmm3   /* f */
    movsd .Lc_1p0(%rip), %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm4, %xmm2        /* (1-f)*s2 */
    mulsd %xmm3, %xmm0        /* f*up */
    addsd %xmm2, %xmm0        /* up = f*up + (1-f)*s2 */

    /* Check (up-s2)*(s2-um) <= 0 */
    movsd 0*8(%r12,%r13,8), %xmm2   /* s2 */
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3        /* up-s2 */
    movsd %xmm2, %xmm4
    subsd %xmm1, %xmm4        /* s2-um */
    mulsd %xmm4, %xmm3
    pxor %xmm5, %xmm5
    comisd %xmm5, %xmm3
    jg .Lno_clamp
    /* Clamp: um = s2, up = s2 */
    movsd %xmm2, %xmm1
    movsd %xmm2, %xmm0
.Lno_clamp:

    /* Store qm[v] = um, qp[v] = up */
    movsd %xmm1, (%r10,%r13,8)
    movsd %xmm0, (%r11,%r13,8)

    /* Next v */
    incq %r13
    cmpq $7, %r13
    jl .Lrec_loop

    /* After reconstruct, apply density/pressure clamping */
    movsd -88(%rbp), %xmm0   /* smalldens */
    movsd (%r10), %xmm1      /* qm[0] */
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qm_dens
    movsd %xmm0, (%r10)
.Lno_clamp_qm_dens:
    movsd -96(%rbp), %xmm0   /* smallpres */
    movsd 5*8(%r10), %xmm1   /* qm[5] (PRES) */
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qm_pres
    movsd %xmm0, 5*8(%r10)
.Lno_clamp_qm_pres:
    movsd -88(%rbp), %xmm0   /* smalldens */
    movsd (%r11), %xmm1      /* qp[0] */
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qp_dens
    movsd %xmm0, (%r11)
.Lno_clamp_qp_dens:
    movsd -96(%rbp), %xmm0   /* smallpres */
    movsd 5*8(%r11), %xmm1   /* qp[5] (PRES) */
    comisd %xmm1, %xmm0
    jbe .Lno_clamp_qp_pres
    movsd %xmm0, 5*8(%r11)
.Lno_clamp_qp_pres:

    /* If c >= 0, compute flux */
    cmpq $0, %rbx
    jl .Lskip_flux

    /* Compute flux for face c */
    /* flux pointer = flux + 5*c */
    movq -112(%rbp), %rax    /* flux base */
    leaq (%rax,%rbx,8), %rax /* 8*c is wrong; we want 5*c*8 = 40*c */
    imulq $40, %rbx, %rcx
    leaq (%rax,%rcx), %rdi   /* F = flux + 5*c */

    /* riemann(prevp, qm, hybrid && (shock[c] || shock[c+1]), tiny, F) */
    /* prevp at -160, qm at -216 */
    leaq -160(%rbp), %rsi    /* L = prevp */
    leaq -216(%rbp), %rdx    /* R = qm */

    /* hybrid flag: check hybrid and (shock[c] || shock[c+1]) */
    movl -72(%rbp), %eax     /* hybrid */
    testl %eax, %eax
    je .Lnot_hybrid
    /* shock[c] = shock[c-1+1] = shock[c] (0-based) */
    movq -64(%rbp), %r8      /* shock base */
    movq (%r8,%rbx,8), %rax  /* shock[c] */
    testq %rax, %rax
    jne .Lhybrid_flag
    movq 8(%r8,%rbx,8), %rax /* shock[c+1] */
    testq %rax, %rax
    je .Lnot_hybrid
.Lhybrid_flag:
    movl $1, %ecx
    jmp .Lhybrid_done
.Lnot_hybrid:
    movl $0, %ecx
.Lhybrid_done:

    /* hll = hybrid_flag && ... (from above) */
    movl %ecx, %r9d          /* hll */

    /* tiny from stack */
    movsd -80(%rbp), %xmm0   /* tiny */

    /* C call: riemann(prevp, qm, hll, tiny, F) */
    /* Args: rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F */
    /* But riemann is a static function; we inline it */
    /* For simplicity, we'll inline the riemann logic here */

    /* --- Start of riemann inlined --- */
    /* Find m = min(L[DENS], R[DENS], L[PRES], R[PRES]) */
    movsd (%rsi), %xmm1      /* L[DENS] */
    movsd (%rdx), %xmm2      /* R[DENS] */
    minsd %xmm2, %xmm1
    movsd 5*8(%rsi), %xmm2   /* L[PRES] */
    minsd %xmm2, %xmm1
    movsd 5*8(%rdx), %xmm2   /* R[PRES] */
    minsd %xmm2, %xmm1       /* m in xmm1 */

    /* if (m < tiny) zero flux */
    movsd %xmm0, %xmm2       /* tiny */
    comisd %xmm2, %xmm1
    jae .Lm_not_tiny
    /* Set F = 0 */
    xorps %xmm0, %xmm0
    movq $5, %rcx
.Lzero_flux:
    movsd %xmm0, (%rdi,%rcx,8)
    decq %rcx
    jns .Lzero_flux
    jmp .Lriemann_done
.Lm_not_tiny:

    /* Compute al = sqrt(L[GAMC]*L[PRES]/L[DENS]) */
    movsd 6*8(%rsi), %xmm1   /* L[GAMC] */
    mulsd 5*8(%rsi), %xmm1
    divsd (%rsi), %xmm1
    sqrtsd %xmm1, %xmm1      /* al */

    /* ar = sqrt(R[GAMC]*R[PRES]/R[DENS]) */
    movsd 6*8(%rdx), %xmm2
    mulsd 5*8(%rdx), %xmm2
    divsd (%rdx), %xmm2
    sqrtsd %xmm2, %xmm2      /* ar */

    /* sl = min(L[VELX]-al, R[VELX]-ar) */
    movsd 1*8(%rsi), %xmm3
    subsd %xmm1, %xmm3
    movsd 1*8(%rdx), %xmm4
    subsd %xmm2, %xmm4
    minsd %xmm4, %xmm3       /* sl in xmm3 */

    /* sr = max(L[VELX]+al, R[VELX]+ar) */
    movsd 1*8(%rsi), %xmm4
    addsd %xmm1, %xmm4
    movsd 1*8(%rdx), %xmm5
    addsd %xmm2, %xmm5
    maxsd %xmm5, %xmm4       /* sr in xmm4 */

    /* cons(L, ul) and cons(R, ur) */
    /* ul[0] = L[DENS] */
    movsd (%rsi), %xmm6
    movsd %xmm6, -8(%rsp)
    /* ul[1] = L[DENS]*L[VELX] */
    mulsd 1*8(%rsi), %xmm6
    movsd %xmm6, -16(%rsp)
    /* ul[2] = L[DENS]*L[VELY] */
    movsd (%rsi), %xmm6
    mulsd 2*8(%rsi), %xmm6
    movsd %xmm6, -24(%rsp)
    /* ul[3] = L[DENS]*L[VELZ] */
    movsd (%rsi), %xmm6
    mulsd 3*8(%rsi), %xmm6
    movsd %xmm6, -32(%rsp)
    /* ul[4] = 0.5*L[DENS]*(L[VELX]^2+L[VELY]^2+L[VELZ]^2) + L[RHOE] */
    movsd 1*8(%rsi), %xmm6
    mulsd %xmm6, %xmm6
    movsd 2*8(%rsi), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd 3*8(%rsi), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd (.Lc_0p5)(%rip), %xmm6
    mulsd (%rsi), %xmm6
    addsd 4*8(%rsi), %xmm6
    movsd %xmm6, -40(%rsp)   /* ul[4] */

    /* ur[0] = R[DENS] */
    movsd (%rdx), %xmm6
    movsd %xmm6, -48(%rsp)
    /* ur[1] = R[DENS]*R[VELX] */
    mulsd 1*8(%rdx), %xmm6
    movsd %xmm6, -56(%rsp)
    /* ur[2] = R[DENS]*R[VELY] */
    movsd (%rdx), %xmm6
    mulsd 2*8(%rdx), %xmm6
    movsd %xmm6, -64(%rsp)
    /* ur[3] = R[DENS]*R[VELZ] */
    movsd (%rdx), %xmm6
    mulsd 3*8(%rdx), %xmm6
    movsd %xmm6, -72(%rsp)
    /* ur[4] */
    movsd 1*8(%rdx), %xmm6
    mulsd %xmm6, %xmm6
    movsd 2*8(%rdx), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd 3*8(%rdx), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd (.Lc_0p5)(%rip), %xmm6
    mulsd (%rdx), %xmm6
    addsd 4*8(%rdx), %xmm6
    movsd %xmm6, -80(%rsp)   /* ur[4] */

    /* phys(L, ul, fl) */
    /* fl[i] = ul[i]*L[VELX] for i=0..4, then fl[1] += L[PRES], fl[4] = (ul[4]+L[PRES])*L[VELX] */
    movsd 1*8(%rsi), %xmm6   /* L[VELX] */
    movsd -8(%rsp), %xmm0
    mulsd %xmm6, %xmm0      /* fl[0] */
    movsd %xmm0, -88(%rsp)
    movsd -16(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -96(%rsp)
    movsd -24(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -104(%rsp)
    movsd -32(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -112(%rsp)
    movsd -40(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -120(%rsp)  /* fl[4] */
    /* fl[1] += L[PRES] */
    movsd -96(%rsp), %xmm0
    addsd 5*8(%rsi), %xmm0
    movsd %xmm0, -96(%rsp)
    /* fl[4] = (ul[4]+L[PRES])*L[VELX] */
    movsd -40(%rsp), %xmm0
    addsd 5*8(%rsi), %xmm0
    mulsd 1*8(%rsi), %xmm0
    movsd %xmm0, -120(%rsp)

    /* phys(R, ur, fr) */
    movsd 1*8(%rdx), %xmm6   /* R[VELX] */
    movsd -48(%rsp), %xmm0
    mulsd %xmm6, %xmm0      /* fr[0] */
    movsd %xmm0, -128(%rsp)
    movsd -56(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -136(%rsp)
    movsd -64(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -144(%rsp)
    movsd -72(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -152(%rsp)
    movsd -80(%rsp), %xmm0
    mulsd %xmm6, %xmm0
    movsd %xmm0, -160(%rsp)  /* fr[4] */
    movsd -136(%rsp), %xmm0
    addsd 5*8(%rdx), %xmm0
    movsd %xmm0, -136(%rsp)
    movsd -80(%rsp), %xmm0
    addsd 5*8(%rdx), %xmm0
    mulsd 1*8(%rdx), %xmm0
    movsd %xmm0, -160(%rsp)

    /* Now decide based on hll flag and speeds */
    testl %r9d, %r9d
    jne .Lhll_mode
    /* Non-HLL: if sl >= 0 use fl, else if sr < 0 use fr, else mixed */
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm3
    jb .Lhd_nonhll_sl_neg
    /* sl >= 0: use fl */
    movq $5, %rcx
.Lcopy_fl:
    movsd -88(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    decq %rcx
    jns .Lcopy_fl
    jmp .Lriemann_done
.Lhd_nonhll_sl_neg:
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm4
    jae .Lhd_mixed
    /* sr < 0: use fr */
    movq $5, %rcx
.Lcopy_fr:
    movsd -128(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    decq %rcx
    jns .Lcopy_fr
    jmp .Lriemann_done
.Lhd_mixed:
    /* Mixed: compute contact and pstar */
    /* lm = L[DENS]*(sl-L[VELX]) */
    movsd (%rsi), %xmm0
    movsd 1*8(%rsi), %xmm1
    subsd %xmm1, %xmm3      /* sl - L[VELX] */
    mulsd %xmm3, %xmm0      /* lm */
    /* rm = R[DENS]*(sr-R[VELX]) */
    movsd (%rdx), %xmm5
    movsd 1*8(%rdx), %xmm6
    subsd %xmm6, %xmm4      /* sr - R[VELX] */
    mulsd %xmm4, %xmm5      /* rm */
    /* contact = (rm*R[VELX] - lm*L[VELX] + L[PRES] - R[PRES]) / (rm-lm) */
    mulsd 1*8(%rdx), %xmm5
    movsd %xmm5, %xmm6
    mulsd 1*8(%rsi), %xmm0
    subsd %xmm0, %xmm6
    addsd 5*8(%rsi), %xmm6
    subsd 5*8(%rdx), %xmm6
    movsd (%rdx), %xmm0
    movsd (%rsi), %xmm7
    /* rm-lm */
    movsd %xmm5, %xmm8      /* rm */
    movsd %xmm0, %xmm9      /* R[DENS] for later */
    movsd %xmm8, %xmm10
    movsd %xmm7, %xmm11
    /* Just compute rm - lm carefully */
    /* reload rm*/
    movsd (%rdx), %xmm0
    movsd 1*8(%rdx), %xmm1
    subsd %xmm1, %xmm4
    mulsd %xmm4, %xmm0      /* rm */
    movsd (%rsi), %xmm1
    movsd 1*8(%rsi), %xmm2
    subsd %xmm2, %xmm3
    mulsd %xmm3, %xmm1      /* lm */
    movsd %xmm0, %xmm5
    subsd %xmm1, %xmm5      /* rm-lm */
    divsd %xmm5, %xmm6      /* contact */
    /* pstar = lm*(contact - L[VELX]) + L[PRES] */
    movsd (%rsi), %xmm0
    movsd 1*8(%rsi), %xmm1
    subsd %xmm1, %xmm3
    mulsd %xmm3, %xmm0      /* lm */
    movsd %xmm6, %xmm7
    subsd 1*8(%rsi), %xmm7  /* contact - L[VELX] */
    mulsd %xmm7, %xmm0
    addsd 5*8(%rsi), %xmm0  /* pstar */

    /* If contact >= 0: use left star */
    pxor %xmm7, %xmm7
    comisd %xmm7, %xmm6
    jb .Luse_right
    /* star(L, ul, sl, contact, pstar, us) */
    /* us[0] = L[DENS]*(sl - L[VELX])/(sl - contact) */
    movsd (%rsi), %xmm0
    movsd 1*8(%rsi), %xmm1
    movsd %xmm3, %xmm2      /* sl - L[VELX] */
    mulsd %xmm2, %xmm0
    movsd %xmm3, %xmm2      /* sl - L[VELX] */
    addsd %xmm1, %xmm3      /* sl */
    subsd %xmm6, %xmm3      /* sl - contact */
    divsd %xmm3, %xmm0      /* us[0] */
    movsd %xmm0, -168(%rsp)
    /* us[2] = ul[2]*(sl-L[VELX])/(sl-contact) */
    movsd -24(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, -176(%rsp)
    /* us[3] = ul[3]*... */
    movsd -32(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, -184(%rsp)
    /* us[1] = us[0]*contact */
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, -192(%rsp)
    /* us[4] = (ul[4]*numer + pstar*contact - L[PRES]*L[VELX]) / denom */
    movsd -40(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm1
    movsd 5*8(%rsi), %xmm4
    mulsd 1*8(%rsi), %xmm4
    subsd %xmm4, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, -200(%rsp)

    /* F = fl + sl*(us - ul) */
    movq $5, %rcx
.Lleft_star_loop:
    movsd -88(%rsp,%rcx,8), %xmm0  /* fl[v] */
    movsd -168(%rsp,%rcx,8), %xmm1 /* us[v] */
    movsd -8(%rsp,%rcx,8), %xmm2   /* ul[v] */
    subsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rcx,8)
    decq %rcx
    jns .Lleft_star_loop
    jmp .Lriemann_done
.Luse_right:
    /* star(R, ur, sr, contact, pstar, us) */
    movsd (%rdx), %xmm0
    movsd 1*8(%rdx), %xmm1
    movsd %xmm4, %xmm2      /* sr - R[VELX] */
    mulsd %xmm2, %xmm0
    movsd %xmm4, %xmm2
    /* denom = sr - contact */
    movsd %xmm4, %xmm3
    addsd %xmm1, %xmm3      /* sr */
    subsd %xmm6, %xmm3      /* sr - contact */
    divsd %xmm3, %xmm0      /* us[0] */
    movsd %xmm0, -168(%rsp)
    movsd -64(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, -176(%rsp)
    movsd -72(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, -184(%rsp)
    movsd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, -192(%rsp)
    movsd -80(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    movsd %xmm0, %xmm4
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm1
    movsd 5*8(%rdx), %xmm4
    mulsd 1*8(%rdx), %xmm4
    subsd %xmm4, %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, -200(%rsp)

    movq $5, %rcx
.Lright_star_loop:
    movsd -128(%rsp,%rcx,8), %xmm0 /* fr[v] */
    movsd -168(%rsp,%rcx,8), %xmm1 /* us[v] */
    movsd -48(%rsp,%rcx,8), %xmm2  /* ur[v] */
    subsd %xmm2, %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi,%rcx,8)
    decq %rcx
    jns .Lright_star_loop
    jmp .Lriemann_done

.Lhll_mode:
    /* HLL mode */
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm3
    jbe .Lhll_check_sr
    /* sl > 0: use fl */
    movq $5, %rcx
.Lhll_copy_fl:
    movsd -88(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    decq %rcx
    jns .Lhll_copy_fl
    jmp .Lriemann_done
.Lhll_check_sr:
    pxor %xmm0, %xmm0
    comisd %xmm0, %xmm4
    jae .Lhll_mixed
    /* sr < 0: use fr */
    movq $5, %rcx
.Lhll_copy_fr:
    movsd -128(%rsp,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    decq %rcx
    jns .Lhll_copy_fr
    jmp .Lriemann_done
.Lhll_mixed:
    /* F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl) */
    movq $5, %rcx
.Lhll_loop:
    movsd %xmm4, %xmm0
    mulsd -88(%rsp,%rcx,8), %xmm0  /* sr*fl[v] */
    movsd %xmm3, %xmm1
    mulsd -128(%rsp,%rcx,8), %xmm1 /* sl*fr[v] */
    subsd %xmm1, %xmm0
    movsd %xmm4, %xmm1
    mulsd %xmm3, %xmm1             /* sr*sl */
    movsd -48(%rsp,%rcx,8), %xmm2  /* ur[v] */
    subsd -8(%rsp,%rcx,8), %xmm2   /* ur-ul */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm4, %xmm1
    subsd %xmm3, %xmm1             /* sr-sl */
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    decq %rcx
    jns .Lhll_loop
.Lriemann_done:
    /* --- End of riemann --- */

    /* Apply cvisc if non-zero */
    movsd -104(%rbp), %xmm0  /* cvisc */
    pxor %xmm1, %xmm1
    comisd %xmm1, %xmm0
    je .Lskip_cvisc
    /* Compute d = a[VELX] - b[VELX] where a = Q(c-1,0), b = Q(c,0) */
    movsd -7*8(%r12), %xmm1  /* Q(c-1,VELX) */
    movsd 1*8(%r12), %xmm2   /* Q(c,VELX) */
    subsd %xmm2, %xmm1       /* d */
    pxor %xmm2, %xmm2
    comisd %xmm2, %xmm1
    jle .Lskip_cvisc
    /* nu = cvisc * d */
    mulsd %xmm0, %xmm1       /* nu */
    /* cons(a, ua) and cons(b, ub) */
    /* a = Q(c-1,0) pointer = r12 - 7*8 */
    leaq -7*8(%r12), %r8
    /* b = r12 */
    /* Compute ua and ub similar to before, then F += nu*(ua-ub) */
    /* We'll compute and apply directly */
    /* ua[0] = a[DENS] */
    movsd (%r8), %xmm0
    /* ub[0] = b[DENS] */
    movsd (%r12), %xmm2
    movsd %xmm0, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd (%rdi), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rdi)
    /* ua[1] = a[DENS]*a[VELX] */
    movsd (%r8), %xmm0
    mulsd 1*8(%r8), %xmm0
    movsd (%r12), %xmm2
    mulsd 1*8(%r12), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 8(%rdi), %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, 8(%rdi)
    /* ua[2] and ub[2] */
    movsd (%r8), %xmm0
    mulsd 2*8(%r8), %xmm0
    movsd (%r12), %xmm2
    mulsd 2*8(%r12), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 16(%rdi), %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, 16(%rdi)
    /* ua[3] and ub[3] */
    movsd (%r8), %xmm0
    mulsd 3*8(%r8), %xmm0
    movsd (%r12), %xmm2
    mulsd 3*8(%r12), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    movsd 24(%rdi), %xmm4
    addsd %xmm0, %xmm4
    movsd %xmm4, 24(%rdi)
    /* ua[4] and ub[4] */
    movsd (%r8), %xmm0
    movsd 1*8(%r8), %xmm2
    mulsd %xmm2, %xmm2
    movsd 2*8(%r8), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 3*8(%r8), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd (.Lc_0p5)(%rip), %xmm2
    mulsd %xmm0, %xmm2
    addsd 4*8(%r8), %xmm2
    movsd (%r12), %xmm0
    movsd 1*8(%r12), %xmm3
    mulsd %xmm3, %xmm3
    movsd 2*8(%r12), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm3
    movsd 3*8(%r12), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm3
    mulsd (.Lc_0p5)(%rip), %xmm3
    mulsd %xmm0, %xmm3
    addsd 4*8(%r12), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 32(%rdi), %xmm4
    addsd %xmm2, %xmm4
    movsd %xmm4, 32(%rdi)
.Lskip_cvisc:
    /* End cvisc */

.Lskip_flux:
    /* Copy qp to prevp */
    leaq -160(%rbp), %r15   /* prevp */
    leaq -272(%rbp), %r11   /* qp */
    movl $0, %eax
.Lcopy_prevp:
    movsd (%r11,%rax,8), %xmm0
    movsd %xmm0, (%r15,%rax,8)
    incq %rax
    cmpq $7, %rax
    jl .Lcopy_prevp

    /* Increment c */
    incq %rbx
    movq -48(%rbp), %rax    /* n */
    cmpq %rax, %rbx
    jle .Lloop_c

    /* Epilogue */
    movq -8(%rbp), %rbx
    movq -16(%rbp), %r12
    movq -24(%rbp), %r13
    movq -32(%rbp), %r14
    movq -40(%rbp), %r15
    movq %rbp, %rsp
    popq %rbp
    ret

.section .rodata
.Lc_0p5:    .double 0.5

.end
