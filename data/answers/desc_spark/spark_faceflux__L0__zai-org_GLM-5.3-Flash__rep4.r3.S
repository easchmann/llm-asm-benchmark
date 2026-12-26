/* spark_faceflux: flattening + WENO-Z reconstruction + HLLC/HLL flux + artificial viscosity.
   GNU as, AT&T syntax, x86-64 System V. Scalar SSE2 only.
   Stack frame: 0 prevp[7] | 56 qm[7] | 112 qp[7] | 168 UL[5] | 208 UR[5]
                | 248 FL[5] | 288 FR[5] | 328 US[4] | 368 b1' | 376 b2' | 384 b3' */

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function
    .p2align 4
spark_faceflux:
    pushq   %rbp
    subq    $400, %rsp
    movq    $-1, %r9                    /* c = -1 */

.Louter:
    /* ---------------- f = flattening(q, c) -> xmm4 ---------------- */
    movsd   .Lone(%rip), %xmm4          /* m = 1.0 */
    movq    %rsi, %rax
    movq    %r9, %r10
    imulq   $56, %r10, %r10
    addq    %r10, %rax                  /* rax = q + 56*c */
    leaq    168(%rax), %r10             /* r10 = &Q(c-1,0) (ii = c-1) */
    movl    $3, %ebp
.Lflat:
    movsd   88(%r10), %xmm7
    subsd   -24(%r10), %xmm7            /* dp  = P(ii+1) - P(ii-1) */
    movsd   144(%r10), %xmm8
    subsd   -80(%r10), %xmm8            /* dp2 = P(ii+2) - P(ii-2) */
    movsd   %xmm7, %xmm9
    andpd   .Labs(%rip), %xmm9          /* ad = |dp| */
    movsd   %xmm8, %xmm10
    andpd   .Labs(%rip), %xmm10         /* ad2 = |dp2| */
    movsd   %xmm9, %xmm13               /* save ad */
    movsd   %xmm10, %xmm11
    maxsd   .L1e99(%rip), %xmm11        /* max(ad2,1e-99) */
    divsd   %xmm11, %xmm9               /* beta = ad/max(ad2,1e-99) */
    movsd   40(%r10), %xmm11
    mulsd   32(%r10), %xmm11            /* gamc*pres of cell ii */
    divsd   %xmm11, %xmm13              /* z = ad/(gamc*pres) */
    movsd   .Lp85(%rip), %xmm14
    subsd   %xmm9, %xmm14               /* 0.85 - beta */
    movsd   .Lp85(%rip), %xmm15
    subsd   .Lp75(%rip), %xmm15         /* 0.85 - 0.75 */
    divsd   %xmm15, %xmm14              /* f */
    minsd   .Lone(%rip), %xmm14
    maxsd   .Lzero(%rip), %xmm14        /* clamp to [0,1] */
    movsd   64(%r10), %xmm9             /* VELX(ii+1) */
    ucomisd -48(%r10), %xmm9            /* vs VELX(ii-1) */
    jnb     .Lflatelse
    movsd   .Lp75(%rip), %xmm9
    subsd   %xmm13, %xmm9               /* 0.75 - z */
    movsd   .Lp75(%rip), %xmm10
    subsd   .Lp25(%rip), %xmm10         /* 0.75 - 0.25 */
    divsd   %xmm10, %xmm9               /* fz */
    minsd   .Lone(%rip), %xmm9
    maxsd   %xmm9, %xmm14               /* f = max(f, fz) */
    jmp     .Lflatcont
.Lflatelse:
    movsd   .Lone(%rip), %xmm14         /* f = 1.0 */
.Lflatcont:
    minsd   %xmm14, %xmm4               /* m = min(m, f) */
    addq    $56, %r10
    decl    %ebp
    jnz     .Lflat

    /* ---------------- reconstruct -> qm (56), qp (112) ---------------- */
    leaq    112(%rax), %r10             /* r10 = &Q(c-2, 0) */
    leaq    112(%rsp), %rax             /* rax = &qp[v] */
    leaq    56(%rsp), %r11              /* r11 = &qm[v] */
    movl    $7, %ebp
.Lrec:
    movsd   (%r10), %xmm5               /* s0 = Q(c-2,v) */
    movsd   56(%r10), %xmm6             /* s1 = Q(c-1,v) */
    movsd   112(%r10), %xmm7            /* s2 = Q(c,v)   */
    movsd   168(%r10), %xmm8            /* s3 = Q(c+1,v) */
    movsd   224(%r10), %xmm9            /* s4 = Q(c+2,v) */
    /* b1 */
    movsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm10              /* 2*s1 */
    movsd   %xmm5, %xmm13
    subsd   %xmm10, %xmm13
    addsd   %xmm7, %xmm13               /* t = s0 - 2s1 + s2 */
    movsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm10, %xmm10              /* 4*s1 */
    movsd   %xmm7, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm7, %xmm11               /* 3*s2 */
    movsd   %xmm5, %xmm14
    subsd   %xmm10, %xmm14
    addsd   %xmm11, %xmm14              /* u = s0 - 4s1 + 3s2 */
    movsd   %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    mulsd   .L1312(%rip), %xmm10
    movsd   %xmm14, %xmm15
    mulsd   %xmm14, %xmm15
    mulsd   .Lp25(%rip), %xmm15
    addsd   %xmm15, %xmm10              /* b1 */
    movsd   %xmm10, 368(%rsp)
    /* b2 */
    movsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm10              /* 2*s2 */
    movsd   %xmm6, %xmm13
    subsd   %xmm10, %xmm13
    addsd   %xmm8, %xmm13               /* t = s1 - 2s2 + s3 */
    movsd   %xmm6, %xmm14
    subsd   %xmm8, %xmm14               /* u = s1 - s3 */
    movsd   %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    mulsd   .L1312(%rip), %xmm10
    movsd   %xmm14, %xmm15
    mulsd   %xmm14, %xmm15
    mulsd   .Lp25(%rip), %xmm15
    addsd   %xmm15, %xmm10              /* b2 */
    movsd   %xmm10, 376(%rsp)
    /* b3 */
    movsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm10              /* 2*s3 */
    movsd   %xmm7, %xmm13
    subsd   %xmm10, %xmm13
    addsd   %xmm9, %xmm13               /* t = s2 - 2s3 + s4 */
    movsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm10
    addsd   %xmm7, %xmm10               /* 3*s2 */
    movsd   %xmm8, %xmm11
    addsd   %xmm11, %xmm11
    addsd   %xmm11, %xmm11              /* 4*s3 */
    movsd   %xmm10, %xmm14
    subsd   %xmm11, %xmm14
    addsd   %xmm9, %xmm14               /* u = 3s2 - 4s3 + s4 */
    movsd   %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    mulsd   .L1312(%rip), %xmm10
    movsd   %xmm14, %xmm15
    mulsd   %xmm14, %xmm15
    mulsd   .Lp25(%rip), %xmm15
    addsd   %xmm15, %xmm10              /* b3 (raw) in xmm10 */
    /* tau = |b1-b3| ; b'i = 1 + tau/(bi + 1e-36) */
    movsd   368(%rsp), %xmm13
    subsd   %xmm10, %xmm13
    andpd   .Labs(%rip), %xmm13         /* tau */
    movsd   368(%rsp), %xmm14
    addsd   .L1em36(%rip), %xmm14
    movsd   %xmm13, %xmm15
    divsd   %xmm14, %xmm15
    addsd   .Lone(%rip), %xmm15
    movsd   %xmm15, 368(%rsp)           /* b1' */
    movsd   376(%rsp), %xmm14
    addsd   .L1em36(%rip), %xmm14
    movsd   %xmm13, %xmm15
    divsd   %xmm14, %xmm15
    addsd   .Lone(%rip), %xmm15
    movsd   %xmm15, 376(%rsp)           /* b2' */
    movsd   %xmm10, %xmm14
    addsd   .L1em36(%rip), %xmm14
    movsd   %xmm13, %xmm15
    divsd   %xmm14, %xmm15
    addsd   .Lone(%rip), %xmm15
    movsd   %xmm15, 384(%rsp)           /* b3' */
    /* ---- up (weights 0.1, 0.6, 0.3) ----
       a1/a2/a3 kept in xmm10/xmm11/xmm12; sum and inv in separate regs. */
    movsd   368(%rsp), %xmm10
    mulsd   .Lp1(%rip), %xmm10          /* a1 = 0.1*b1' */
    movsd   376(%rsp), %xmm11
    mulsd   .Lp6(%rip), %xmm11          /* a2 = 0.6*b2' */
    movsd   384(%rsp), %xmm12
    mulsd   .Lp3(%rip), %xmm12          /* a3 = 0.3*b3' */
    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13              /* sum */
    movsd   .Lone(%rip), %xmm15
    divsd   %xmm13, %xmm15              /* inv = 1/sum */
    mulsd   %xmm15, %xmm10              /* w1 = a1*inv */
    mulsd   %xmm15, %xmm11              /* w2 = a2*inv */
    mulsd   %xmm15, %xmm12              /* w3 = a3*inv */
    movsd   %xmm5, %xmm14               /* (2/6)s0 + (-7/6)s1 + (11/6)s2 */
    mulsd   .L236(%rip), %xmm14
    movsd   %xmm6, %xmm15
    mulsd   .Lm76(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   .L116(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14              /* w1 * st1 */
    movsd   %xmm6, %xmm15               /* (-1/6)s1 + (5/6)s2 + (2/6)s3 */
    mulsd   .Lm16(%rip), %xmm15
    movsd   %xmm7, %xmm13
    mulsd   .Lp56(%rip), %xmm13
    addsd   %xmm13, %xmm15
    movsd   %xmm8, %xmm13
    mulsd   .L236(%rip), %xmm13
    addsd   %xmm13, %xmm15
    mulsd   %xmm11, %xmm15              /* w2 * st2 */
    addsd   %xmm15, %xmm14
    movsd   %xmm7, %xmm15               /* (2/6)s2 + (5/6)s3 + (-1/6)s4 */
    mulsd   .L236(%rip), %xmm15
    movsd   %xmm8, %xmm13
    mulsd   .Lp56(%rip), %xmm13
    addsd   %xmm13, %xmm15
    movsd   %xmm9, %xmm13
    mulsd   .Lm16(%rip), %xmm13
    addsd   %xmm13, %xmm15
    mulsd   %xmm12, %xmm15              /* w3 * st3 */
    addsd   %xmm15, %xmm14              /* up_pre */
    movsd   %xmm4, %xmm13
    mulsd   %xmm14, %xmm13              /* f * up_pre */
    movsd   .Lone(%rip), %xmm15
    subsd   %xmm4, %xmm15               /* 1 - f */
    mulsd   %xmm7, %xmm15               /* (1-f) * s2 */
    addsd   %xmm15, %xmm13              /* up (kept in xmm13) */
    /* ---- um (weights 0.3, 0.6, 0.1) ---- */
    movsd   368(%rsp), %xmm10
    mulsd   .Lp3(%rip), %xmm10          /* a1 = 0.3*b1' */
    movsd   376(%rsp), %xmm11
    mulsd   .Lp6(%rip), %xmm11          /* a2 = 0.6*b2' */
    movsd   384(%rsp), %xmm12
    mulsd   .Lp1(%rip), %xmm12          /* a3 = 0.1*b3' */
    movsd   %xmm10, %xmm15              /* sum */
    addsd   %xmm11, %xmm15
    addsd   %xmm12, %xmm15
    movsd   .Lone(%rip), %xmm14
    divsd   %xmm15, %xmm14              /* inv */
    mulsd   %xmm14, %xmm10              /* w1 = a1*inv */
    mulsd   %xmm14, %xmm11              /* w2 = a2*inv */
    mulsd   %xmm14, %xmm12              /* w3 = a3*inv */
    movsd   %xmm5, %xmm14               /* (-1/6)s0 + (5/6)s1 + (2/6)s2 */
    mulsd   .Lm16(%rip), %xmm14
    movsd   %xmm6, %xmm15
    mulsd   .Lp56(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm7, %xmm15
    mulsd   .L236(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14              /* w1 * st1 */
    movsd   %xmm6, %xmm15               /* (2/6)s1 + (5/6)s2 + (-1/6)s3 */
    mulsd   .L236(%rip), %xmm15
    movsd   %xmm7, %xmm5                /* s0 consumed; use xmm5 as scratch */
    mulsd   .Lp56(%rip), %xmm5
    addsd   %xmm5, %xmm15
    movsd   %xmm8, %xmm5
    mulsd   .Lm16(%rip), %xmm5
    addsd   %xmm5, %xmm15
    mulsd   %xmm11, %xmm15              /* w2 * st2 */
    addsd   %xmm15, %xmm14
    movsd   %xmm7, %xmm15               /* (11/6)s2 + (-7/6)s3 + (2/6)s4 */
    mulsd   .L116(%rip), %xmm15
    movsd   %xmm8, %xmm5
    mulsd   .Lm76(%rip), %xmm5
    addsd   %xmm5, %xmm15
    movsd   %xmm9, %xmm5
    mulsd   .L236(%rip), %xmm5
    addsd   %xmm5, %xmm15
    mulsd   %xmm12, %xmm15              /* w3 * st3 */
    addsd   %xmm15, %xmm14              /* um_pre */
    movsd   %xmm4, %xmm15
    mulsd   %xmm14, %xmm15              /* f * um_pre */
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm4, %xmm5                /* 1 - f */
    mulsd   %xmm7, %xmm5                /* (1-f) * s2 */
    addsd   %xmm5, %xmm15               /* um (xmm15; up intact in xmm13) */
    /* monotonicity: if ((up-s2)*(s2-um) <= 0) { up = s2; um = s2; } */
    movsd   %xmm13, %xmm11
    subsd   %xmm7, %xmm11               /* up - s2 */
    movsd   %xmm7, %xmm12
    subsd   %xmm15, %xmm12              /* s2 - um */
    mulsd   %xmm12, %xmm11
    ucomisd .Lzero(%rip), %xmm11
    jbe     .Lresmon
    jmp     .Lkeepmon
.Lresmon:
    movsd   %xmm7, %xmm13
    movsd   %xmm7, %xmm15
.Lkeepmon:
    movsd   %xmm13, (%rax)              /* qp[v] = up */
    movsd   %xmm15, (%r11)              /* qm[v] = um */
    addq    $8, %rax
    addq    $8, %r11
    addq    $8, %r10
    decl    %ebp
    jnz     .Lrec

    /* floors */
    movsd   112(%rsp), %xmm5
    maxsd   %xmm1, %xmm5
    movsd   %xmm5, 112(%rsp)            /* qp[DENS] */
    movsd   144(%rsp), %xmm5
    maxsd   %xmm2, %xmm5
    movsd   %xmm5, 144(%rsp)            /* qp[PRES] */
    movsd   56(%rsp), %xmm5
    maxsd   %xmm1, %xmm5
    movsd   %xmm5, 56(%rsp)             /* qm[DENS] */
    movsd   88(%rsp), %xmm5
    maxsd   %xmm2, %xmm5
    movsd   %xmm5, 88(%rsp)             /* qm[PRES] */

    /* ---------------- face work (only c >= 0) ---------------- */
    testq   %r9, %r9
    js      .Lstore
.Ldoface:
    movq    %r9, %rax                   /* F = flux + 5*c */
    imulq   $40, %rax, %rax
    addq    %r8, %rax
    movq    %r9, %r11
    shlq    $3, %r11
    addq    %rdx, %r11                  /* r11 = &shock[c] */
    cmpq    $0, (%r11)
    jne     .Lhllx
    cmpq    $0, 8(%r11)
    jne     .Lhllx
    xorl    %r11d, %r11d                /* hll = 0 */
    jmp     .Lrierun
.Lhllx:
    movq    %rcx, %r11                  /* hll = hybrid */
.Lrierun:
    movsd   (%rsp), %xmm5               /* rL = prevp[DENS] */
    movsd   8(%rsp), %xmm6              /* uL */
    movsd   32(%rsp), %xmm7             /* pL */
    movsd   56(%rsp), %xmm8             /* rR = qm[DENS] */
    movsd   64(%rsp), %xmm9             /* uR */
    movsd   88(%rsp), %xmm10            /* pR */
    /* (rL < tiny && rL > 0) || ... -> zero flux */
    ucomisd %xmm0, %xmm5
    jnb     .Lck2
    ucomisd .Lzero(%rip), %xmm5
    ja      .Lzflux
.Lck2:
    ucomisd %xmm0, %xmm8
    jnb     .Lck3
    ucomisd .Lzero(%rip), %xmm8
    ja      .Lzflux
.Lck3:
    ucomisd %xmm0, %xmm7
    jnb     .Lck4
    ucomisd .Lzero(%rip), %xmm7
    ja      .Lzflux
.Lck4:
    ucomisd %xmm0, %xmm10
    jnb     .Lckd
    ucomisd .Lzero(%rip), %xmm10
    ja      .Lzflux
.Lckd:
    /* wave speeds */
    movsd   40(%rsp), %xmm11            /* L[GAMC] */
    mulsd   %xmm7, %xmm11
    divsd   %xmm5, %xmm11
    sqrtsd  %xmm11, %xmm11              /* cL */
    movsd   96(%rsp), %xmm12            /* R[GAMC] */
    mulsd   %xmm10, %xmm12
    divsd   %xmm8, %xmm12
    sqrtsd  %xmm12, %xmm12              /* cR */
    movsd   %xmm6, %xmm13
    subsd   %xmm11, %xmm13              /* uL-cL */
    movsd   %xmm9, %xmm15
    subsd   %xmm12, %xmm15              /* uR-cR */
    minsd   %xmm15, %xmm13              /* SL */
    movsd   %xmm6, %xmm14
    addsd   %xmm11, %xmm14              /* uL+cL */
    movsd   %xmm9, %xmm15
    addsd   %xmm12, %xmm15              /* uR+cR */
    maxsd   %xmm15, %xmm14              /* SR */
    /* UL, FL */
    movsd   %xmm5, %xmm11
    mulsd   %xmm6, %xmm11               /* rL*uL */
    movsd   %xmm11, 176(%rsp)           /* UL[1] */
    movsd   %xmm11, 248(%rsp)           /* FL[0] */
    movsd   %xmm5, 168(%rsp)            /* UL[0] */
    movsd   %xmm6, %xmm12
    mulsd   %xmm6, %xmm12               /* uL^2 */
    movsd   16(%rsp), %xmm15
    mulsd   %xmm15, %xmm15              /* vyL^2 */
    addsd   %xmm15, %xmm12
    movsd   24(%rsp), %xmm15
    mulsd   %xmm15, %xmm15              /* vzL^2 */
    addsd   %xmm15, %xmm12              /* u2L */
    movsd   .Lp5(%rip), %xmm11
    mulsd   %xmm5, %xmm11               /* 0.5*rL */
    mulsd   %xmm12, %xmm11
    addsd   48(%rsp), %xmm11            /* + L[RHOE] */
    movsd   %xmm11, 200(%rsp)           /* UL[4] */
    addsd   %xmm7, %xmm11
    mulsd   %xmm6, %xmm11
    movsd   %xmm11, 280(%rsp)           /* FL[4] */
    movsd   %xmm5, %xmm11
    mulsd   16(%rsp), %xmm11
    movsd   %xmm11, 184(%rsp)           /* UL[2] */
    movsd   %xmm5, %xmm11
    mulsd   24(%rsp), %xmm11
    movsd   %xmm11, 192(%rsp)           /* UL[3] */
    movsd   248(%rsp), %xmm11
    mulsd   %xmm6, %xmm11
    addsd   %xmm7, %xmm11
    movsd   %xmm11, 256(%rsp)           /* FL[1] */
    movsd   248(%rsp), %xmm11
    mulsd   16(%rsp), %xmm11
    movsd   %xmm11, 264(%rsp)           /* FL[2] */
    movsd   248(%rsp), %xmm11
    mulsd   24(%rsp), %xmm11
    movsd   %xmm11, 272(%rsp)           /* FL[3] */
    /* UR, FR */
    movsd   %xmm8, %xmm11
    mulsd   %xmm9, %xmm11               /* rR*uR */
    movsd   %xmm11, 216(%rsp)           /* UR[1] */
    movsd   %xmm11, 288(%rsp)           /* FR[0] */
    movsd   %xmm8, 208(%rsp)            /* UR[0] */
    movsd   %xmm9, %xmm12
    mulsd   %xmm9, %xmm12               /* uR^2 */
    movsd   72(%rsp), %xmm15
    mulsd   %xmm15, %xmm15              /* vyR^2 */
    addsd   %xmm15, %xmm12
    movsd   80(%rsp), %xmm15
    mulsd   %xmm15, %xmm15              /* vzR^2 */
    addsd   %xmm15, %xmm12              /* u2R */
    movsd   .Lp5(%rip), %xmm11
    mulsd   %xmm8, %xmm11
    mulsd   %xmm12, %xmm11
    addsd   104(%rsp), %xmm11           /* + R[RHOE] */
    movsd   %xmm11, 240(%rsp)           /* UR[4] */
    addsd   %xmm10, %xmm11
    mulsd   %xmm9, %xmm11
    movsd   %xmm11, 320(%rsp)           /* FR[4] */
    movsd   %xmm8, %xmm11
    mulsd   72(%rsp), %xmm11
    movsd   %xmm11, 224(%rsp)           /* UR[2] */
    movsd   %xmm8, %xmm11
    mulsd   80(%rsp), %xmm11
    movsd   %xmm11, 232(%rsp)           /* UR[3] */
    movsd   288(%rsp), %xmm11
    mulsd   %xmm9, %xmm11
    addsd   %xmm10, %xmm11
    movsd   %xmm11, 296(%rsp)           /* FR[1] */
    movsd   288(%rsp), %xmm11
    mulsd   72(%rsp), %xmm11
    movsd   %xmm11, 304(%rsp)           /* FR[2] */
    movsd   288(%rsp), %xmm11
    mulsd   80(%rsp), %xmm11
    movsd   %xmm11, 312(%rsp)           /* FR[3] */
    /* dispatch */
    testq   %r11, %r11
    jz      .Lexact
    ucomisd .Lzero(%rip), %xmm13
    ja      .LcopyFL                    /* SL > 0 -> FL */
    ucomisd .Lzero(%rip), %xmm14
    jb      .LcopyFR                    /* SR < 0 -> FR */
    /* HLL average */
    movsd   %xmm14, %xmm15
    mulsd   %xmm13, %xmm15              /* SR*SL */
    movsd   %xmm14, %xmm12
    subsd   %xmm13, %xmm12              /* SR-SL */
    leaq    248(%rsp), %r11             /* r11 -> FL[0] */
    movl    $5, %ebp
.Lhll_v:
    movsd   (%r11), %xmm11
    mulsd   %xmm14, %xmm11              /* FL*SR */
    movsd   40(%r11), %xmm5             /* FR[v] */
    mulsd   %xmm13, %xmm5
    subsd   %xmm5, %xmm11
    movsd   -40(%r11), %xmm5            /* UR[v] */
    subsd   -80(%r11), %xmm5            /* - UL[v] */
    mulsd   %xmm15, %xmm5
    addsd   %xmm5, %xmm11
    divsd   %xmm12, %xmm11
    movsd   %xmm11, (%rax)
    addq    $8, %r11
    addq    $8, %rax
    decl    %ebp
    jnz     .Lhll_v
    jmp     .Lvisc
.LcopyFL:
    movsd   248(%rsp), %xmm5
    movsd   %xmm5, (%rax)
    movsd   256(%rsp), %xmm5
    movsd   %xmm5, 8(%rax)
    movsd   264(%rsp), %xmm5
    movsd   %xmm5, 16(%rax)
    movsd   272(%rsp), %xmm5
    movsd   %xmm5, 24(%rax)
    movsd   280(%rsp), %xmm5
    movsd   %xmm5, 32(%rax)
    jmp     .Lvisc
.LcopyFR:
    movsd   288(%rsp), %xmm5
    movsd   %xmm5, (%rax)
    movsd   296(%rsp), %xmm5
    movsd   %xmm5, 8(%rax)
    movsd   304(%rsp), %xmm5
    movsd   %xmm5, 16(%rax)
    movsd   312(%rsp), %xmm5
    movsd   %xmm5, 24(%rax)
    movsd   320(%rsp), %xmm5
    movsd   %xmm5, 32(%rax)
    jmp     .Lvisc
.Lzflux:
    pxor    %xmm5, %xmm5
    movq    %xmm5, (%rax)
    movq    %xmm5, 8(%rax)
    movq    %xmm5, 16(%rax)
    movq    %xmm5, 24(%rax)
    movq    %xmm5, 32(%rax)
    jmp     .Lvisc
.Lexact:
    ucomisd .Lzero(%rip), %xmm13
    jnb     .LcopyFL                    /* SL >= 0 -> FL */
    /* qs */
    movsd   %xmm8, %xmm11
    mulsd   %xmm9, %xmm11               /* rR*uR */
    movsd   %xmm14, %xmm15
    subsd   %xmm9, %xmm15               /* nR = SR-uR */
    mulsd   %xmm15, %xmm11              /* rR*uR*nR */
    movsd   %xmm5, %xmm12
    mulsd   %xmm6, %xmm12               /* rL*uL */
    movsd   %xmm13, %xmm4
    subsd   %xmm6, %xmm4                /* nL = SL-uL */
    mulsd   %xmm4, %xmm12               /* rL*uL*nL */
    subsd   %xmm12, %xmm11
    addsd   %xmm7, %xmm11
    subsd   %xmm10, %xmm11              /* numerator */
    movsd   %xmm8, %xmm12
    mulsd   %xmm15, %xmm12              /* rR*nR */
    movsd   %xmm5, %xmm15               /* rL (nR consumed) */
    mulsd   %xmm4, %xmm15               /* rL*nL */
    subsd   %xmm15, %xmm12              /* denominator */
    divsd   %xmm12, %xmm11              /* qs */
    /* ps */
    movsd   %xmm11, %xmm12
    subsd   %xmm6, %xmm12               /* qs-uL */
    mulsd   %xmm12, %xmm15              /* rL*nL*(qs-uL) */
    addsd   %xmm7, %xmm15               /* ps */
    ucomisd .Lzero(%rip), %xmm11
    jnb     .LexL                       /* qs >= 0 */
    ucomisd .Lzero(%rip), %xmm14
    jnb     .LexR                       /* SR >= 0 */
    jmp     .LcopyFR
.LexL:
    movsd   %xmm13, %xmm12
    subsd   %xmm11, %xmm12              /* dL = SL-qs */
    movsd   168(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 328(%rsp)            /* US0 = UL0*nL/dL */
    movsd   %xmm5, %xmm10
    mulsd   %xmm11, %xmm10
    movsd   %xmm10, 336(%rsp)           /* US1 = US0*qs */
    movsd   328(%rsp), %xmm10
    subsd   168(%rsp), %xmm10
    mulsd   %xmm13, %xmm10
    addsd   248(%rsp), %xmm10
    movsd   %xmm10, (%rax)              /* F0 */
    movsd   336(%rsp), %xmm10
    subsd   176(%rsp), %xmm10
    mulsd   %xmm13, %xmm10
    addsd   256(%rsp), %xmm10
    movsd   %xmm10, 8(%rax)             /* F1 */
    movsd   184(%rsp), %xmm10
    mulsd   %xmm4, %xmm10
    divsd   %xmm12, %xmm10
    movsd   %xmm10, 344(%rsp)           /* US2 = UL2*nL/dL */
    subsd   184(%rsp), %xmm10
    mulsd   %xmm13, %xmm10
    addsd   264(%rsp), %xmm10
    movsd   %xmm10, 16(%rax)            /* F2 */
    movsd   192(%rsp), %xmm10
    mulsd   %xmm4, %xmm10
    divsd   %xmm12, %xmm10
    movsd   %xmm10, 352(%rsp)           /* US3 */
    subsd   192(%rsp), %xmm10
    mulsd   %xmm13, %xmm10
    addsd   272(%rsp), %xmm10
    movsd   %xmm10, 24(%rax)            /* F3 */
    movsd   200(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm12, %xmm5               /* UL4*nL/dL */
    movsd   %xmm15, %xmm8
    mulsd   %xmm11, %xmm8               /* ps*qs */
    movsd   %xmm7, %xmm9
    mulsd   %xmm6, %xmm9                /* pL*uL */
    subsd   %xmm9, %xmm8
    divsd   %xmm12, %xmm8
    addsd   %xmm8, %xmm5                /* US4 */
    subsd   200(%rsp), %xmm5
    mulsd   %xmm13, %xmm5
    addsd   280(%rsp), %xmm5
    movsd   %xmm5, 32(%rax)             /* F4 */
    jmp     .Lvisc
.LexR:
    movsd   %xmm14, %xmm12
    subsd   %xmm11, %xmm12              /* dR = SR-qs */
    movsd   %xmm14, %xmm4
    subsd   %xmm9, %xmm4                /* nR = SR-uR */
    movsd   208(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm12, %xmm5
    movsd   %xmm5, 328(%rsp)            /* US0 = UR0*nR/dR */
    movsd   %xmm5, %xmm10
    mulsd   %xmm11, %xmm10
    movsd   %xmm10, 336(%rsp)           /* US1 = US0*qs */
    movsd   328(%rsp), %xmm10
    subsd   208(%rsp), %xmm10
    mulsd   %xmm14, %xmm10
    addsd   288(%rsp), %xmm10
    movsd   %xmm10, (%rax)              /* F0 */
    movsd   336(%rsp), %xmm10
    subsd   216(%rsp), %xmm10
    mulsd   %xmm14, %xmm10
    addsd   296(%rsp), %xmm10
    movsd   %xmm10, 8(%rax)             /* F1 */
    movsd   224(%rsp), %xmm10
    mulsd   %xmm4, %xmm10
    divsd   %xmm12, %xmm10
    movsd   %xmm10, 344(%rsp)           /* US2 */
    subsd   224(%rsp), %xmm10
    mulsd   %xmm14, %xmm10
    addsd   304(%rsp), %xmm10
    movsd   %xmm10, 16(%rax)            /* F2 */
    movsd   232(%rsp), %xmm10
    mulsd   %xmm4, %xmm10
    divsd   %xmm12, %xmm10
    movsd   %xmm10, 352(%rsp)           /* US3 */
    subsd   232(%rsp), %xmm10
    mulsd   %xmm14, %xmm10
    addsd   312(%rsp), %xmm10
    movsd   %xmm10, 24(%rax)            /* F3 */
    movsd   240(%rsp), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm12, %xmm5               /* UR4*nR/dR */
    movsd   %xmm15, %xmm8
    mulsd   %xmm11, %xmm8               /* ps*qs */
    movsd   88(%rsp), %xmm10            /* pR */
    mulsd   %xmm9, %xmm10               /* pR*uR */
    subsd   %xmm10, %xmm8
    divsd   %xmm12, %xmm8
    addsd   %xmm8, %xmm5                /* US4 */
    subsd   240(%rsp), %xmm5
    mulsd   %xmm14, %xmm5
    addsd   320(%rsp), %xmm5
    movsd   %xmm5, 32(%rax)             /* F4 */
.Lvisc:
    movq    %r9, %rax                   /* F = flux + 5*c */
    imulq   $40, %rax, %rax
    addq    %r8, %rax
    movq    %r9, %r10
    imulq   $56, %r10, %r10
    addq    %rsi, %r10                  /* r10 = q + 56*c */
    leaq    224(%r10), %r11             /* r11 = &Q(c,0)   (b) */
    leaq    -56(%r11), %r10             /* r10 = &Q(c-1,0) (a) */
    /* avisc = cvisc * max(a.ux - b.ux, 0) */
    movsd   8(%r10), %xmm15
    subsd   8(%r11), %xmm15
    maxsd   .Lzero(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    /* energies */
    movsd   8(%r10), %xmm12
    mulsd   %xmm12, %xmm12
    movsd   16(%r10), %xmm13
    mulsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    movsd   24(%r10), %xmm13
    mulsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    movsd   (%r10), %xmm13
    mulsd   .Lp5(%rip), %xmm13
    mulsd   %xmm12, %xmm13
    addsd   48(%r10), %xmm13            /* ea */
    movsd   8(%r11), %xmm12
    mulsd   %xmm12, %xmm12
    movsd   16(%r11), %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm12
    movsd   24(%r11), %xmm14
    mulsd   %xmm14, %xmm14
    addsd   %xmm14, %xmm12
    movsd   (%r11), %xmm14
    mulsd   .Lp5(%rip), %xmm14
    mulsd   %xmm12, %xmm14
    addsd   48(%r11), %xmm14            /* eb */
    /* F[v] += avisc * (...) */
    movsd   (%r10), %xmm12
    subsd   (%r11), %xmm12
    mulsd   %xmm15, %xmm12
    addsd   (%rax), %xmm12
    movsd   %xmm12, (%rax)              /* F[0] */
    movsd   (%r10), %xmm12
    mulsd   8(%r10), %xmm12
    movsd   (%r11), %xmm5
    mulsd   8(%r11), %xmm5
    subsd   %xmm5, %xmm12
    mulsd   %xmm15, %xmm12
    addsd   8(%rax), %xmm12
    movsd   %xmm12, 8(%rax)             /* F[1] */
    movsd   (%r10), %xmm12
    mulsd   16(%r10), %xmm12
    movsd   (%r11), %xmm5
    mulsd   16(%r11), %xmm5
    subsd   %xmm5, %xmm12
    mulsd   %xmm15, %xmm12
    addsd   16(%rax), %xmm12
    movsd   %xmm12, 16(%rax)            /* F[2] */
    movsd   (%r10), %xmm12
    mulsd   24(%r10), %xmm12
    movsd   (%r11), %xmm5
    mulsd   24(%r11), %xmm5
    subsd   %xmm5, %xmm12
    mulsd   %xmm15, %xmm12
    addsd   24(%rax), %xmm12
    movsd   %xmm12, 24(%rax)            /* F[3] */
    movsd   %xmm13, %xmm12
    subsd   %xmm14, %xmm12
    mulsd   %xmm15, %xmm12
    addsd   32(%rax), %xmm12
    movsd   %xmm12, 32(%rax)            /* F[4] */
.Lstore:
    /* prevp = qp */
    movsd   112(%rsp), %xmm5
    movsd   %xmm5, (%rsp)
    movsd   120(%rsp), %xmm5
    movsd   %xmm5, 8(%rsp)
    movsd   128(%rsp), %xmm5
    movsd   %xmm5, 16(%rsp)
    movsd   136(%rsp), %xmm5
    movsd   %xmm5, 24(%rsp)
    movsd   144(%rsp), %xmm5
    movsd   %xmm5, 32(%rsp)
    movsd   152(%rsp), %xmm5
    movsd   %xmm5, 40(%rsp)
    movsd   160(%rsp), %xmm5
    movsd   %xmm5, 48(%rsp)
    incq    %r9
    cmpq    %rdi, %r9
    jle     .Louter
.Ldone:
    addq    $400, %rsp
    popq    %rbp
    ret
    .size   spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
.Labs:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.L1e99:     .double 1e-99
.L1em36:    .double 1e-36
.Lone:      .double 1.0
.Lzero:     .double 0.0
.Lp85:      .double 0.85
.Lp75:      .double 0.75
.Lp25:      .double 0.25
.Lp5:       .double 0.5
.Lp1:       .double 0.1
.Lp6:       .double 0.6
.Lp3:       .double 0.3
.L1312:     .double 1.0833333333333333     /* 13/12 */
.L236:      .double 0.3333333333333333     /* 2/6   */
.Lm76:      .double -1.1666666666666667    /* -7/6  */
.L116:      .double 1.8333333333333333     /* 11/6  */
.Lm16:      .double -0.16666666666666666   /* -1/6  */
.Lp56:      .double 0.8333333333333333     /* 5/6   */
