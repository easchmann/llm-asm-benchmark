/* spark_faceflux x86-64 implementation (GNU as, AT&T syntax).
   Internal convention:
     flattening   (rdi=q, rsi=i)                       -> xmm0
     reconstruct  (rdi=q, rsi=i, xmm0=f, xmm1=smalldens,
                   xmm2=smallpres, rdx=qm, rcx=qp)
     riemann      (rdi=L, rsi=R, edx=hll, xmm0=tiny, rcx=F)
*/
    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* ---------------- flattening(q, i) ---------------- */
flattening:
    mov    %rsi, %rax
    sub    $1, %rax                    /* ii = i-1 */
    lea    2(%rsi), %rcx               /* end (exclusive) */
    movsd  LCone(%rip), %xmm6          /* m = 1.0 */
.Lflat_loop:
    cmp    %rcx, %rax
    jge    .Lflat_done
    imul   $56, %rax, %rdx             /* B = q + 56*ii + 224 */
    add    %rdi, %rdx
    add    $224, %rdx
    movsd  88(%rdx), %xmm0             /* Q(ii+1,PRES) */
    subsd  -24(%rdx), %xmm0            /* dp */
    movapd %xmm0, %xmm5
    andpd  LCabs(%rip), %xmm5          /* ad */
    movapd %xmm5, %xmm4                /* save ad */
    movsd  144(%rdx), %xmm1            /* Q(ii+2,PRES) */
    subsd  -80(%rdx), %xmm1            /* dp2 */
    andpd  LCabs(%rip), %xmm1          /* ad2 */
    movsd  LC1e99(%rip), %xmm2
    maxsd  %xmm2, %xmm1                /* ad2 > 1e-99 ? ad2 : 1e-99 */
    divsd  %xmm1, %xmm5                /* beta */
    movsd  LC085(%rip), %xmm2
    subsd  %xmm5, %xmm2                /* 0.85 - beta */
    divsd  LC085m075(%rip), %xmm2      /* / (0.85 - 0.75) */
    movsd  LCone(%rip), %xmm3
    minsd  %xmm3, %xmm2                /* f = min(f,1) */
    pxor   %xmm3, %xmm3
    maxsd  %xmm3, %xmm2                /* f = max(f,0) */
    movapd %xmm2, %xmm0                /* f */
    movsd  40(%rdx), %xmm1             /* GAMC */
    mulsd  32(%rdx), %xmm1             /* *PRES */
    divsd  %xmm1, %xmm4                /* z */
    movsd  64(%rdx), %xmm1             /* Q(ii+1,VELX) */
    movsd  -48(%rdx), %xmm2            /* Q(ii-1,VELX) */
    comisd %xmm2, %xmm1
    jp     .Lflat_else
    jae    .Lflat_else
    movsd  LC075(%rip), %xmm2
    subsd  %xmm4, %xmm2                /* 0.75 - z */
    divsd  LC050(%rip), %xmm2          /* fz */
    movsd  LCone(%rip), %xmm3
    minsd  %xmm3, %xmm2                /* fz = min(fz,1) */
    maxsd  %xmm2, %xmm0                /* f = max(f,fz) */
    jmp    .Lflat_end
.Lflat_else:
    movsd  LCone(%rip), %xmm0          /* f = 1.0 */
.Lflat_end:
    minsd  %xmm0, %xmm6                /* m = min(m,f) */
    add    $1, %rax
    jmp    .Lflat_loop
.Lflat_done:
    movapd %xmm6, %xmm0
    ret

/* ---------------- reconstruct(q, i, f, smalldens, smallpres, qm, qp) ---------------- */
reconstruct:
    sub    $80, %rsp
    movsd  %xmm0, (%rsp)               /* f */
    movsd  %xmm1, 8(%rsp)              /* smalldens */
    movsd  %xmm2, 16(%rsp)             /* smallpres */
    imul   $56, %rsi, %rax
    add    %rdi, %rax
    add    $224, %rax                  /* rax = &Q(i,0) */
    xor    %r9d, %r9d                  /* v */
.Lrec_loop:
    /* b1 */
    movsd  -112(%rax), %xmm0           /* s0 */
    movsd  -56(%rax), %xmm1
    addsd  %xmm1, %xmm1                /* 2*s1 */
    subsd  %xmm1, %xmm0
    addsd  (%rax), %xmm0               /* t */
    movsd  -112(%rax), %xmm1           /* s0 */
    movsd  -56(%rax), %xmm2
    mulsd  LC4(%rip), %xmm2            /* 4*s1 */
    subsd  %xmm2, %xmm1
    movsd  (%rax), %xmm2
    mulsd  LC3(%rip), %xmm2            /* 3*s2 */
    addsd  %xmm2, %xmm1                /* u */
    movsd  %xmm0, %xmm2
    mulsd  %xmm0, %xmm2
    mulsd  LC13_12(%rip), %xmm2
    movsd  %xmm1, %xmm3
    mulsd  %xmm1, %xmm3
    mulsd  LC025(%rip), %xmm3
    addsd  %xmm3, %xmm2                /* b1 */
    movsd  %xmm2, 24(%rsp)
    /* b2 */
    movsd  -56(%rax), %xmm0            /* s1 */
    movsd  (%rax), %xmm1
    addsd  %xmm1, %xmm1                /* 2*s2 */
    subsd  %xmm1, %xmm0
    addsd  56(%rax), %xmm0             /* t */
    movsd  -56(%rax), %xmm1            /* s1 */
    subsd  56(%rax), %xmm1             /* u = s1 - s3 */
    movsd  %xmm0, %xmm2
    mulsd  %xmm0, %xmm2
    mulsd  LC13_12(%rip), %xmm2
    movsd  %xmm1, %xmm3
    mulsd  %xmm1, %xmm3
    mulsd  LC025(%rip), %xmm3
    addsd  %xmm3, %xmm2                /* b2 */
    movsd  %xmm2, 32(%rsp)
    /* b3 */
    movsd  (%rax), %xmm0               /* s2 */
    movsd  56(%rax), %xmm1
    addsd  %xmm1, %xmm1                /* 2*s3 */
    subsd  %xmm1, %xmm0
    addsd  112(%rax), %xmm0            /* t */
    movsd  (%rax), %xmm1
    mulsd  LC3(%rip), %xmm1            /* 3*s2 */
    movsd  56(%rax), %xmm2
    mulsd  LC4(%rip), %xmm2            /* 4*s3 */
    subsd  %xmm2, %xmm1
    addsd  112(%rax), %xmm1            /* u */
    movsd  %xmm0, %xmm2
    mulsd  %xmm0, %xmm2
    mulsd  LC13_12(%rip), %xmm2
    movsd  %xmm1, %xmm3
    mulsd  %xmm1, %xmm3
    mulsd  LC025(%rip), %xmm3
    addsd  %xmm3, %xmm2                /* b3 */
    movsd  %xmm2, 40(%rsp)
    /* tau and WENO weights */
    movsd  24(%rsp), %xmm0
    subsd  40(%rsp), %xmm0
    andpd  LCabs(%rip), %xmm0
    movsd  %xmm0, 48(%rsp)             /* tau */
    movsd  24(%rsp), %xmm1
    addsd  LCeps36(%rip), %xmm1
    divsd  %xmm1, %xmm0
    addsd  LCone(%rip), %xmm0
    movsd  %xmm0, 24(%rsp)             /* b1' */
    movsd  48(%rsp), %xmm0
    movsd  32(%rsp), %xmm1
    addsd  LCeps36(%rip), %xmm1
    divsd  %xmm1, %xmm0
    addsd  LCone(%rip), %xmm0
    movsd  %xmm0, 32(%rsp)             /* b2' */
    movsd  48(%rsp), %xmm0
    movsd  40(%rsp), %xmm1
    addsd  LCeps36(%rip), %xmm1
    divsd  %xmm1, %xmm0
    addsd  LCone(%rip), %xmm0
    movsd  %xmm0, 40(%rsp)             /* b3' */
    /* up: inner1 =  2/6 s0 - 7/6 s1 + 11/6 s2 */
    movsd  -112(%rax), %xmm0
    mulsd  LC2_6(%rip), %xmm0
    movsd  -56(%rax), %xmm1
    mulsd  LC7_6(%rip), %xmm1
    subsd  %xmm1, %xmm0
    movsd  (%rax), %xmm1
    mulsd  LC11_6(%rip), %xmm1
    addsd  %xmm1, %xmm0                /* inner1 */
    /* inner2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
    movsd  -56(%rax), %xmm1
    mulsd  LCm1_6(%rip), %xmm1
    movsd  (%rax), %xmm2
    mulsd  LC5_6(%rip), %xmm2
    addsd  %xmm2, %xmm1
    movsd  56(%rax), %xmm2
    mulsd  LC2_6(%rip), %xmm2
    addsd  %xmm2, %xmm1                /* inner2 */
    /* inner3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
    movsd  (%rax), %xmm2
    mulsd  LC2_6(%rip), %xmm2
    movsd  56(%rax), %xmm3
    mulsd  LC5_6(%rip), %xmm3
    addsd  %xmm3, %xmm2
    movsd  112(%rax), %xmm3
    mulsd  LCm1_6(%rip), %xmm3
    addsd  %xmm3, %xmm2                /* inner3 */
    /* weights: a1=0.1 b1', a2=0.6 b2', a3=0.3 b3' */
    movsd  24(%rsp), %xmm4
    mulsd  LC01(%rip), %xmm4
    movsd  32(%rsp), %xmm5
    mulsd  LC06(%rip), %xmm5
    movsd  40(%rsp), %xmm6
    mulsd  LC03(%rip), %xmm6
    movsd  %xmm4, %xmm7
    addsd  %xmm5, %xmm7
    addsd  %xmm6, %xmm7
    movsd  LCone(%rip), %xmm3
    divsd  %xmm7, %xmm3                /* inv */
    mulsd  %xmm3, %xmm4
    mulsd  %xmm3, %xmm5
    mulsd  %xmm3, %xmm6
    mulsd  %xmm0, %xmm4
    mulsd  %xmm1, %xmm5
    mulsd  %xmm2, %xmm6
    addsd  %xmm5, %xmm4
    addsd  %xmm6, %xmm4
    /* up = f*up + (1-f)*s2 */
    movsd  (%rsp), %xmm5               /* f */
    movsd  %xmm5, %xmm0
    movsd  LCone(%rip), %xmm6
    subsd  %xmm5, %xmm6
    mulsd  %xmm4, %xmm0
    mulsd  (%rax), %xmm6
    addsd  %xmm6, %xmm0
    movsd  %xmm0, 56(%rsp)             /* up */
    /* um: inner4 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
    movsd  -112(%rax), %xmm0
    mulsd  LCm1_6(%rip), %xmm0
    movsd  -56(%rax), %xmm1
    mulsd  LC5_6(%rip), %xmm1
    addsd  %xmm1, %xmm0
    movsd  (%rax), %xmm1
    mulsd  LC2_6(%rip), %xmm1
    addsd  %xmm1, %xmm0                /* inner4 */
    /* inner5 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
    movsd  -56(%rax), %xmm1
    mulsd  LC2_6(%rip), %xmm1
    movsd  (%rax), %xmm2
    mulsd  LC5_6(%rip), %xmm2
    addsd  %xmm2, %xmm1
    movsd  56(%rax), %xmm2
    mulsd  LCm1_6(%rip), %xmm2
    addsd  %xmm2, %xmm1                /* inner5 */
    /* inner6 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
    movsd  (%rax), %xmm2
    mulsd  LC11_6(%rip), %xmm2
    movsd  56(%rax), %xmm3
    mulsd  LC7_6(%rip), %xmm3
    subsd  %xmm3, %xmm2
    movsd  112(%rax), %xmm3
    mulsd  LC2_6(%rip), %xmm3
    addsd  %xmm3, %xmm2                /* inner6 */
    /* weights: a1=0.3 b1', a2=0.6 b2', a3=0.1 b3' */
    movsd  24(%rsp), %xmm4
    mulsd  LC03(%rip), %xmm4
    movsd  32(%rsp), %xmm5
    mulsd  LC06(%rip), %xmm5
    movsd  40(%rsp), %xmm6
    mulsd  LC01(%rip), %xmm6
    movsd  %xmm4, %xmm7
    addsd  %xmm5, %xmm7
    addsd  %xmm6, %xmm7
    movsd  LCone(%rip), %xmm3
    divsd  %xmm7, %xmm3                /* inv */
    mulsd  %xmm3, %xmm4
    mulsd  %xmm3, %xmm5
    mulsd  %xmm3, %xmm6
    mulsd  %xmm0, %xmm4
    mulsd  %xmm1, %xmm5
    mulsd  %xmm2, %xmm6
    addsd  %xmm5, %xmm4
    addsd  %xmm6, %xmm4
    /* um = f*um + (1-f)*s2 */
    movsd  (%rsp), %xmm5               /* f */
    movsd  %xmm5, %xmm0
    movsd  LCone(%rip), %xmm6
    subsd  %xmm5, %xmm6
    mulsd  %xmm4, %xmm0
    mulsd  (%rax), %xmm6
    addsd  %xmm6, %xmm0
    movsd  %xmm0, %xmm4                /* um */
    /* if ((up - s2) * (s2 - um) <= 0) up = um = s2 */
    movsd  56(%rsp), %xmm0             /* up */
    movsd  (%rax), %xmm1               /* s2 */
    subsd  %xmm1, %xmm0                /* up - s2 */
    movsd  %xmm1, %xmm2
    subsd  %xmm4, %xmm2                /* s2 - um */
    mulsd  %xmm2, %xmm0
    pxor   %xmm3, %xmm3
    comisd %xmm3, %xmm0
    jp     .Lrec_store
    jbe    .Lrec_clamp
    jmp    .Lrec_store
.Lrec_clamp:
    movsd  %xmm1, (%rcx)
    movsd  %xmm1, (%rdx)
    jmp    .Lrec_next
.Lrec_store:
    movsd  56(%rsp), %xmm0
    movsd  %xmm0, (%rcx)
    movsd  %xmm4, (%rdx)
.Lrec_next:
    add    $8, %rax
    add    $8, %rcx
    add    $8, %rdx
    add    $1, %r9
    cmp    $7, %r9
    jl     .Lrec_loop
    /* enforce floors on DENS/PRES of qp and qm */
    movsd  -56(%rcx), %xmm0
    maxsd  8(%rsp), %xmm0
    movsd  %xmm0, -56(%rcx)
    movsd  -24(%rcx), %xmm0
    maxsd  16(%rsp), %xmm0
    movsd  %xmm0, -24(%rcx)
    movsd  -56(%rdx), %xmm0
    maxsd  8(%rsp), %xmm0
    movsd  %xmm0, -56(%rdx)
    movsd  -24(%rdx), %xmm0
    maxsd  16(%rsp), %xmm0
    movsd  %xmm0, -24(%rdx)
    add    $80, %rsp
    ret

/* ---------------- riemann(L, R, hll, tiny, F) ---------------- */
riemann:
    sub    $176, %rsp                  /* tiny:0, UL:16-55, UR:56-95, FR:96-135, US:136-175 */
    movsd  %xmm0, (%rsp)               /* tiny */
    movl   %edx, %r11d                 /* hll */
    movsd  (%rdi), %xmm1               /* rL */
    movsd  32(%rdi), %xmm2             /* pL */
    movsd  (%rsi), %xmm3               /* rR */
    movsd  32(%rsi), %xmm4             /* pR */
    /* low-limit checks */
    movsd  (%rsp), %xmm7
    comisd %xmm7, %xmm1
    jae    .Lr_ck2
    movapd %xmm1, %xmm0
    andpd  LCabs(%rip), %xmm0
    pxor   %xmm7, %xmm7
    comisd %xmm7, %xmm0
    ja     .Lr_zero
.Lr_ck2:
    movsd  (%rsp), %xmm7
    comisd %xmm7, %xmm3
    jae    .Lr_ck3
    movapd %xmm3, %xmm0
    andpd  LCabs(%rip), %xmm0
    pxor   %xmm7, %xmm7
    comisd %xmm7, %xmm0
    ja     .Lr_zero
.Lr_ck3:
    movsd  (%rsp), %xmm7
    comisd %xmm7, %xmm2
    jae    .Lr_ck4
    movapd %xmm2, %xmm0
    andpd  LCabs(%rip), %xmm0
    pxor   %xmm7, %xmm7
    comisd %xmm7, %xmm0
    ja     .Lr_zero
.Lr_ck4:
    movsd  (%rsp), %xmm7
    comisd %xmm7, %xmm4
    jae    .Lr_sshl
    movapd %xmm4, %xmm0
    andpd  LCabs(%rip), %xmm0
    pxor   %xmm7, %xmm7
    comisd %xmm7, %xmm0
    ja     .Lr_zero
.Lr_sshl:
    /* wave speeds */
    movsd  40(%rdi), %xmm0
    mulsd  32(%rdi), %xmm0
    divsd  (%rdi), %xmm0
    sqrtsd %xmm0, %xmm0                /* cL */
    movsd  40(%rsi), %xmm1
    mulsd  32(%rsi), %xmm1
    divsd  (%rsi), %xmm1
    sqrtsd %xmm1, %xmm1                /* cR */
    movsd  8(%rdi), %xmm2              /* uL */
    movsd  8(%rsi), %xmm3              /* uR */
    movsd  %xmm2, %xmm4
    subsd  %xmm0, %xmm4                /* uL - cL */
    movsd  %xmm3, %xmm5
    subsd  %xmm1, %xmm5                /* uR - cR */
    minsd  %xmm5, %xmm4                /* SL */
    movsd  %xmm4, %xmm6
    movsd  %xmm2, %xmm4
    addsd  %xmm0, %xmm4                /* uL + cL */
    movsd  %xmm3, %xmm5
    addsd  %xmm1, %xmm5                /* uR + cR */
    maxsd  %xmm5, %xmm4                /* SR */
    movsd  %xmm4, %xmm7
    /* UL (rsp+16), UR (rsp+56) */
    movsd  8(%rdi), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rdi), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rdi), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0                /* u2L */
    movsd  (%rdi), %xmm1
    movsd  %xmm1, 16(%rsp)             /* UL0 */
    mulsd  8(%rdi), %xmm1
    movsd  %xmm1, 24(%rsp)             /* UL1 */
    movsd  (%rdi), %xmm1
    mulsd  16(%rdi), %xmm1
    movsd  %xmm1, 32(%rsp)             /* UL2 */
    movsd  (%rdi), %xmm1
    mulsd  24(%rdi), %xmm1
    movsd  %xmm1, 40(%rsp)             /* UL3 */
    movsd  (%rdi), %xmm1
    mulsd  LChalf(%rip), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  48(%rdi), %xmm1
    movsd  %xmm1, 48(%rsp)             /* UL4 */
    movsd  8(%rsi), %xmm0
    mulsd  %xmm0, %xmm0
    movsd  16(%rsi), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    movsd  24(%rsi), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0                /* u2R */
    movsd  (%rsi), %xmm1
    movsd  %xmm1, 56(%rsp)             /* UR0 */
    mulsd  8(%rsi), %xmm1
    movsd  %xmm1, 64(%rsp)             /* UR1 */
    movsd  (%rsi), %xmm1
    mulsd  16(%rsi), %xmm1
    movsd  %xmm1, 72(%rsp)             /* UR2 */
    movsd  (%rsi), %xmm1
    mulsd  24(%rsi), %xmm1
    movsd  %xmm1, 80(%rsp)             /* UR3 */
    movsd  (%rsi), %xmm1
    mulsd  LChalf(%rip), %xmm1
    mulsd  %xmm0, %xmm1
    addsd  48(%rsi), %xmm1
    movsd  %xmm1, 88(%rsp)             /* UR4 */
    /* FL (into F at rcx), FR (rsp+96) */
    movsd  (%rdi), %xmm0
    mulsd  8(%rdi), %xmm0              /* FL0 */
    movsd  %xmm0, (%rcx)               /* FL0 -> F[0] */
    movapd %xmm0, %xmm2
    mulsd  8(%rdi), %xmm0
    addsd  32(%rdi), %xmm0
    movsd  %xmm0, 8(%rcx)              /* FL1 */
    movsd  %xmm2, %xmm0
    mulsd  16(%rdi), %xmm0
    movsd  %xmm0, 16(%rcx)             /* FL2 */
    movsd  %xmm2, %xmm0
    mulsd  24(%rdi), %xmm0
    movsd  %xmm0, 24(%rcx)             /* FL3 */
    movsd  48(%rsp), %xmm0
    addsd  32(%rdi), %xmm0
    mulsd  8(%rdi), %xmm0
    movsd  %xmm0, 32(%rcx)             /* FL4 */
    movsd  (%rsi), %xmm0
    mulsd  8(%rsi), %xmm0              /* FR0 */
    movapd %xmm0, %xmm2
    mulsd  8(%rsi), %xmm0
    addsd  32(%rsi), %xmm0
    movsd  %xmm0, 104(%rsp)            /* FR1 */
    movsd  %xmm2, %xmm0
    mulsd  16(%rsi), %xmm0
    movsd  %xmm0, 112(%rsp)            /* FR2 */
    movsd  %xmm2, %xmm0
    mulsd  24(%rsi), %xmm0
    movsd  %xmm0, 120(%rsp)            /* FR3 */
    movsd  88(%rsp), %xmm0
    addsd  32(%rsi), %xmm0
    mulsd  8(%rsi), %xmm0
    movsd  %xmm0, 128(%rsp)            /* FR4 */
    movsd  %xmm2, 96(%rsp)             /* FR0 */
    /* select solver */
    test   %r11d, %r11d
    jne    .Lr_hll
    pxor   %xmm0, %xmm0
    comisd %xmm0, %xmm6                /* SL >= 0 -> FL */
    jae    .Lr_done
    /* qs */
    movsd  (%rsi), %xmm0
    mulsd  8(%rsi), %xmm0              /* rR*uR */
    movsd  %xmm7, %xmm1
    subsd  8(%rsi), %xmm1              /* SR - uR */
    mulsd  %xmm1, %xmm0                /* A */
    movsd  (%rdi), %xmm1
    mulsd  8(%rdi), %xmm1              /* rL*uL */
    movsd  %xmm6, %xmm2
    subsd  8(%rdi), %xmm2              /* SL - uL */
    mulsd  %xmm2, %xmm1                /* B */
    movsd  %xmm0, %xmm3
    subsd  %xmm1, %xmm3                /* A - B */
    addsd  32(%rdi), %xmm3
    subsd  32(%rsi), %xmm3             /* num */
    movsd  %xmm7, %xmm4
    subsd  8(%rsi), %xmm4
    mulsd  (%rsi), %xmm4               /* rR*(SR-uR) */
    movsd  %xmm6, %xmm5
    subsd  8(%rdi), %xmm5
    mulsd  (%rdi), %xmm5               /* rL*(SL-uL) */
    subsd  %xmm5, %xmm4                /* den */
    divsd  %xmm4, %xmm3
    movapd %xmm3, %xmm0                /* qs */
    pxor   %xmm5, %xmm5
    comisd %xmm5, %xmm0                /* qs >= 0 -> left star */
    jae    .Lr_hllc_left
    comisd %xmm5, %xmm7                /* SR >= 0 -> right star */
    jae    .Lr_hllc_right
    jmp    .Lr_frf                     /* else FR */
.Lr_hllc_left:
    mov    %rdi, %r8
    mov    %rcx, %rdx                  /* FF = FL = F */
    lea    16(%rsp), %rax              /* U = UL */
    movsd  %xmm6, %xmm4                /* S = SL */
    jmp    .Lr_case_body
.Lr_hllc_right:
    mov    %rsi, %r8
    lea    56(%rsp), %rax              /* U = UR */
    lea    96(%rsp), %rdx              /* FF = FR */
    movsd  %xmm7, %xmm4                /* S = SR */
.Lr_case_body:
    movsd  %xmm4, %xmm1
    subsd  8(%r8), %xmm1               /* n */
    movsd  %xmm4, %xmm2
    subsd  %xmm0, %xmm2                /* d = S - qs */
    movsd  (%r8), %xmm3
    mulsd  %xmm1, %xmm3                /* r*n */
    movsd  %xmm0, %xmm5
    subsd  8(%r8), %xmm5               /* qs - u */
    mulsd  %xmm5, %xmm3
    addsd  32(%r8), %xmm3              /* ps */
    movsd  (%rax), %xmm5
    mulsd  %xmm1, %xmm5
    divsd  %xmm2, %xmm5
    movsd  %xmm5, 136(%rsp)            /* US0 */
    mulsd  %xmm0, %xmm5
    movsd  %xmm5, 144(%rsp)            /* US1 */
    movsd  16(%rax), %xmm5
    mulsd  %xmm1, %xmm5
    divsd  %xmm2, %xmm5
    movsd  %xmm5, 152(%rsp)            /* US2 */
    movsd  24(%rax), %xmm5
    mulsd  %xmm1, %xmm5
    divsd  %xmm2, %xmm5
    movsd  %xmm5, 160(%rsp)            /* US3 */
    movsd  32(%rax), %xmm5
    mulsd  %xmm1, %xmm5
    divsd  %xmm2, %xmm5
    mulsd  %xmm0, %xmm3                /* ps*qs */
    movsd  32(%r8), %xmm6
    mulsd  8(%r8), %xmm6               /* p*u */
    subsd  %xmm6, %xmm3
    divsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm5
    movsd  %xmm5, 168(%rsp)            /* US4 */
    /* F[v] = FF[v] + S*(US[v] - U[v]) */
    movsd  136(%rsp), %xmm1
    movsd  (%rax), %xmm0
    subsd  %xmm0, %xmm1
    mulsd  %xmm4, %xmm1
    addsd  (%rdx), %xmm1
    movsd  %xmm1, (%rcx)
    movsd  144(%rsp), %xmm1
    movsd  8(%rax), %xmm0
    subsd  %xmm0, %xmm1
    mulsd  %xmm4, %xmm1
    addsd  8(%rdx), %xmm1
    movsd  %xmm1, 8(%rcx)
    movsd  152(%rsp), %xmm1
    movsd  16(%rax), %xmm0
    subsd  %xmm0, %xmm1
    mulsd  %xmm4, %xmm1
    addsd  16(%rdx), %xmm1
    movsd  %xmm1, 16(%rcx)
    movsd  160(%rsp), %xmm1
    movsd  24(%rax), %xmm0
    subsd  %xmm0, %xmm1
    mulsd  %xmm4, %xmm1
    addsd  24(%rdx), %xmm1
    movsd  %xmm1, 24(%rcx)
    movsd  168(%rsp), %xmm1
    movsd  32(%rax), %xmm0
    subsd  %xmm0, %xmm1
    mulsd  %xmm4, %xmm1
    addsd  32(%rdx), %xmm1
    movsd  %xmm1, 32(%rcx)
    jmp    .Lr_done
.Lr_hll:
    pxor   %xmm0, %xmm0
    comisd %xmm0, %xmm6                /* SL > 0 -> FL */
    ja     .Lr_done
    comisd %xmm0, %xmm7                /* SR < 0 -> FR */
    jp     .Lr_hll_avg
    jb     .Lr_frf
.Lr_hll_avg:
    movsd  %xmm7, %xmm1
    subsd  %xmm6, %xmm1                /* SR - SL */
    movsd  %xmm7, %xmm2
    mulsd  %xmm6, %xmm2                /* SR*SL */
    movsd  (%rcx), %xmm3
    mulsd  %xmm7, %xmm3
    movsd  96(%rsp), %xmm4
    mulsd  %xmm6, %xmm4
    subsd  %xmm4, %xmm3
    movsd  16(%rsp), %xmm0
    movsd  56(%rsp), %xmm5
    subsd  %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    addsd  %xmm5, %xmm3
    divsd  %xmm1, %xmm3
    movsd  %xmm3, (%rcx)
    movsd  8(%rcx), %xmm3
    mulsd  %xmm7, %xmm3
    movsd  104(%rsp), %xmm4
    mulsd  %xmm6, %xmm4
    subsd  %xmm4, %xmm3
    movsd  24(%rsp), %xmm0
    movsd  64(%rsp), %xmm5
    subsd  %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    addsd  %xmm5, %xmm3
    divsd  %xmm1, %xmm3
    movsd  %xmm3, 8(%rcx)
    movsd  16(%rcx), %xmm3
    mulsd  %xmm7, %xmm3
    movsd  112(%rsp), %xmm4
    mulsd  %xmm6, %xmm4
    subsd  %xmm4, %xmm3
    movsd  32(%rsp), %xmm0
    movsd  72(%rsp), %xmm5
    subsd  %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    addsd  %xmm5, %xmm3
    divsd  %xmm1, %xmm3
    movsd  %xmm3, 16(%rcx)
    movsd  24(%rcx), %xmm3
    mulsd  %xmm7, %xmm3
    movsd  120(%rsp), %xmm4
    mulsd  %xmm6, %xmm4
    subsd  %xmm4, %xmm3
    movsd  40(%rsp), %xmm0
    movsd  80(%rsp), %xmm5
    subsd  %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    addsd  %xmm5, %xmm3
    divsd  %xmm1, %xmm3
    movsd  %xmm3, 24(%rcx)
    movsd  32(%rcx), %xmm3
    mulsd  %xmm7, %xmm3
    movsd  128(%rsp), %xmm4
    mulsd  %xmm6, %xmm4
    subsd  %xmm4, %xmm3
    movsd  48(%rsp), %xmm0
    movsd  88(%rsp), %xmm5
    subsd  %xmm0, %xmm5
    mulsd  %xmm2, %xmm5
    addsd  %xmm5, %xmm3
    divsd  %xmm1, %xmm3
    movsd  %xmm3, 32(%rcx)
    jmp    .Lr_done
.Lr_frf:
    movupd 96(%rsp), %xmm0
    movupd %xmm0, (%rcx)
    movupd 112(%rsp), %xmm0
    movupd %xmm0, 16(%rcx)
    movsd  128(%rsp), %xmm0
    movsd  %xmm0, 32(%rcx)
.Lr_done:
    add    $176, %rsp
    ret
.Lr_zero:
    pxor   %xmm0, %xmm0
    movupd %xmm0, (%rcx)
    movupd %xmm0, 16(%rcx)
    movsd  %xmm0, 32(%rcx)
    add    $176, %rsp
    ret

/* ---------------- spark_faceflux ---------------- */
spark_faceflux:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $200, %rsp                  /* prevp:0-55, qp:56-111, qm:112-167,
                                          tiny:168, smalldens:176, smallpres:184, cvisc:192 */
    movsd  %xmm0, 168(%rsp)            /* tiny */
    movsd  %xmm1, 176(%rsp)            /* smalldens */
    movsd  %xmm2, 184(%rsp)            /* smallpres */
    movsd  %xmm3, 192(%rsp)            /* cvisc */
    mov    %rdi, %rbx                  /* n */
    mov    %rsi, %r12                  /* q */
    mov    %rdx, %r13                  /* shock */
    xor    %r14d, %r14d
    test   %rcx, %rcx
    setne  %r14b                       /* hybrid flag */
    mov    %r8, %r15                   /* flux */
    mov    $-1, %rbp                   /* c */
.Lmain_loop:
    mov    %r12, %rdi
    mov    %rbp, %rsi
    call   flattening                  /* xmm0 = f */
    mov    %r12, %rdi
    mov    %rbp, %rsi
    movsd  176(%rsp), %xmm1
    movsd  184(%rsp), %xmm2
    lea    112(%rsp), %rdx             /* qm */
    lea    56(%rsp), %rcx              /* qp */
    call   reconstruct
    cmp    $0, %rbp
    jl     .Lprevp                     /* skip face c = -1 */
    xor    %edx, %edx
    test   %r14d, %r14d
    jz     .Ldo_riemann
    mov    (%r13,%rbp,8), %rax         /* shock[c] */
    or     8(%r13,%rbp,8), %rax        /* shock[c+1] */
    setne  %dl
.Ldo_riemann:
    mov    %rsp, %rdi                  /* prevp */
    lea    112(%rsp), %rsi             /* qm */
    movsd  168(%rsp), %xmm0            /* tiny */
    imul   $40, %rbp, %rax
    lea    (%r15,%rax), %rcx           /* F = flux + 5*c */
    call   riemann
    imul   $56, %rbp, %rax
    lea    168(%r12,%rax), %r8         /* a = &Q(c-1,0) */
    lea    224(%r12,%rax), %r9         /* b = &Q(c,0) */
    imul   $40, %rbp, %rax
    lea    (%r15,%rax), %r10           /* F = flux + 5*c */
    /* avisc = cvisc * max(-(b.vx - a.vx), 0) */
    movsd  192(%rsp), %xmm1            /* cvisc */
    movsd  8(%r8), %xmm0
    subsd  8(%r9), %xmm0               /* d */
    pxor   %xmm2, %xmm2
    maxsd  %xmm2, %xmm0
    mulsd  %xmm1, %xmm0                /* avisc */
    /* ea = a.rho*0.5*(au2) + a.rhoe */
    movsd  (%r8), %xmm3
    mulsd  LChalf(%rip), %xmm3
    movsd  8(%r8), %xmm5
    mulsd  %xmm5, %xmm5
    movsd  16(%r8), %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movsd  24(%r8), %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    mulsd  %xmm5, %xmm3
    addsd  48(%r8), %xmm3              /* ea */
    /* eb */
    movsd  (%r9), %xmm4
    mulsd  LChalf(%rip), %xmm4
    movsd  8(%r9), %xmm5
    mulsd  %xmm5, %xmm5
    movsd  16(%r9), %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    movsd  24(%r9), %xmm6
    mulsd  %xmm6, %xmm6
    addsd  %xmm6, %xmm5
    mulsd  %xmm5, %xmm4
    addsd  48(%r9), %xmm4              /* eb */
    /* momentum/energy corrections with artificial viscosity */
    movsd  (%r8), %xmm5
    subsd  (%r9), %xmm5
    mulsd  %xmm0, %xmm5
    addsd  (%r10), %xmm5
    movsd  %xmm5, (%r10)
    movsd  (%r8), %xmm5
    mulsd  8(%r8), %xmm5
    movsd  (%r9), %xmm6
    mulsd  8(%r9), %xmm6
    subsd  %xmm6, %xmm5
    mulsd  %xmm0, %xmm5
    addsd  8(%r10), %xmm5
    movsd  %xmm5, 8(%r10)
    movsd  (%r8), %xmm5
    mulsd  16(%r8), %xmm5
    movsd  (%r9), %xmm6
    mulsd  16(%r9), %xmm6
    subsd  %xmm6, %xmm5
    mulsd  %xmm0, %xmm5
    addsd  16(%r10), %xmm5
    movsd  %xmm5, 16(%r10)
    movsd  (%r8), %xmm5
    mulsd  24(%r8), %xmm5
    movsd  (%r9), %xmm6
    mulsd  24(%r9), %xmm6
    subsd  %xmm6, %xmm5
    mulsd  %xmm0, %xmm5
    addsd  24(%r10), %xmm5
    movsd  %xmm5, 24(%r10)
    movsd  %xmm3, %xmm5
    subsd  %xmm4, %xmm5
    mulsd  %xmm0, %xmm5
    addsd  32(%r10), %xmm5
    movsd  %xmm5, 32(%r10)
.Lprevp:
    /* prevp = qp */
    movupd 56(%rsp), %xmm0
    movupd %xmm0, (%rsp)
    movupd 72(%rsp), %xmm0
    movupd %xmm0, 16(%rsp)
    movupd 88(%rsp), %xmm0
    movupd %xmm0, 32(%rsp)
    movsd  104(%rsp), %xmm0
    movsd  %xmm0, 48(%rsp)
    add    $1, %rbp
    cmp    %rbx, %rbp
    jle    .Lmain_loop
    add    $200, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .section .rodata
    .align 16
LCabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
LCone:
    .double 1.0
LChalf:
    .double 0.5
LC4:
    .double 4.0
LC3:
    .double 3.0
LC085:
    .double 0.84999999999999998       /* 0.85 */
LC085m075:
    .double 0.09999999999999998       /* (0.85 - 0.75) exactly */
LC075:
    .double 0.75
LC050:
    .double 0.50
LC1e99:
    .double 1e-99
LC13_12:
    .double 1.0833333333333333        /* 13/12 */
LC025:
    .double 0.25
LCeps36:
    .double 1e-36
LC2_6:
    .double 0.33333333333333331       /* 2/6 */
LC7_6:
    .double 1.1666666666666667        /* 7/6 */
LC11_6:
    .double 1.8333333333333333        /* 11/6 */
LCm1_6:
    .double -0.16666666666666666      /* -1/6 */
LC5_6:
    .double 0.83333333333333337       /* 5/6 */
LC01:
    .double 0.10000000000000001       /* 0.1 */
LC06:
    .double 0.59999999999999998       /* 0.6 */
LC03:
    .double 0.29999999999999999       /* 0.3 */
