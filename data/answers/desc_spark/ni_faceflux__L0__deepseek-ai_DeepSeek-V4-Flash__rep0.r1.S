    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

/* void ni_faceflux(long n, const double *q, const long *shock,
                    long hybrid, double tiny, double smalldens,
                    double smallpres, double cvisc, double *flux) */

/* System V calling convention:
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   r8  = flux
*/

ni_faceflux:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $248, %rsp

    /* Store arguments */
    movq %rdi, %rbx            /* n */
    movq %rsi, %r9             /* q */
    movq %rdx, %r10            /* shock */
    movq %r8, %r11             /* flux */
    movq %rcx, %r12            /* hybrid */

    /* Save FP arguments on stack */
    movsd %xmm0, 0(%rsp)       /* tiny */
    movsd %xmm1, 8(%rsp)       /* smalldens */
    movsd %xmm2, 16(%rsp)      /* smallpres */
    movsd %xmm3, 24(%rsp)      /* cvisc */

    /* Local buffers:
       32(%rsp)   prevp[7]
       88(%rsp)   qm[7]
       144(%rsp)  qp[7]
       200(%rsp)  temp riemann storage (ul, fl, etc.)
    */
    movl $7, %ecx
    xorps %xmm0, %xmm0
    leaq 32(%rsp), %rdi
.Linit_prev:
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Linit_prev

    /* Main loop: c = -1 .. n */
    movq $-1, %rcx             /* c */

.Lloop_c:
    /* flattening(q, c) -> f in xmm4 */
    /* compute base pointer for cell c */
    movq %rcx, %rax
    imulq $7, %rax, %rax
    addq $3, %rax
    shlq $3, %rax
    addq %r9, %rax             /* base = q + (7*c+3)*8 */

    /* dp = |Q(c+1,PRES) - Q(c-1,PRES)| */
    movsd 32+56(%rax), %xmm0   /* Q(c+1,PRES) */
    movsd 32-56(%rax), %xmm1   /* Q(c-1,PRES) */
    subsd %xmm1, %xmm0
    movapd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm1         /* dp */

    /* dp2 = |Q(c+2,PRES) - Q(c-2,PRES)| */
    movsd 32+112(%rax), %xmm3  /* Q(c+2,PRES) */
    movsd 32-112(%rax), %xmm4  /* Q(c-2,PRES) */
    subsd %xmm4, %xmm3
    movapd %xmm3, %xmm4
    xorpd %xmm5, %xmm5
    subsd %xmm3, %xmm5
    maxsd %xmm5, %xmm4         /* dp2 */

    /* b = dp / max(dp2, 1e-99) */
    movsd .Lconst_1e99(%rip), %xmm5
    maxsd %xmm5, %xmm4
    divsd %xmm4, %xmm1         /* b in xmm1 */

    /* z = dp / (Q(c,GAMC) * Q(c,PRES)) */
    movsd 40(%rax), %xmm4      /* GAMC */
    mulsd 32(%rax), %xmm4      /* GAMC * PRES */
    divsd %xmm4, %xmm0         /* z in xmm0 (dp / denom) */

    /* a = min(max((0.85 - b)/0.10, 0.0), 1.0) */
    movsd .Lconst_085(%rip), %xmm4
    subsd %xmm1, %xmm4
    divsd .Lconst_010(%rip), %xmm4
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4
    movsd .Lconst_1(%rip), %xmm5
    minsd %xmm5, %xmm4         /* a = xmm4 */

    /* f = 1.0 */
    movsd .Lconst_1(%rip), %xmm6

    /* if (Q(c+1,VELX) < Q(c,VELX)) */
    movsd 8(%rax), %xmm5       /* Q(c,VELX) */
    movsd 8+56(%rax), %xmm7    /* Q(c+1,VELX) */
    ucomisd %xmm5, %xmm7
    jae .Lskip_compress

    /* fz = min(max((0.75 - z)/0.50, 0.0), 1.0) */
    movsd .Lconst_075(%rip), %xmm5
    subsd %xmm0, %xmm5
    divsd .Lconst_050(%rip), %xmm5
    xorpd %xmm0, %xmm0
    maxsd %xmm0, %xmm5
    movsd .Lconst_1(%rip), %xmm0
    minsd %xmm0, %xmm5

    /* f = max(a, fz) */
    maxsd %xmm4, %xmm5
    movapd %xmm5, %xmm6

.Lskip_compress:
    /* f = min(f, 1.0) */
    movsd .Lconst_1(%rip), %xmm4
    minsd %xmm4, %xmm6
    movapd %xmm6, %xmm4        /* f in xmm4 */

    /* reconstruct(q, c, f, smalldens, smallpres, qm, qp) */
    /* We'll fill qm at 88(%rsp), qp at 144(%rsp) */
    xorl %eax, %eax            /* v = 0 */

.Lreconstruct_v:
    /* Compute s0..s4 = Q(c-2,v) .. Q(c+2,v) */
    /* base = q + (7*c+3)*8 + v*8 */
    movq %rcx, %rdx
    imulq $7, %rdx, %rdx
    addq $3, %rdx
    shlq $3, %rdx
    addq %r9, %rdx
    leaq (%rdx,%rax,8), %rdx   /* base_v */

    movsd -112(%rdx), %xmm0    /* s0 */
    movsd -56(%rdx), %xmm1     /* s1 */
    movsd (%rdx), %xmm2        /* s2 */
    movsd 56(%rdx), %xmm3      /* s3 */
    movsd 112(%rdx), %xmm4     /* s4 */

    /* cp1 = (2*s0 - 7*s1 + 11*s2) / 6 */
    movapd %xmm0, %xmm5
    addsd %xmm5, %xmm5         /* 2*s0 */
    movsd .Lconst_7(%rip), %xmm6
    mulsd %xmm1, %xmm6
    subsd %xmm6, %xmm5
    movsd .Lconst_11(%rip), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    divsd .Lconst_6(%rip), %xmm5   /* cp1 = xmm5 */

    /* cp2 = (-s1 + 5*s2 + 2*s3) / 6 */
    movapd %xmm1, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm6, %xmm7         /* -s1 */
    movsd .Lconst_5(%rip), %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm3, %xmm8
    addsd %xmm8, %xmm8
    addsd %xmm8, %xmm7
    divsd .Lconst_6(%rip), %xmm7   /* cp2 = xmm7 */

    /* cp3 = (2*s2 + 5*s3 - s4) / 6 */
    movapd %xmm2, %xmm8
    addsd %xmm8, %xmm8
    movsd .Lconst_5(%rip), %xmm9
    mulsd %xmm3, %xmm9
    addsd %xmm9, %xmm8
    subsd %xmm4, %xmm8
    divsd .Lconst_6(%rip), %xmm8   /* cp3 = xmm8 */

    /* cm1 = (-s0 + 5*s1 + 2*s2) / 6 */
    movapd %xmm0, %xmm9
    xorpd %xmm10, %xmm10
    subsd %xmm9, %xmm10
    movsd .Lconst_5(%rip), %xmm11
    mulsd %xmm1, %xmm11
    addsd %xmm11, %xmm10
    movapd %xmm2, %xmm11
    addsd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .Lconst_6(%rip), %xmm10  /* cm1 = xmm10 */

    /* cm2 = (2*s1 + 5*s2 - s3) / 6 */
    movapd %xmm1, %xmm11
    addsd %xmm11, %xmm11
    movsd .Lconst_5(%rip), %xmm12
    mulsd %xmm2, %xmm12
    addsd %xmm12, %xmm11
    subsd %xmm3, %xmm11
    divsd .Lconst_6(%rip), %xmm11  /* cm2 = xmm11 */

    /* cm3 = (11*s2 - 7*s3 + 2*s4) / 6 */
    movsd .Lconst_11(%rip), %xmm12
    mulsd %xmm2, %xmm12
    movsd .Lconst_7(%rip), %xmm13
    mulsd %xmm3, %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm4, %xmm13
    addsd %xmm13, %xmm13
    addsd %xmm13, %xmm12
    divsd .Lconst_6(%rip), %xmm12  /* cm3 = xmm12 */

    /* Compute smoothness indicators b1,b2,b3 */
    /* t = s0 - 2*s1 + s2 ; u = s0 - 4*s1 + 3*s2 */
    movapd %xmm0, %xmm13
    movapd %xmm1, %xmm14
    addsd %xmm14, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm2, %xmm13        /* t */
    movapd %xmm0, %xmm14
    movsd .Lconst_4(%rip), %xmm15
    mulsd %xmm1, %xmm15
    subsd %xmm15, %xmm14
    movsd .Lconst_3(%rip), %xmm15
    mulsd %xmm2, %xmm15
    addsd %xmm15, %xmm14       /* u */
    mulsd %xmm13, %xmm13
    mulsd .Lconst_13_12(%rip), %xmm13
    mulsd %xmm14, %xmm14
    mulsd .Lconst_025(%rip), %xmm14
    addsd %xmm14, %xmm13       /* b1 = xmm13 */

    /* t = s1 - 2*s2 + s3 ; u = s1 - s3 */
    movapd %xmm1, %xmm14
    movapd %xmm2, %xmm15
    addsd %xmm15, %xmm15
    subsd %xmm15, %xmm14
    addsd %xmm3, %xmm14        /* t */
    movapd %xmm1, %xmm15
    subsd %xmm3, %xmm15        /* u */
    mulsd %xmm14, %xmm14
    mulsd .Lconst_13_12(%rip), %xmm14
    mulsd %xmm15, %xmm15
    mulsd .Lconst_025(%rip), %xmm15
    addsd %xmm15, %xmm14       /* b2 = xmm14 */

    /* t = s2 - 2*s3 + s4 ; u = 3*s2 - 4*s3 + s4 */
    movapd %xmm2, %xmm15
    movapd %xmm3, %xmm5
    addsd %xmm5, %xmm5
    subsd %xmm5, %xmm15
    addsd %xmm4, %xmm15        /* t */
    movapd %xmm2, %xmm5
    mulsd .Lconst_3(%rip), %xmm5
    movsd .Lconst_4(%rip), %xmm6
    mulsd %xmm3, %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm4, %xmm5         /* u */
    mulsd %xmm15, %xmm15
    mulsd .Lconst_13_12(%rip), %xmm15
    mulsd %xmm5, %xmm5
    mulsd .Lconst_025(%rip), %xmm5
    addsd %xmm5, %xmm15        /* b3 = xmm15 */

    /* tau = |b1 - b3| */
    movapd %xmm13, %xmm5
    subsd %xmm15, %xmm5
    movapd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    maxsd %xmm7, %xmm6         /* tau = xmm6 */

    /* b1 = 1 + tau/(b1+1e-36) */
    movsd .Lconst_1e36(%rip), %xmm7
    addsd %xmm7, %xmm13
    divsd %xmm13, %xmm6
    movsd .Lconst_1(%rip), %xmm7
    addsd %xmm7, %xmm6         /* b1_mod = xmm6 */

    /* b2 = 1 + tau/(b2+1e-36) */
    movapd %xmm6, %xmm5        /* keep tau? no, tau overwritten! Need to save tau earlier. We'll recompute or store. */
    /* Fix: save tau earlier. Let's store tau in memory before overwriting. */
    /* We'll redo from here with careful register usage. */
    /* Since we already lost tau, we will recompute it later. Simpler: recompute tau now from saved b1,b3. */
    movapd %xmm6, %xmm5        /* currently b1_mod in xmm6, but we need original tau. */
    /* Instead, recompute tau */
    movapd %xmm13, %xmm7       /* b1 */
    subsd %xmm15, %xmm7
    movapd %xmm7, %xmm8
    xorpd %xmm9, %xmm9
    subsd %xmm7, %xmm9
    maxsd %xmm9, %xmm8         /* tau */

    movsd .Lconst_1e36(%rip), %xmm7
    addsd %xmm7, %xmm14        /* b2 + 1e-36 */
    movapd %xmm8, %xmm7
    divsd %xmm14, %xmm7
    movsd .Lconst_1(%rip), %xmm14
    addsd %xmm14, %xmm7        /* b2_mod = xmm7 */

    /* b3 = 1 + tau/(b3+1e-36) */
    movsd .Lconst_1e36(%rip), %xmm14
    addsd %xmm14, %xmm15       /* b3 + 1e-36 */
    movapd %xmm8, %xmm14
    divsd %xmm15, %xmm14
    movsd .Lconst_1(%rip), %xmm15
    addsd %xmm15, %xmm14       /* b3_mod = xmm14 */

    /* now have b1_mod = xmm6, b2_mod = xmm7, b3_mod = xmm14 */

    /* w1p = 0.1*b1_mod, w2p = 0.6*b2_mod, w3p = 0.3*b3_mod */
    movsd .Lconst_01(%rip), %xmm15
    mulsd %xmm6, %xmm15        /* w1p */
    movsd .Lconst_06(%rip), %xmm5
    mulsd %xmm7, %xmm5        /* w2p */
    movsd .Lconst_03(%rip), %xmm3
    mulsd %xmm14, %xmm3       /* w3p */

    /* sum = w1p+w2p+w3p */
    movapd %xmm15, %xmm2
    addsd %xmm5, %xmm2
    addsd %xmm3, %xmm2

    /* up = (w1p/sum)*cp1 + (w2p/sum)*cp2 + (w3p/sum)*cp3 */
    divsd %xmm2, %xmm15
    mulsd %xmm5, %xmm15       /* w1p/sum * cp1 */
    divsd %xmm2, %xmm5
    mulsd %xmm7, %xmm5        /* w2p/sum * cp2 */
    divsd %xmm2, %xmm3
    mulsd %xmm8, %xmm3        /* w3p/sum * cp3 */
    addsd %xmm5, %xmm15
    addsd %xmm3, %xmm15       /* up */

    /* w1m = 0.3*b1_mod, w2m = 0.6*b2_mod, w3m = 0.1*b3_mod */
    movsd .Lconst_03(%rip), %xmm10
    mulsd %xmm6, %xmm10       /* w1m */
    movsd .Lconst_06(%rip), %xmm11
    mulsd %xmm7, %xmm11       /* w2m */
    movsd .Lconst_01(%rip), %xmm12
    mulsd %xmm14, %xmm12      /* w3m */

    /* sum = w1m+w2m+w3m */
    movapd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13

    /* um = (w1m/sum)*cm1 + (w2m/sum)*cm2 + (w3m/sum)*cm3 */
    divsd %xmm13, %xmm10
    mulsd %xmm10, %xmm10      /* w1m/sum * cm1 */
    divsd %xmm13, %xmm11
    mulsd %xmm11, %xmm11      /* w2m/sum * cm2 */
    divsd %xmm13, %xmm12
    mulsd %xmm12, %xmm12      /* w3m/sum * cm3 */
    addsd %xmm11, %xmm10
    addsd %xmm12, %xmm10      /* um */

    /* Now apply flattening: um = f*um + (1-f)*s2; up = f*up + (1-f)*s2 */
    movapd %xmm10, %xmm11
    mulsd %xmm4, %xmm11       /* f*um */
    movapd %xmm15, %xmm12
    mulsd %xmm4, %xmm12       /* f*up */
    movsd .Lconst_1(%rip), %xmm5
    subsd %xmm4, %xmm5        /* 1-f */
    movapd %xmm2, %xmm6       /* s2 */
    mulsd %xmm5, %xmm6        /* (1-f)*s2 */
    addsd %xmm6, %xmm11       /* um */
    addsd %xmm6, %xmm12       /* up */

    /* Check (up - s2)*(s2 - um) <= 0 */
    movapd %xmm12, %xmm13
    subsd %xmm2, %xmm13       /* up - s2 */
    movapd %xmm2, %xmm14
    subsd %xmm11, %xmm14      /* s2 - um */
    mulsd %xmm14, %xmm13      /* product */
    xorpd %xmm15, %xmm15
    ucomisd %xmm13, %xmm15
    jb .Lkeep_recon
    /* If product < 0, set um=up=s2 */
    movapd %xmm2, %xmm11
    movapd %xmm2, %xmm12
.Lkeep_recon:

    /* Store qm[v] = um, qp[v] = up */
    leaq 88(%rsp), %rdi
    leaq 144(%rsp), %rsi
    movsd %xmm11, (%rdi,%rax,8)
    movsd %xmm12, (%rsi,%rax,8)

    incq %rax
    cmpq $7, %rax
    jl .Lreconstruct_v

    /* Apply density/pressure floors */
    movsd 88(%rsp), %xmm0
    ucomisd 8(%rsp), %xmm0
    jae .Lskip_qm_dens
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 88(%rsp)
.Lskip_qm_dens:
    movsd 88+32(%rsp), %xmm0
    ucomisd 16(%rsp), %xmm0
    jae .Lskip_qm_pres
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 88+32(%rsp)
.Lskip_qm_pres:
    movsd 144(%rsp), %xmm0
    ucomisd 8(%rsp), %xmm0
    jae .Lskip_qp_dens
    movsd 8(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
.Lskip_qp_dens:
    movsd 144+32(%rsp), %xmm0
    ucomisd 16(%rsp), %xmm0
    jae .Lskip_qp_pres
    movsd 16(%rsp), %xmm0
    movsd %xmm0, 144+32(%rsp)
.Lskip_qp_pres:

    /* If c >= 0, do riemann */
    testq %rcx, %rcx
    js .Lskip_riemann_call

    /* F = flux + 5*c */
    movq %rcx, %rax
    imulq $5, %rax, %rax
    shlq $3, %rax
    addq %r11, %rax           /* F pointer */

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq %r12, %rdx
    testq %rdx, %rdx
    je .Lhll_false
    movq (%r10,%rcx,8), %rdx
    testq %rdx, %rdx
    jne .Lhll_true
    movq 8(%r10,%rcx,8), %rdx
    testq %rdx, %rdx
    jne .Lhll_true
.Lhll_false:
    xorl %r13d, %r13d
    jmp .Lhll_done
.Lhll_true:
    movl $1, %r13d
.Lhll_done:

    /* riemann(prevp @32, qm @88, hll, tiny @0, F) */
    /* We'll implement riemann inline. We'll use stack for ul, ur, fl, fr, us.
       Use 200(%rsp) as base for temporary arrays.
       Layout:
       200-240: ul[5]
       240-280: ur[5]
       280-320: fl[5]
       320-360: fr[5]
       360-400: us[5]
    */

    /* Check m < tiny */
    movsd 32(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd 32+32(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd 88+32(%rsp), %xmm1
    minsd %xmm1, %xmm0
    ucomisd 0(%rsp), %xmm0
    jae .Lm_not_small

    /* F all zero */
    xorps %xmm0, %xmm0
    movl $5, %ecx
.Lzero_loop:
    movsd %xmm0, (%rax)
    addq $8, %rax
    decq %rcx
    jnz .Lzero_loop
    jmp .Lriemann_done

.Lm_not_small:
    /* al = sqrt(L[5]*L[4]/L[0]) */
    movsd 32+40(%rsp), %xmm0
    mulsd 32+32(%rsp), %xmm0
    divsd 32(%rsp), %xmm0
    sqrtpd %xmm0, %xmm0
    movapd %xmm0, %xmm5       /* al */

    /* ar = sqrt(R[5]*R[4]/R[0]) */
    movsd 88+40(%rsp), %xmm1
    mulsd 88+32(%rsp), %xmm1
    divsd 88(%rsp), %xmm1
    sqrtpd %xmm1, %xmm1
    movapd %xmm1, %xmm6       /* ar */

    /* sl = min(L[1]-al, R[1]-ar) */
    movsd 32+8(%rsp), %xmm2
    subsd %xmm5, %xmm2
    movsd 88+8(%rsp), %xmm3
    subsd %xmm6, %xmm3
    minsd %xmm3, %xmm2        /* sl */
    /* sr = max(L[1]+al, R[1]+ar) */
    movsd 32+8(%rsp), %xmm3
    addsd %xmm5, %xmm3
    movsd 88+8(%rsp), %xmm4
    addsd %xmm6, %xmm4
    maxsd %xmm4, %xmm3        /* sr */

    /* cons(L) -> ul */
    movsd 32(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)    /* ul[0] */
    mulsd 32+8(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)    /* ul[1] */
    movsd 32(%rsp), %xmm0
    mulsd 32+16(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)    /* ul[2] */
    movsd 32(%rsp), %xmm0
    mulsd 32+24(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)    /* ul[3] */
    movsd 32+8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 32+16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 32+24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 32(%rsp), %xmm0
    mulsd .Lconst_05(%rip), %xmm0
    addsd 32+48(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)    /* ul[4] */

    /* cons(R) -> ur */
    movsd 88(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    mulsd 88+8(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 88(%rsp), %xmm0
    mulsd 88+16(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 88(%rsp), %xmm0
    mulsd 88+24(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 88+8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 88+16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 88+24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 88(%rsp), %xmm0
    mulsd .Lconst_05(%rip), %xmm0
    addsd 88+48(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)

    /* phys(L, ul) -> fl */
    movsd 200(%rsp), %xmm0
    mulsd 32+8(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 208(%rsp), %xmm0
    mulsd 32+8(%rsp), %xmm0
    addsd 32+32(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 216(%rsp), %xmm0
    mulsd 32+8(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    movsd 224(%rsp), %xmm0
    mulsd 32+8(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 232(%rsp), %xmm0
    addsd 32+32(%rsp), %xmm0
    mulsd 32+8(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)

    /* phys(R, ur) -> fr */
    movsd 240(%rsp), %xmm0
    mulsd 88+8(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 88+8(%rsp), %xmm0
    addsd 88+32(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd 256(%rsp), %xmm0
    mulsd 88+8(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 264(%rsp), %xmm0
    mulsd 88+8(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    movsd 272(%rsp), %xmm0
    addsd 88+32(%rsp), %xmm0
    mulsd 88+8(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)

    /* Now dispatch on hll */
    testl %r13d, %r13d
    jne .Lhll_branch

    /* Non-HLL (exact) */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm2        /* sl >= 0? */
    jae .Lsl_pos

    movsd 0(%rsp), %xmm0        /* tiny not needed */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm3        /* sr < 0? */
    jb .Lsr_neg

    /* else exact with star */
    /* lm = L[0]*(sl - L[1]) */
    movsd 32(%rsp), %xmm0
    subsd 32+8(%rsp), %xmm0
    mulsd %xmm2, %xmm0         /* lm */
    /* rm = R[0]*(sr - R[1]) */
    movsd 88(%rsp), %xmm1
    subsd 88+8(%rsp), %xmm1
    mulsd %xmm3, %xmm1         /* rm */

    /* contact = (rm*R[1] - lm*L[1] + L[4] - R[4]) / (rm - lm) */
    mulsd 88+8(%rsp), %xmm1
    mulsd 32+8(%rsp), %xmm0
    subsd %xmm0, %xmm1
    movsd 32+32(%rsp), %xmm4
    subsd 88+32(%rsp), %xmm4
    addsd %xmm4, %xmm1         /* numerator */
    movapd %xmm3, %xmm2        /* sr */
    movapd %xmm3, %xmm4        /* sr for later? careful */
    /* we lost lm, rm? recompute for denominator */
    movsd 32(%rsp), %xmm0
    subsd 32+8(%rsp), %xmm0
    mulsd %xmm2, %xmm0         /* lm again */
    movsd 88(%rsp), %xmm5
    subsd 88+8(%rsp), %xmm5
    mulsd %xmm3, %xmm5         /* rm again */
    subsd %xmm0, %xmm5
    divsd %xmm5, %xmm1         /* contact */
    movapd %xmm1, %xmm6        /* save contact */

    /* pstar = lm*(contact - L[1]) + L[4] */
    subsd 32+8(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    addsd 32+32(%rsp), %xmm1   /* pstar */

    if (contact >= 0) → left star
    xorpd %xmm4, %xmm4
    ucomisd %xmm6, %xmm4
    jb .Lcontact_neg

    /* star(L, ul, sl, contact, pstar) -> us */
    movapd %xmm2, %xmm0        /* sl */
    subsd 32+8(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    subsd %xmm6, %xmm2
    divsd %xmm2, %xmm0         /* us[0] */
    movsd %xmm0, 360(%rsp)
    movapd %xmm0, %xmm1
    mulsd %xmm6, %xmm1         /* us[1] */
    movsd %xmm1, 368(%rsp)
    movapd %xmm0, %xmm1
    mulsd 32+16(%rsp), %xmm1
    divsd %xmm2, %xmm1         /* us[2] */
    movsd %xmm1, 376(%rsp)
    movapd %xmm0, %xmm1
    mulsd 32+24(%rsp), %xmm1
    divsd %xmm2, %xmm1         /* us[3] */
    movsd %xmm1, 384(%rsp)
    movapd %xmm0, %xmm1
    mulsd 32+48(%rsp), %xmm1
    subsd %xmm6, %xmm0         /* sl - contact */
    divsd %xmm0, %xmm1         /* us[4] */
    /* wait us[4] formula: (ul[4]*numer + pstar*contact - L[4]*L[1]) / denom */
    /* redo properly */
    movapd %xmm2, %xmm0        /* sl */
    subsd 32+8(%rsp), %xmm0    /* sl - L[1] */
    mulsd 232(%rsp), %xmm0     /* ul[4]*numer */
    movapd %xmm1, %xmm3        /* pstar */
    mulsd %xmm6, %xmm3         /* pstar*contact */
    addsd %xmm3, %xmm0
    movsd 32+32(%rsp), %xmm3
    mulsd 32+8(%rsp), %xmm3    /* L[4]*L[1] */
    subsd %xmm3, %xmm0
    movapd %xmm2, %xmm3
    subsd %xmm6, %xmm3         /* sl - contact */
    divsd %xmm3, %xmm0
    movsd %xmm0, 392(%rsp)     /* us[4] */

    /* F = fl + sl*(us - ul) */
    leaq 280(%rsp), %rsi       /* fl */
    leaq 360(%rsp), %rdi       /* us */
    movl $5, %ecx
    movq %rax, %rdx            /* F */
.Lstar_left_loop:
    movsd (%rdi), %xmm0
    subsd (%rsi), %xmm0
    mulsd %xmm2, %xmm0         /* sl * (us-ul) */
    movsd (%rsi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    decq %rcx
    jnz .Lstar_left_loop
    jmp .Lriemann_done

.Lcontact_neg:
    /* star(R, ur, sr, contact, pstar) */
    movapd %xmm3, %xmm0        /* sr */
    subsd 88+8(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    subsd %xmm6, %xmm3
    divsd %xmm3, %xmm0         /* us[0] */
    movsd %xmm0, 360(%rsp)
    movapd %xmm0, %xmm1
    mulsd %xmm6, %xmm1
    movsd %xmm1, 368(%rsp)
    movapd %xmm0, %xmm1
    mulsd 88+16(%rsp), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, 376(%rsp)
    movapd %xmm0, %xmm1
    mulsd 88+24(%rsp), %xmm1
    divsd %xmm3, %xmm1
    movsd %xmm1, 384(%rsp)
    movapd %xmm3, %xmm0        /* sr */
    subsd 88+8(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0     /* ur[4]*numer */
    movapd %xmm1, %xmm4        /* pstar */
    mulsd %xmm6, %xmm4
    addsd %xmm4, %xmm0
    movsd 88+32(%rsp), %xmm4
    mulsd 88+8(%rsp), %xmm4
    subsd %xmm4, %xmm0
    subsd %xmm6, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, 392(%rsp)

    leaq 320(%rsp), %rsi       /* fr */
    leaq 360(%rsp), %rdi       /* us */
    movl $5, %ecx
    movq %rax, %rdx
.Lstar_right_loop:
    movsd (%rdi), %xmm0
    subsd (%rsi), %xmm0
    mulsd %xmm2, %xmm0         /* sr * (us-ur) */
    movsd (%rsi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    decq %rcx
    jnz .Lstar_right_loop
    jmp .Lriemann_done

.Lsl_pos:
    /* copy fl to F */
    leaq 280(%rsp), %rsi
    movl $5, %ecx
    movq %rax, %rdi
.Lcopy_fl_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lcopy_fl_loop
    jmp .Lriemann_done

.Lsr_neg:
    /* copy fr to F */
    leaq 320(%rsp), %rsi
    movl $5, %ecx
    movq %rax, %rdi
.Lcopy_fr_loop:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lcopy_fr_loop
    jmp .Lriemann_done

.Lhll_branch:
    /* HLL */
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm2
    ja .Lhll_sl_pos
    ucomisd %xmm1, %xmm3
    jb .Lhll_sr_neg

    /* middle: F = (sr*fl - sl*fr + sr*sl*(ur-ul)) / (sr-sl) */
    movapd %xmm3, %xmm4        /* sr */
    movapd %xmm2, %xmm5        /* sl */
    movsd 280(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    movsd 320(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 240(%rsp), %xmm1
    subsd 200(%rsp), %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, (%rax)

    movsd 288(%rsp), %xmm0
    mulsd %xmm4, %xmm0
    movsd 328(%rsp), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd 248(%rsp), %xmm1
    subsd 208(%rsp), %xmm1
    mulsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm0
    movsd %xmm0, 8(%rax)

    movsd 296(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    movsd 336(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 256(%rsp), %xmm1
    subsd 216(%rsp), %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, 16(%rax)

    movsd 304(%rsp), %xmm0
    mulsd %xmm4, %xmm0
    movsd 344(%rsp), %xmm1
    mulsd %xmm5, %xmm1
    subsd %xmm1, %xmm0
    movsd 264(%rsp), %xmm1
    subsd 224(%rsp), %xmm1
    mulsd %xmm4, %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm0
    movsd %xmm0, 24(%rax)

    movsd 312(%rsp), %xmm0
    mulsd %xmm3, %xmm0
    movsd 352(%rsp), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd 272(%rsp), %xmm1
    subsd 232(%rsp), %xmm1
    mulsd %xmm3, %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    subsd %xmm2, %xmm3
    divsd %xmm3, %xmm0
    movsd %xmm0, 32(%rax)
    jmp .Lriemann_done

.Lhll_sl_pos:
    leaq 280(%rsp), %rsi
    movl $5, %ecx
    movq %rax, %rdi
.Lhll_copy_fl:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lhll_copy_fl
    jmp .Lriemann_done

.Lhll_sr_neg:
    leaq 320(%rsp), %rsi
    movl $5, %ecx
    movq %rax, %rdi
.Lhll_copy_fr:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lhll_copy_fr
.Lriemann_done:

    /* cvisc != 0 → add artificial viscosity */
    movsd 24(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lskip_cvisc

    /* d = a[VELX] - b[VELX] */
    movq %rcx, %rdx
    imulq $7, %rdx, %rdx
    addq $3, %rdx
    shlq $3, %rdx
    addq %r9, %rdx
    movsd -48(%rdx), %xmm1    /* a[1] */
    movsd (%rdx), %xmm2       /* b[1] */
    subsd %xmm2, %xmm1        /* d */
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm1        /* max(d,0) */
    mulsd 24(%rsp), %xmm1     /* nu */

    /* compute ua and ub from a,b */
    movsd -48(%rdx), %xmm2    /* a[0] */
    movsd %xmm2, 200(%rsp)    /* ua[0] */
    mulsd -48(%rdx), %xmm2
    movsd %xmm2, 208(%rsp)
    movsd -48(%rdx), %xmm2
    mulsd -40(%rdx), %xmm2
    movsd %xmm2, 216(%rsp)
    movsd -48(%rdx), %xmm2
    mulsd -32(%rdx), %xmm2
    movsd %xmm2, 224(%rsp)
    movsd -48(%rdx), %xmm2
    mulsd -48(%rdx), %xmm2
    movsd -40(%rdx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -32(%rdx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd .Lconst_05(%rip), %xmm2
    mulsd -48(%rdx), %xmm2
    addsd 8(%rdx), %xmm2      /* + a[6] */
    movsd %xmm2, 232(%rsp)

    movsd (%rdx), %xmm2
    movsd %xmm2, 240(%rsp)
    mulsd 8(%rdx), %xmm2
    movsd %xmm2, 248(%rsp)
    movsd (%rdx), %xmm2
    mulsd 16(%rdx), %xmm2
    movsd %xmm2, 256(%rsp)
    movsd (%rdx), %xmm2
    mulsd 24(%rdx), %xmm2
    movsd %xmm2, 264(%rsp)
    movsd (%rdx), %xmm2
    mulsd 8(%rdx), %xmm2
    movsd 16(%rdx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%rdx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd .Lconst_05(%rip), %xmm2
    mulsd (%rdx), %xmm2
    addsd 48(%rdx), %xmm2
    movsd %xmm2, 272(%rsp)

    /* F[v] += nu * (ua[v] - ub[v]) for v=0..4 */
    movl $5, %ecx
    leaq 200(%rsp), %rsi
    leaq 240(%rsp), %rdi
    movq %rax, %rdx
.Lcvisc_loop:
    movsd (%rsi), %xmm2
    subsd (%rdi), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%rdx), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%rdx)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    decq %rcx
    jnz .Lcvisc_loop

.Lskip_cvisc:

.Lskip_riemann_call:

    /* copy qp to prevp */
    leaq 144(%rsp), %rsi
    leaq 32(%rsp), %rdi
    movl $7, %ecx
.Lcopy_prevp:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lcopy_prevp

    /* next c */
    incq %rcx
    cmpq %rbx, %rcx
    jle .Lloop_c

    /* epilogue */
    addq $248, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lconst_0:   .double 0.0
.Lconst_1:   .double 1.0
.Lconst_01:  .double 0.1
.Lconst_03:  .double 0.3
.Lconst_06:  .double 0.6
.Lconst_05:  .double 0.5
.Lconst_075: .double 0.75
.Lconst_085: .double 0.85
.Lconst_010: .double 0.10
.Lconst_050: .double 0.50
.Lconst_1e99: .double 1e-99
.Lconst_1e36: .double 1e-36
.Lconst_13_12: .double 1.0833333333333333
.Lconst_025: .double 0.25
.Lconst_7: .double 7.0
.Lconst_11: .double 11.0
.Lconst_5: .double 5.0
.Lconst_4: .double 4.0
.Lconst_3: .double 3.0
.Lconst_6: .double 6.0
.size ni_faceflux, .-ni_faceflux
