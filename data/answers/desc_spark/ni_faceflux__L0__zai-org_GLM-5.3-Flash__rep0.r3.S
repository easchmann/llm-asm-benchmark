/* ni_faceflux - Godunov face flux with WENO5 reconstruction,
   flattening, HLLC/HLL Riemann solver and artificial viscosity. */

    .text
    .globl  ni_faceflux
    .type   ni_faceflux, @function

/* ------------------------------------------------------------------ */
/*  ni_faceflux(long n, const double *q, const long *shock, long hybrid,
                double tiny, double smalldens, double smallpres,
                double cvisc, double *flux)                            */
/* rdi=n  rsi=q  rdx=shock  rcx=hybrid  xmm0=tiny  xmm1=smalldens
   xmm2=smallpres  xmm3=cvisc  r8=flux                                  */
/* ------------------------------------------------------------------ */

/* main frame (rsp+off, 312 bytes):
   0    : prevp[7]
   56   : qm[7]
   112  : qp[7]
   168  : tiny
   176  : smalldens
   184  : smallpres
   192  : cvisc
   200  : tmpa[5]
   240  : tmpb[5]
   280  : nu                                                            */

ni_faceflux:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $312, %rsp

    movq    %rdi, %rbx              /* n */
    movq    %rsi, %r12              /* q */
    movq    %rdx, %r13              /* shock */
    movq    %rcx, %r14              /* hybrid */
    movq    %r8,  %r15              /* flux */
    movsd   %xmm0, 168(%rsp)        /* tiny */
    movsd   %xmm1, 176(%rsp)        /* smalldens */
    movsd   %xmm2, 184(%rsp)        /* smallpres */
    movsd   %xmm3, 192(%rsp)        /* cvisc */

    movq    $-1, %rbp               /* c = -1 */
.Lloop:
    /* ---------------------------------------------------------- */
    /* reconstruct(q, c, flattening(q,c), smalldens, smallpres,   */
    /*             qm, qp)                                        */
    /* ---------------------------------------------------------- */
    movq    %r12, %rdi
    movq    %rbp, %rsi
    call    .Lflat                  /* xmm0 = flattening */
    movq    %r12, %rdi
    movq    %rbp, %rsi
    movsd   176(%rsp), %xmm1
    movsd   184(%rsp), %xmm2
    leaq    56(%rsp), %rdx          /* qm */
    leaq    112(%rsp), %rcx         /* qp */
    call    .Lrecon

    cmpq    $0, %rbp
    jl      .Lprev                  /* c < 0 : no face */

    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq    (%r13,%rbp,8), %rax     /* shock[c] */
    orq     8(%r13,%rbp,8), %rax    /* shock[c+1] */
    andq    %r14, %rax
    movl    %eax, %edx

    movq    %rsp, %rdi              /* prevp (left state) */
    leaq    56(%rsp), %rsi          /* qm (right state) */
    movsd   168(%rsp), %xmm0        /* tiny */
    imulq   $40, %rbp, %rax
    addq    %r15, %rax              /* F = flux + 5*c */
    movq    %rax, %rcx
    call    .Lriemann

    /* ---------------------------------------------------------- */
    /* artificial viscosity                                       */
    /* ---------------------------------------------------------- */
    movsd   192(%rsp), %xmm0        /* cvisc */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .Lvisc                  /* cvisc != 0 */
    jmp     .Lprev
.Lvisc:
    imulq   $56, %rbp, %rdi
    addq    %r12, %rdi
    addq    $112, %rdi              /* a = &Q(c-1,0) */
    movsd   8(%rdi), %xmm1          /* a[VELX] */
    subsd   64(%rdi), %xmm1         /* - b[VELX] */
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm1            /* max(d, 0) */
    mulsd   %xmm0, %xmm1            /* nu */
    movsd   %xmm1, 280(%rsp)

    leaq    200(%rsp), %rsi
    call    .Lcons                  /* cons(a, tmpa) */
    addq    $56, %rdi               /* b = &Q(c,0) */
    leaq    240(%rsp), %rsi
    call    .Lcons                  /* cons(b, tmpb) */

    imulq   $40, %rbp, %rax
    addq    %r15, %rax              /* F */
    movsd   280(%rsp), %xmm1        /* nu */
    movsd   200(%rsp), %xmm2
    subsd   240(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rax), %xmm2
    movsd   %xmm2, (%rax)
    movsd   208(%rsp), %xmm2
    subsd   248(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   8(%rax), %xmm2
    movsd   %xmm2, 8(%rax)
    movsd   216(%rsp), %xmm2
    subsd   256(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   16(%rax), %xmm2
    movsd   %xmm2, 16(%rax)
    movsd   224(%rsp), %xmm2
    subsd   264(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   24(%rax), %xmm2
    movsd   %xmm2, 24(%rax)
    movsd   232(%rsp), %xmm2
    subsd   272(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   32(%rax), %xmm2
    movsd   %xmm2, 32(%rax)

.Lprev:
    /* prevp = qp (7 doubles) */
    movq    112(%rsp), %rax
    movq    %rax, (%rsp)
    movq    120(%rsp), %rax
    movq    %rax, 8(%rsp)
    movq    128(%rsp), %rax
    movq    %rax, 16(%rsp)
    movq    136(%rsp), %rax
    movq    %rax, 24(%rsp)
    movq    144(%rsp), %rax
    movq    %rax, 32(%rsp)
    movq    152(%rsp), %rax
    movq    %rax, 40(%rsp)
    movq    160(%rsp), %rax
    movq    %rax, 48(%rsp)

    incq    %rbp
    cmpq    %rbx, %rbp
    jle     .Lloop

    addq    $312, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ------------------------------------------------------------------ */
/* flattening(q, i) -> xmm0 ;  rdi = q, rsi = i                        */
/* B = &Q(i,0) = q + 56*(i+3)                                          */
/* ------------------------------------------------------------------ */
.Lflat:
    imulq   $56, %rsi, %rax
    addq    %rdi, %rax
    addq    $168, %rax              /* B = &Q(i,0) */
    movsd   88(%rax), %xmm5         /* Q(i+1,PRES) */
    subsd   -24(%rax), %xmm5        /* - Q(i-1,PRES) */
    andpd   .LabsMask(%rip), %xmm5  /* |dp| */
    movapd  %xmm5, %xmm1
    movsd   144(%rax), %xmm6        /* Q(i+2,PRES) */
    subsd   -80(%rax), %xmm6        /* - Q(i-2,PRES) */
    andpd   .LabsMask(%rip), %xmm6  /* |dp2| */
    maxsd   .Lc99(%rip), %xmm6
    divsd   %xmm6, %xmm1            /* b */
    movsd   .Lc85(%rip), %xmm3
    subsd   %xmm1, %xmm3            /* 0.85 - b */
    divsd   .Lc10(%rip), %xmm3
    minsd   .Lcone(%rip), %xmm3
    maxsd   .Lczero(%rip), %xmm3    /* a */
    movsd   40(%rax), %xmm4         /* gamma */
    mulsd   32(%rax), %xmm4         /* * pres */
    divsd   %xmm4, %xmm5            /* z */
    movsd   .Lcone(%rip), %xmm0     /* f = 1.0 */
    movsd   64(%rax), %xmm7         /* Q(i+1,VELX) */
    comisd  8(%rax), %xmm7          /* vs Q(i,VELX) */
    jae     .Lflatfin
    movsd   .Lc75(%rip), %xmm6
    subsd   %xmm5, %xmm6            /* 0.75 - z */
    divsd   .Lc50(%rip), %xmm6
    minsd   .Lcone(%rip), %xmm6     /* fz */
    maxsd   %xmm6, %xmm3            /* f = max(a, fz) */
    movapd  %xmm3, %xmm0
.Lflatfin:
    minsd   .Lcone(%rip), %xmm0
    ret

/* ------------------------------------------------------------------ */
/* reconstruct(q, i, f, smalldens, smallpres, qm, qp)                  */
/* rdi=q rsi=i  xmm0=f  xmm1=smalldens  xmm2=smallpres                 */
/* rdx=qm  rcx=qp ; leaf, uses rax r8 r9, xmm0-15                      */
/* xmm14=f  xmm15=1-f  xmm3=s2   p -> &Q(i-2,0) = q + 56*(i+1)         */
/* ------------------------------------------------------------------ */
.Lrecon:
    pushq   %rbp
    movq    %rsp, %rbp
    movsd   %xmm1, -8(%rbp)         /* smalldens */
    movsd   %xmm2, -16(%rbp)        /* smallpres */
    imulq   $56, %rsi, %rax
    addq    %rdi, %rax
    addq    $56, %rax               /* p = &Q(i-2,0) */
    movq    %rax, %r8
    movapd  %xmm0, %xmm14           /* f */
    movsd   .Lcone(%rip), %xmm15
    subsd   %xmm14, %xmm15          /* 1-f */
    movq    $7, %r9
.Lrecon_loop:
    movsd   (%r8), %xmm1            /* s0 */
    movsd   56(%r8), %xmm2          /* s1 */
    movsd   112(%r8), %xmm3         /* s2 */
    movsd   168(%r8), %xmm4         /* s3 */
    movsd   224(%r8), %xmm5         /* s4 */

    /* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm1, %xmm6
    addsd   %xmm1, %xmm6
    movapd  %xmm2, %xmm12
    mulsd   .Lc7(%rip), %xmm12
    subsd   %xmm12, %xmm6
    movapd  %xmm3, %xmm12
    mulsd   .Lc11(%rip), %xmm12
    addsd   %xmm12, %xmm6
    divsd   .Lc6(%rip), %xmm6       /* cp1 */

    /* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
    movapd  %xmm3, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    subsd   %xmm2, %xmm7
    movapd  %xmm4, %xmm12
    addsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm7
    divsd   .Lc6(%rip), %xmm7       /* cp2 */

    /* cp3 = (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm3, %xmm8
    addsd   %xmm3, %xmm8
    movapd  %xmm4, %xmm12
    mulsd   .Lc5(%rip), %xmm12
    addsd   %xmm12, %xmm8
    subsd   %xmm5, %xmm8
    divsd   .Lc6(%rip), %xmm8       /* cp3 */

    /* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
    movapd  %xmm2, %xmm9
    mulsd   .Lc5(%rip), %xmm9
    subsd   %xmm1, %xmm9
    movapd  %xmm3, %xmm12
    addsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm9
    divsd   .Lc6(%rip), %xmm9       /* cm1 */

    /* cm2 = (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm2, %xmm10
    addsd   %xmm2, %xmm10
    movapd  %xmm3, %xmm12
    mulsd   .Lc5(%rip), %xmm12
    addsd   %xmm12, %xmm10
    subsd   %xmm4, %xmm10
    divsd   .Lc6(%rip), %xmm10      /* cm2 */

    /* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm3, %xmm11
    mulsd   .Lc11(%rip), %xmm11
    movapd  %xmm4, %xmm12
    mulsd   .Lc7(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movapd  %xmm5, %xmm12
    addsd   %xmm5, %xmm12
    addsd   %xmm12, %xmm11
    divsd   .Lc6(%rip), %xmm11      /* cm3 */

    /* b1 : t = s0-2s1+s2, u = s0-4s1+3s2 */
    movapd  %xmm2, %xmm12
    addsd   %xmm2, %xmm12
    movapd  %xmm1, %xmm0
    subsd   %xmm12, %xmm0
    addsd   %xmm3, %xmm0            /* t */
    movapd  %xmm2, %xmm13
    mulsd   .Lc4(%rip), %xmm13
    movapd  %xmm1, %xmm12
    subsd   %xmm13, %xmm12
    movapd  %xmm3, %xmm13
    mulsd   .Lc3(%rip), %xmm13
    addsd   %xmm13, %xmm12          /* u */
    mulsd   %xmm0, %xmm0
    mulsd   .Lc13_12(%rip), %xmm0
    mulsd   %xmm12, %xmm12
    mulsd   .Lc025(%rip), %xmm12
    addsd   %xmm12, %xmm0           /* b1 */

    /* b2 : t = s1-2s2+s3, u = s1-s3 */
    movapd  %xmm3, %xmm12
    addsd   %xmm3, %xmm12           /* 2*s2 */
    movapd  %xmm2, %xmm13
    subsd   %xmm12, %xmm13          /* s1 - 2*s2 */
    addsd   %xmm4, %xmm13           /* + s3 -> t */
    mulsd   %xmm13, %xmm13
    mulsd   .Lc13_12(%rip), %xmm13
    movapd  %xmm2, %xmm12
    subsd   %xmm4, %xmm12           /* s1 - s3 */
    mulsd   %xmm12, %xmm12
    mulsd   .Lc025(%rip), %xmm12
    addsd   %xmm12, %xmm13          /* b2 */

    /* b3 : t = s2-2s3+s4, u = 3s2-4s3+s4 */
    movapd  %xmm4, %xmm12
    addsd   %xmm4, %xmm12
    movapd  %xmm3, %xmm1
    subsd   %xmm12, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lc13_12(%rip), %xmm1
    movapd  %xmm3, %xmm12
    mulsd   .Lc3(%rip), %xmm12
    movapd  %xmm4, %xmm2
    mulsd   .Lc4(%rip), %xmm2
    subsd   %xmm2, %xmm12
    addsd   %xmm5, %xmm12
    mulsd   %xmm12, %xmm12
    mulsd   .Lc025(%rip), %xmm12
    addsd   %xmm12, %xmm1           /* b3 */

    /* tau = |b1-b3| ;  b_k = 1 + tau/(b_k + 1e-36) */
    movapd  %xmm0, %xmm12
    subsd   %xmm1, %xmm12
    andpd   .LabsMask(%rip), %xmm12 /* tau */
    movapd  %xmm12, %xmm2           /* tau copy 1 */
    movapd  %xmm12, %xmm4           /* tau copy 2 */
    addsd   .Lc1e36(%rip), %xmm0
    divsd   %xmm0, %xmm2
    addsd   .Lcone(%rip), %xmm2     /* b1' */
    addsd   .Lc1e36(%rip), %xmm13
    divsd   %xmm13, %xmm4
    addsd   .Lcone(%rip), %xmm4     /* b2' */
    addsd   .Lc1e36(%rip), %xmm1
    divsd   %xmm1, %xmm12
    addsd   .Lcone(%rip), %xmm12    /* b3' */

    /* up = (0.1b1*cp1 + 0.6b2*cp2 + 0.3b3*cp3)/sum */
    movapd  %xmm2, %xmm0
    mulsd   .Lc01(%rip), %xmm0
    movapd  %xmm4, %xmm1
    mulsd   .Lc06(%rip), %xmm1
    movapd  %xmm12, %xmm5
    mulsd   .Lc03(%rip), %xmm5
    movapd  %xmm0, %xmm13
    addsd   %xmm1, %xmm13
    addsd   %xmm5, %xmm13           /* sum */
    divsd   %xmm13, %xmm0
    mulsd   %xmm6, %xmm0
    divsd   %xmm13, %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    divsd   %xmm13, %xmm5
    mulsd   %xmm8, %xmm5
    addsd   %xmm5, %xmm0            /* up */

    /* um = (0.3b1*cm1 + 0.6b2*cm2 + 0.1b3*cm3)/sum */
    movapd  %xmm2, %xmm1
    mulsd   .Lc03(%rip), %xmm1
    movapd  %xmm4, %xmm5
    mulsd   .Lc06(%rip), %xmm5
    mulsd   .Lc01(%rip), %xmm12
    movapd  %xmm1, %xmm13
    addsd   %xmm5, %xmm13
    addsd   %xmm12, %xmm13          /* sum */
    divsd   %xmm13, %xmm1
    mulsd   %xmm9, %xmm1
    divsd   %xmm13, %xmm5
    mulsd   %xmm10, %xmm5
    addsd   %xmm5, %xmm1
    divsd   %xmm13, %xmm12
    mulsd   %xmm11, %xmm12
    addsd   %xmm12, %xmm1           /* um */

    /* blend with flattening */
    mulsd   %xmm14, %xmm1
    movapd  %xmm3, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   %xmm5, %xmm1            /* um */
    mulsd   %xmm14, %xmm0
    movapd  %xmm3, %xmm5
    mulsd   %xmm15, %xmm5
    addsd   %xmm5, %xmm0            /* up */

    /* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
    movapd  %xmm0, %xmm5
    subsd   %xmm3, %xmm5
    movapd  %xmm3, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   %xmm13, %xmm5
    xorpd   %xmm13, %xmm13
    comisd  %xmm13, %xmm5
    jp      .Lrecstore
    ja      .Lrecstore
    movapd  %xmm3, %xmm1
    movapd  %xmm3, %xmm0
.Lrecstore:
    movsd   %xmm1, (%rdx)
    movsd   %xmm0, (%rcx)
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r8
    subq    $1, %r9
    jnz     .Lrecon_loop

    /* clamps: rdx = qm + 56, rcx = qp + 56 */
    movsd   -56(%rdx), %xmm0        /* qm[DENS] */
    comisd  -8(%rbp), %xmm0
    jae     1f
    movsd   -8(%rbp), %xmm0
    movsd   %xmm0, -56(%rdx)
1:  movsd   -24(%rdx), %xmm0        /* qm[PRES] */
    comisd  -16(%rbp), %xmm0
    jae     2f
    movsd   -16(%rbp), %xmm0
    movsd   %xmm0, -24(%rdx)
2:  movsd   -56(%rcx), %xmm0        /* qp[DENS] */
    comisd  -8(%rbp), %xmm0
    jae     3f
    movsd   -8(%rbp), %xmm0
    movsd   %xmm0, -56(%rcx)
3:  movsd   -24(%rcx), %xmm0        /* qp[PRES] */
    comisd  -16(%rbp), %xmm0
    jae     4f
    movsd   -16(%rbp), %xmm0
    movsd   %xmm0, -24(%rcx)
4:  popq    %rbp
    ret

/* ------------------------------------------------------------------ */
/* cons(q, u) : rdi = q (7 doubles), rsi = u (5 doubles)               */
/* ------------------------------------------------------------------ */
.Lcons:
    movsd   (%rdi), %xmm0
    movsd   %xmm0, (%rsi)
    movsd   8(%rdi), %xmm1
    movsd   16(%rdi), %xmm2
    movsd   24(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm4, 8(%rsi)
    movapd  %xmm0, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm4, 16(%rsi)
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 24(%rsi)
    mulsd   %xmm1, %xmm1
    mulsd   %xmm2, %xmm2
    mulsd   %xmm3, %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   .Lcp05(%rip), %xmm1
    addsd   48(%rdi), %xmm1
    movsd   %xmm1, 32(%rsi)
    ret

/* ------------------------------------------------------------------ */
/* phys(q, u, f) : rdi = q, rsi = u, rdx = f                           */
/* ------------------------------------------------------------------ */
.Lphys:
    movsd   8(%rdi), %xmm0          /* un */
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)
    movsd   8(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rdi), %xmm1
    movsd   %xmm1, 8(%rdx)
    movsd   16(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rdx)
    movsd   24(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rdx)
    movsd   32(%rsi), %xmm1
    addsd   32(%rdi), %xmm1         /* u[4] + p */
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdx)
    ret

/* ------------------------------------------------------------------ */
/* star(q, u, bound, contact, pstar, us)                               */
/* rdi=q rsi=u  xmm0=bound  xmm1=contact  xmm2=pstar  rdx=us           */
/* ------------------------------------------------------------------ */
.Lstar:
    movsd   8(%rdi), %xmm3          /* un */
    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4            /* numer = bound - un */
    subsd   %xmm1, %xmm0            /* denom = bound - contact */
    movsd   (%rdi), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    movsd   %xmm5, (%rdx)           /* us[0] */
    movsd   16(%rsi), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    movsd   %xmm5, 16(%rdx)         /* us[2] */
    movsd   24(%rsi), %xmm5
    mulsd   %xmm4, %xmm5
    divsd   %xmm0, %xmm5
    movsd   %xmm5, 24(%rdx)         /* us[3] */
    movsd   (%rdx), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   %xmm5, 8(%rdx)          /* us[1] = us[0]*contact */
    movsd   32(%rsi), %xmm5
    mulsd   %xmm4, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   %xmm1, %xmm6            /* pstar*contact */
    addsd   %xmm6, %xmm5
    movsd   32(%rdi), %xmm6
    mulsd   %xmm3, %xmm6            /* pres*un */
    subsd   %xmm6, %xmm5
    divsd   %xmm0, %xmm5
    movsd   %xmm5, 32(%rdx)         /* us[4] */
    ret

/* ------------------------------------------------------------------ */
/* riemann(L, R, hll, tiny, F)                                         */
/* rdi=L rsi=R  edx=hll(int)  xmm0=tiny  rcx=F                         */
/* frame (232): ul@0 ur@40 fl@80 fr@120 us@160 sl@200 sr@208           */
/* ------------------------------------------------------------------ */
.Lriemann:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $232, %rsp
    movq    %rdi, %rbx              /* L */
    movq    %rsi, %r12              /* R */
    movq    %rcx, %r13              /* F */
    movl    %edx, %r14d             /* hll */

    movsd   (%rbx), %xmm1
    minsd   (%r12), %xmm1
    minsd   32(%rbx), %xmm1
    minsd   32(%r12), %xmm1         /* m */
    ucomisd %xmm0, %xmm1
    jb      .Lrzero                 /* m < tiny -> zero flux */

    movsd   40(%rbx), %xmm3         /* gamma */
    mulsd   32(%rbx), %xmm3         /* * p */
    divsd   (%rbx), %xmm3           /* / rho */
    sqrtsd  %xmm3, %xmm3            /* al */
    movsd   40(%r12), %xmm4
    mulsd   32(%r12), %xmm4
    divsd   (%r12), %xmm4
    sqrtsd  %xmm4, %xmm4            /* ar */

    movsd   8(%rbx), %xmm5
    subsd   %xmm3, %xmm5
    movsd   8(%r12), %xmm6
    subsd   %xmm4, %xmm6
    minsd   %xmm6, %xmm5            /* sl */
    movsd   %xmm5, 200(%rsp)
    movsd   8(%rbx), %xmm7
    addsd   %xmm3, %xmm7
    movsd   8(%r12), %xmm6
    addsd   %xmm4, %xmm6
    maxsd   %xmm6, %xmm7            /* sr */
    movsd   %xmm7, 208(%rsp)

    movq    %rbx, %rdi
    leaq    (%rsp), %rsi
    call    .Lcons                  /* cons(L, ul) */
    movq    %r12, %rdi
    leaq    40(%rsp), %rsi
    call    .Lcons                  /* cons(R, ur) */
    movq    %rbx, %rdi
    leaq    (%rsp), %rsi
    leaq    80(%rsp), %rdx
    call    .Lphys                  /* phys(L, ul, fl) */
    movq    %r12, %rdi
    leaq    40(%rsp), %rsi
    leaq    120(%rsp), %rdx
    call    .Lphys                  /* phys(R, ur, fr) */

    movsd   200(%rsp), %xmm5        /* sl */
    movsd   208(%rsp), %xmm6        /* sr */
    testl   %r14d, %r14d
    jne     .Lrhll
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm5            /* sl >= 0 ? */
    jae     .Lrfl
    comisd  %xmm0, %xmm6            /* sr < 0 ? */
    jb      .Lrfr
    jmp     .Lrmid
.Lrhll:
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm5            /* sl > 0 ? */
    ja      .Lrfl
    comisd  %xmm0, %xmm6            /* sr < 0 ? */
    jb      .Lrfr
    jmp     .Lrhllmix

.Lrfl:
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, (%r13)
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 8(%r13)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 16(%r13)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 24(%r13)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .Lrdone

.Lrfr:
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, (%r13)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 8(%r13)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 16(%r13)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 24(%r13)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)
    jmp     .Lrdone

.Lrhllmix:
    movsd   %xmm6, %xmm0
    subsd   %xmm5, %xmm0            /* sr - sl */
    movsd   %xmm6, %xmm7
    mulsd   %xmm5, %xmm7            /* sr*sl */
    movsd   80(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   120(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   40(%rsp), %xmm2
    movsd   (%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13)
    movsd   88(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   128(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   48(%rsp), %xmm2
    movsd   8(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 8(%r13)
    movsd   96(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   56(%rsp), %xmm2
    movsd   16(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%r13)
    movsd   104(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   144(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   64(%rsp), %xmm2
    movsd   24(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%r13)
    movsd   112(%rsp), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   152(%rsp), %xmm2
    mulsd   %xmm5, %xmm2
    subsd   %xmm2, %xmm1
    movsd   72(%rsp), %xmm2
    movsd   32(%rsp), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r13)
    jmp     .Lrdone

.Lrmid:
    /* lm = L[DENS]*(sl - L[VELX]) */
    movsd   (%rbx), %xmm7
    movsd   %xmm5, %xmm0
    subsd   8(%rbx), %xmm0
    mulsd   %xmm0, %xmm7            /* lm */
    /* rm = R[DENS]*(sr - R[VELX]) */
    movsd   (%r12), %xmm8
    movsd   %xmm6, %xmm0
    subsd   8(%r12), %xmm0
    mulsd   %xmm0, %xmm8            /* rm */
    /* contact = (rm*Rv - lm*Lv + Lp - Rp)/(rm - lm) */
    movsd   %xmm8, %xmm9
    mulsd   8(%r12), %xmm9
    movsd   %xmm7, %xmm0
    mulsd   8(%rbx), %xmm0
    subsd   %xmm0, %xmm9
    addsd   32(%rbx), %xmm9
    subsd   32(%r12), %xmm9
    movsd   %xmm8, %xmm0
    subsd   %xmm7, %xmm0
    divsd   %xmm0, %xmm9            /* contact */
    /* pstar = lm*(contact - Lv) + Lp */
    movsd   %xmm9, %xmm10
    subsd   8(%rbx), %xmm10
    mulsd   %xmm7, %xmm10
    addsd   32(%rbx), %xmm10        /* pstar */

    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm9            /* contact >= 0 ? */
    jae     .LrstarL
    /* star(R, ur, sr, contact, pstar, us) ; F = fr + sr*(us - ur) */
    movq    %r12, %rdi
    leaq    40(%rsp), %rsi
    movsd   %xmm6, %xmm0
    movsd   %xmm9, %xmm1
    movsd   %xmm10, %xmm2
    leaq    160(%rsp), %rdx
    call    .Lstar
    movsd   208(%rsp), %xmm5        /* sr */
    movsd   160(%rsp), %xmm1
    movsd   40(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   120(%rsp), %xmm1
    movsd   %xmm1, (%r13)
    movsd   168(%rsp), %xmm1
    movsd   48(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   128(%rsp), %xmm1
    movsd   %xmm1, 8(%r13)
    movsd   176(%rsp), %xmm1
    movsd   56(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   136(%rsp), %xmm1
    movsd   %xmm1, 16(%r13)
    movsd   184(%rsp), %xmm1
    movsd   64(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   144(%rsp), %xmm1
    movsd   %xmm1, 24(%r13)
    movsd   192(%rsp), %xmm1
    movsd   72(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   152(%rsp), %xmm1
    movsd   %xmm1, 32(%r13)
    jmp     .Lrdone
.LrstarL:
    /* star(L, ul, sl, contact, pstar, us) ; F = fl + sl*(us - ul) */
    movq    %rbx, %rdi
    leaq    (%rsp), %rsi
    movsd   %xmm5, %xmm0
    movsd   %xmm9, %xmm1
    movsd   %xmm10, %xmm2
    leaq    160(%rsp), %rdx
    call    .Lstar
    movsd   200(%rsp), %xmm5        /* sl */
    movsd   160(%rsp), %xmm1
    movsd   (%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   80(%rsp), %xmm1
    movsd   %xmm1, (%r13)
    movsd   168(%rsp), %xmm1
    movsd   8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 8(%r13)
    movsd   176(%rsp), %xmm1
    movsd   16(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   96(%rsp), %xmm1
    movsd   %xmm1, 16(%r13)
    movsd   184(%rsp), %xmm1
    movsd   24(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   104(%rsp), %xmm1
    movsd   %xmm1, 24(%r13)
    movsd   192(%rsp), %xmm1
    movsd   32(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm5, %xmm1
    addsd   112(%rsp), %xmm1
    movsd   %xmm1, 32(%r13)
.Lrdone:
    addq    $232, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lrzero:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, (%r13)
    movsd   %xmm0, 8(%r13)
    movsd   %xmm0, 16(%r13)
    movsd   %xmm0, 24(%r13)
    movsd   %xmm0, 32(%r13)
    jmp     .Lrdone

/* ------------------------------------------------------------------ */
/* constants                                                           */
/* ------------------------------------------------------------------ */
    .section .rodata
    .balign 16
.LabsMask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lc85:      .double 0.85
.Lc10:      .double 0.10
.Lc75:      .double 0.75
.Lc50:      .double 0.50
.Lcone:     .double 1.0
.Lczero:    .double 0.0
.Lc99:      .double 1.0e-99
.Lc1e36:    .double 1.0e-36
.Lc01:      .double 0.1
.Lc06:      .double 0.6
.Lc03:      .double 0.3
.Lc025:     .double 0.25
.Lc7:       .double 7.0
.Lc11:      .double 11.0
.Lc5:       .double 5.0
.Lc6:       .double 6.0
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lc13_12:   .quad   0x3ff1555555555555   /* 13.0/12.0 */
.Lcp05:     .double 0.5

    .section .note.GNU-stack,"",@progbits
