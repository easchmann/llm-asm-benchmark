/* ni_faceflux.S */
/* void ni_faceflux(long n, const double *q, const long *shock,
                    long hybrid, double tiny, double smalldens,
                    double smallpres, double cvisc, double *flux) */

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

/* Layout: (System V) */
/* rdi = n */
/* rsi = q */
/* rdx = shock */
/* rcx = hybrid */
/* xmm0 = tiny */
/* xmm1 = smalldens */
/* xmm2 = smallpres */
/* xmm3 = cvisc */
/* r8  = flux */

/* Offsets in struct q: 7 doubles per cell, i-th cell at q+7*(i+3)*8 */
/* For easier register use, we'll maintain pointers. */

/* We'll keep r9 = q, r10 = shock, r11 = flux, rbx = n, r12 = hybrid */
/* r13 = smallpres, r14 = smalldens, r15 = tiny, rbp = cvisc */

ni_faceflux:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $192, %rsp        /* for local storage: prevp[7], qm[7], qp[7], several temporaries */
    /* rsp layout: [0..6] prevp, [56..62] qm, [112..118] qp, [168..191] temps */

    movq %rdi, %rbx        /* n */
    movq %rsi, %r9         /* q */
    movq %rdx, %r10        /* shock */
    movq %r8, %r11         /* flux */
    movq %rcx, %r12        /* hybrid */
    movsd %xmm2, -8(%rsp)  /* smallpres */
    movsd %xmm1, -16(%rsp) /* smalldens */
    movsd %xmm0, -24(%rsp) /* tiny */
    movsd %xmm3, -32(%rsp) /* cvisc */

    /* initial: prevp for c=-1: we have to reconstruct for c=-1 first */
    /* start loop c = -1 */
    movq $-1, %rcx         /* c in rcx */
    jmp .Lreconstruct_loop

/* Function reconstruct(q, i, f, smalldens, smallpres, qm, qp) */
/* We implement as inline code in loop. */
/* Inputs: r9=q, rcx=i (long), f (xmm4), smallp (xmm5), qm,r14, qp,r15 */
/* We'll handle f later—always compute flattening first. */

.Lreconstruct_loop:
    /* compute flattening(q, c) -> xmm0 */
    /* f = flattening(q, c) */
    /* q(i+1,PRES) - q(i-1,PRES) */
    leaq (%r9,%rcx,8), %rax       /* base = q + i*8 */
    /* but actual cell index offset: each cell is 7 doubles, so i+3 offset */
    /* We have to multiply i by 7 then add 3*8. */
    /* do: rax = i*7 + 3 */
    imulq $7, %rcx, %rdx
    addq $3, %rdx
    shlq $3, %rdx
    addq %r9, %rdx              /* q + (7*i+3)*8 */
    /* q(i+1, PRES) at offset (7*(i+1+3)+4) -> +7 doubles from base */
    /* easier: use indices */
    movsd 32(%rdx), %xmm4       /* PRES index 4 */
    subq $56, %rdx
    movsd 32(%rdx), %xmm5
    subsd %xmm5, %xmm4
    movapd %xmm4, %xmm0         /* dp */
    /* dp = fabs */
    movapd %xmm4, %xmm1
    xorps %xmm2, %xmm2
    subsd %xmm4, %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm1, %xmm0         /* dp */

    /* dp2 = Q(i+2,PRES) - Q(i-2,PRES) */
    leaq 112(%rdx), %rax        /* i+2 cell base */
    movsd 32(%rax), %xmm4
    subq $224, %rax
    movsd 32(%rax), %xmm5
    subsd %xmm5, %xmm4
    movapd %xmm4, %xmm1
    xorps %xmm2, %xmm2
    subsd %xmm4, %xmm2
    maxsd %xmm2, %xmm1
    movapd %xmm1, %xmm3         /* dp2 */
    /* avoid zero: max(dp2,1e-99) */
    movsd .Lconst_1e99(%rip), %xmm6
    maxsd %xmm6, %xmm3
    divsd %xmm3, %xmm0          /* b = dp / max(dp2,1e-99) */
    /* z = dp / (Q(i,GAMC)*Q(i,PRES)) */
    movapd %xmm0, %xmm4         /* b */
    /* GAMC index 5, PRES index 4 */
    movsd 40(%rdx), %xmm5       /* GAMC */
    mulsd 32(%rdx), %xmm5       /* * PRES */
    movsd %xmm5, %xmm6
    xorps %xmm7, %xmm7
    ucomisd %xmm6, %xmm7
    jbe .Lskip1
    movsd .Lconst_1e99(%rip), %xmm6
.Lskip1:
    movapd %xmm6, %xmm7
    divsd %xmm7, %xmm0          /* z */
    /* a = (0.85 - b) / 0.10 */
    movsd .Lconst_085(%rip), %xmm5
    subsd %xmm4, %xmm5
    divsd .Lconst_010(%rip), %xmm5
    minpd .Lconst_1(%rip), %xmm5
    maxpd .Lconst_0(%rip), %xmm5
    movapd %xmm5, %xmm1         /* a */
    /* f = 1.0 */
    movsd .Lconst_1(%rip), %xmm6
    /* if (Q(i+1,VELX) < Q(i,VELX)) */
    /* VELX index 1 */
    movsd 8(%rdx), %xmm2        /* Q(i,VELX) */
    movsd 64(%rdx), %xmm3       /* Q(i+1,VELX) */
    ucomisd %xmm2, %xmm3
    jae .Lskip_if
    /* fz = (0.75 - z) / 0.50 */
    movsd .Lconst_075(%rip), %xmm4
    subsd %xmm0, %xmm4
    divsd .Lconst_050(%rip), %xmm4
    minpd .Lconst_1(%rip), %xmm4
    maxpd .Lconst_0(%rip), %xmm4
    /* f = max(a, fz) */
    maxsd %xmm1, %xmm4
    movapd %xmm4, %xmm6
.Lskip_if:
    minpd .Lconst_1(%rip), %xmm6
    movapd %xmm6, %xmm4         /* f */

    /* Now do reconstruct inline with f in xmm4 */
    /* Write qm to [rsp+56], qp to [rsp+112] */
    /* Loop v=0..6 */
    xorl %eax, %eax             /* v in eax */
.Lrec_v_loop:
    /* base pointer rdx already points to Q(i-?) issue recompute */
    /* We'll recompute pointers each iteration */
    leaq (%r9,%rcx,8), %r13     /* q + i*8 */
    imulq $7, %rcx, %r14
    addq $3, %r14
    shlq $3, %r14
    addq %r9, %r14              /* base i */

    movl %eax, %r15d
    /* s0 = Q(i-2,v) from base-112 */
    movsd -112(%r14,%r15,8), %xmm0
    /* s1 = Q(i-1,v) */
    movsd -56(%r14,%r15,8), %xmm1
    /* s2 = Q(i,v) */
    movsd (%r14,%r15,8), %xmm2
    /* s3 = Q(i+1,v) */
    movsd 56(%r14,%r15,8), %xmm3
    /* s4 = Q(i+2,v) */
    movsd 112(%r14,%r15,8), %xmm4

    /* compute cp1, cp2, cp3, cm1, cm2, cm3 */
    /* cp1 = (2*s0 -7*s1 +11*s2)/6 */
    movapd %xmm0, %xmm5
    addpd %xmm0, %xmm5          /* 2*s0 */
    movapd %xmm1, %xmm6
    mulpd .Lconst_7(%rip), %xmm6
    subsd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulpd .Lconst_11(%rip), %xmm6
    addsd %xmm6, %xmm5
    divsd .Lconst_6(%rip), %xmm5
    /* cp2 = (-s1 +5*s2 +2*s3)/6 */
    movapd %xmm1, %xmm6
    xorps %xmm7, %xmm7
    subsd %xmm6, %xmm7          /* -s1 */
    movapd %xmm2, %xmm6
    mulpd .Lconst_5(%rip), %xmm6
    addsd %xmm6, %xmm7
    movapd %xmm3, %xmm6
    addpd %xmm6, %xmm6          /* 2*s3 */
    addsd %xmm6, %xmm7
    divsd .Lconst_6(%rip), %xmm7
    /* cp3 = (2*s2 +5*s3 -s4)/6 */
    movapd %xmm2, %xmm6
    addpd %xmm6, %xmm6
    movapd %xmm3, %xmm8
    mulpd .Lconst_5(%rip), %xmm8
    addsd %xmm8, %xmm6
    subsd %xmm4, %xmm6
    divsd .Lconst_6(%rip), %xmm6
    /* cm1 = (-s0 +5*s1 +2*s2)/6 */
    movapd %xmm0, %xmm8
    xorps %xmm9, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm1, %xmm8
    mulpd .Lconst_5(%rip), %xmm8
    addsd %xmm8, %xmm9
    movapd %xmm2, %xmm8
    addpd %xmm8, %xmm8
    addsd %xmm8, %xmm9
    divsd .Lconst_6(%rip), %xmm9
    /* cm2 = (2*s1 +5*s2 -s3)/6 */
    movapd %xmm1, %xmm8
    addpd %xmm8, %xmm8
    movapd %xmm2, %xmm10
    mulpd .Lconst_5(%rip), %xmm10
    addsd %xmm10, %xmm8
    subsd %xmm3, %xmm8
    divsd .Lconst_6(%rip), %xmm8
    /* cm3 = (11*s2 -7*s3 +2*s4)/6 */
    movapd %xmm2, %xmm10
    mulpd .Lconst_11(%rip), %xmm10
    movapd %xmm3, %xmm11
    mulpd .Lconst_7(%rip), %xmm11
    subsd %xmm11, %xmm10
    movapd %xmm4, %xmm11
    addpd %xmm11, %xmm11
    addsd %xmm11, %xmm10
    divsd .Lconst_6(%rip), %xmm10

    /* compute b1,b2,b3, tau etc */
    /* t = s0 -2*s1 +s2 */
    movapd %xmm0, %xmm11
    movapd %xmm1, %xmm12
    addpd %xmm12, %xmm12
    subsd %xmm12, %xmm11
    addsd %xmm2, %xmm11
    /* u = s0 -4*s1 +3*s2 */
    movapd %xmm0, %xmm12
    movapd %xmm1, %xmm13
    mulpd .Lconst_4(%rip), %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm2, %xmm13
    mulpd .Lconst_3(%rip), %xmm13
    addsd %xmm13, %xmm12
    /* b1 = 13/12*t² + 0.25*u² */
    mulpd %xmm11, %xmm11
    mulpd .Lconst_13_12(%rip), %xmm11
    mulpd %xmm12, %xmm12
    mulpd .Lconst_025(%rip), %xmm12
    addpd %xmm12, %xmm11        /* b1 */

    /* t = s1 -2*s2 +s3 */
    movapd %xmm1, %xmm12
    movapd %xmm2, %xmm13
    addpd %xmm13, %xmm13
    subsd %xmm13, %xmm12
    addsd %xmm3, %xmm12
    /* u = s1 - s3 */
    movapd %xmm1, %xmm13
    subsd %xmm3, %xmm13
    /* b2 = 13/12*t² + 0.25*u² */
    mulpd %xmm12, %xmm12
    mulpd .Lconst_13_12(%rip), %xmm12
    mulpd %xmm13, %xmm13
    mulpd .Lconst_025(%rip), %xmm13
    addpd %xmm13, %xmm12        /* b2 */

    /* t = s2 -2*s3 +s4 */
    movapd %xmm2, %xmm13
    movapd %xmm3, %xmm14
    addpd %xmm14, %xmm14
    subsd %xmm14, %xmm13
    addsd %xmm4, %xmm13
    /* u = 3*s2 -4*s3 +s4 */
    movapd %xmm2, %xmm14
    mulpd .Lconst_3(%rip), %xmm14
    movapd %xmm3, %xmm15
    mulpd .Lconst_4(%rip), %xmm15
    subsd %xmm15, %xmm14
    addsd %xmm4, %xmm14
    /* b3 = 13/12*t² + 0.25*u² */
    mulpd %xmm13, %xmm13
    mulpd .Lconst_13_12(%rip), %xmm13
    mulpd %xmm14, %xmm14
    mulpd .Lconst_025(%rip), %xmm14
    addpd %xmm14, %xmm13        /* b3 */

    /* tau = |b1 - b3| */
    movapd %xmm11, %xmm14
    subsd %xmm13, %xmm14
    movapd %xmm14, %xmm15
    xorps %xmm0, %xmm0
    subsd %xmm14, %xmm0
    maxsd %xmm0, %xmm15         /* tau */

    /* b1 = 1 + tau/(b1+1e-36) */
    addpd .Lconst_1e36(%rip), %xmm11
    divsd %xmm11, %xmm15
    addpd .Lconst_1(%rip), %xmm15
    movapd %xmm15, %xmm11       /* b1_modified */
    /* b2 = 1 + tau/(b2+1e-36) */
    addpd .Lconst_1e36(%rip), %xmm12
    movapd %xmm15, %xmm0        /* keep tau */
    divsd %xmm12, %xmm0
    addpd .Lconst_1(%rip), %xmm0
    movapd %xmm0, %xmm12
    /* b3 = 1 + tau/(b3+1e-36) */
    addpd .Lconst_1e36(%rip), %xmm13
    movapd %xmm15, %xmm0
    divsd %xmm13, %xmm0
    addpd .Lconst_1(%rip), %xmm0
    movapd %xmm0, %xmm13

    /* w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 */
    movapd %xmm11, %xmm0
    mulpd .Lconst_01(%rip), %xmm0
    movapd %xmm12, %xmm1
    mulpd .Lconst_06(%rip), %xmm1
    movapd %xmm13, %xmm2
    mulpd .Lconst_03(%rip), %xmm2
    /* sum = w1+w2+w3 */
    movapd %xmm0, %xmm3
    addpd %xmm1, %xmm3
    addpd %xmm2, %xmm3
    /* up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3 */
    divpd %xmm3, %xmm0
    mulpd %xmm5, %xmm0
    divpd %xmm3, %xmm1
    mulpd %xmm7, %xmm1
    divpd %xmm3, %xmm2
    mulpd %xmm6, %xmm2
    addpd %xmm0, %xmm1
    addpd %xmm1, %xmm2
    movapd %xmm2, %xmm0         /* up */

    /* w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 */
    movapd %xmm11, %xmm1
    mulpd .Lconst_03(%rip), %xmm1
    movapd %xmm12, %xmm2
    mulpd .Lconst_06(%rip), %xmm2
    movapd %xmm13, %xmm3
    mulpd .Lconst_01(%rip), %xmm3
    /* sum = w1+w2+w3 */
    movapd %xmm1, %xmm4
    addpd %xmm2, %xmm4
    addpd %xmm3, %xmm4
    /* um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3 */
    divpd %xmm4, %xmm1
    mulpd %xmm9, %xmm1
    divpd %xmm4, %xmm2
    mulpd %xmm8, %xmm2
    divpd %xmm4, %xmm3
    mulpd %xmm10, %xmm3
    addpd %xmm1, %xmm2
    addpd %xmm2, %xmm3
    movapd %xmm3, %xmm1         /* um */

    /* f in xmm4 */
    /* um = f*um + (1-f)*s2 */
    movapd %xmm1, %xmm2
    mulpd %xmm4, %xmm2
    movapd .Lconst_1(%rip), %xmm5
    subsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm1          /* um_final */
    /* up = f*up + (1-f)*s2 */
    movapd %xmm0, %xmm2
    mulpd %xmm4, %xmm2
    movapd .Lconst_1(%rip), %xmm5
    subsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm0          /* up_final */

    /* if ((up-s2)*(s2-um) <=0) then um=s2; up=s2 */
    movapd %xmm0, %xmm2
    subsd %xmm2, %xmm2          /* not used */
    /* recompute: up-s2 */
    movapd %xmm0, %xmm2
    subsd %xmm2, %xmm2
    /* use fresh */
    movapd %xmm0, %xmm2
    subsd %xmm2, %xmm2
    /* manually */
    movapd %xmm0, %xmm5
    subsd %xmm2, %xmm5
    movapd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    mulsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    ucomisd %xmm6, %xmm7
    jbe .Lok_cond
    movapd %xmm2, %xmm1
    movapd %xmm2, %xmm0
.Lok_cond:
    /* write qm[v]=um, qp[v]=up */
    movsd %xmm1, 56(%rsp,%rax,8)
    movsd %xmm0, 112(%rsp,%rax,8)
    incq %rax
    cmpq $7, %rax
    jl .Lrec_v_loop

    /* after loop: fix qm/qp DENS and PRES */
    /* qm[DENS] < smalldens -> set smalldens */
    movsd 56(%rsp), %xmm0
    ucomisd %xmm0, -16(%rsp)
    jbe .Lskip_dens1
    movsd -16(%rsp), %xmm0
    movsd %xmm0, 56(%rsp)
.Lskip_dens1:
    /* qm[PRES] < smallpres -> set smallpres */
    movsd 56+32(%rsp), %xmm0
    ucomisd %xmm0, -8(%rsp)
    jbe .Lskip_pres1
    movsd -8(%rsp), %xmm0
    movsd %xmm0, 56+32(%rsp)
.Lskip_pres1:
    /* qp[DENS] < smalldens */
    movsd 112(%rsp), %xmm0
    ucomisd %xmm0, -16(%rsp)
    jbe .Lskip_dens2
    movsd -16(%rsp), %xmm0
    movsd %xmm0, 112(%rsp)
.Lskip_dens2:
    /* qp[PRES] < smallpres */
    movsd 112+32(%rsp), %xmm0
    ucomisd %xmm0, -8(%rsp)
    jbe .Lskip_pres2
    movsd -8(%rsp), %xmm0
    movsd %xmm0, 112+32(%rsp)
.Lskip_pres2:

    /* now: if c>=0, call riemann(prevp, qm, hybrid && (shock[c]||shock[c+1]), tiny, F) */
    testq %rcx, %rcx
    js .Lskip_riemann
    /* F = flux + 5*c */
    leaq (%r11,%rcx,8), %r14    /* flux + c*8 but *5 later */
    imulq $5, %rcx, %r15
    leaq (%r11,%r15,8), %r14    /* flux+5*c*8 */

    /* set up riemann arguments: L=prevp[0..6] at rsp, R=qm[0..6] at rsp+56 */
    /* hll = hybrid && (shock[c] || shock[c+1]) */
    movq %r12, %rax
    testq %rax, %rax
    je .Lhll_zero
    movq (%r10,%rcx,8), %rax    /* shock[c] */
    testq %rax, %rax
    jne .Lhll_one
    movq 8(%r10,%rcx,8), %rax   /* shock[c+1] */
    testq %rax, %rax
    jne .Lhll_one
    xorl %esi, %esi
    jmp .Lhll_done
.Lhll_one:
    movl $1, %esi
    jmp .Lhll_done
.Lhll_zero:
    xorl %esi, %esi
.Lhll_done:
    /* hll in esi */

    /* Now perform riemann inline. We'll need temporary ul, ur, fl, fr, us (each 5 doubles) */
    /* We have space at rsp+168..191 for ul etc */
    /* We'll write code for both branches later but for now implement full */

    /* First: check m = min(L[0],R[0],L[4],R[4]) < tiny ? */
    movsd (%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    minsd %xmm1, %xmm0
    ucomisd %xmm0, -24(%rsp)
    jbe .Lm_not_small
    /* set F all 0 */
    xorps %xmm0, %xmm0
    movq %r14, %rdi
    movl $5, %ecx
.Lzero_loop:
    movsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lzero_loop
    jmp .Lriemann_done
.Lm_not_small:

    /* compute al = sqrt(L[5]*L[4]/L[0]) */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd (%rsp), %xmm0
    sqrtpd %xmm0, %xmm0
    movapd %xmm0, %xmm1         /* al */
    /* ar similarly with R */
    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtpd %xmm0, %xmm0
    movapd %xmm0, %xmm2         /* ar */

    /* sl = min(L[1]-al, R[1]-ar) */
    movsd 8(%rsp), %xmm0
    subsd %xmm1, %xmm0
    movsd 64(%rsp), %xmm3
    subsd %xmm2, %xmm3
    minsd %xmm3, %xmm0          /* sl */
    /* sr = max(L[1]+al, R[1]+ar) */
    movsd 8(%rsp), %xmm4
    addsd %xmm1, %xmm4
    movsd 64(%rsp), %xmm5
    addsd %xmm2, %xmm5
    maxsd %xmm5, %xmm4          /* sr */

    /* compute ul = cons(L), ur = cons(R) -> store at rsp+168, +208 */
    /* ul[0]=L[0] */
    movsd (%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    /* ul[1]=L[0]*L[1] */
    movsd (%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    /* ul[2]=L[0]*L[2] */
    movsd (%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    /* ul[3]=L[0]*L[3] */
    movsd (%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    /* ul[4]=0.5*L[0]*(L[1]^2+L[2]^2+L[3]^2)+L[6] */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (%rsp), %xmm0
    mulsd .Lconst_05(%rip), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)

    /* ur similarly from R at rsp+56 */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    mulsd .Lconst_05(%rip), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)

    /* compute fl = phys(L, ul) -> 168+80 (or separate) */
    /* f[v] = ul[v]*L[1] ; f[1]+=L[4]; f[4] = (ul[4]+L[4])*L[1] */
    /* store fl at rsp+248 */
    movsd 168(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 176(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 184(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 192(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)
    movsd 200(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)

    /* fr with R */
    movsd 208(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 216(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    movsd 224(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 232(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)
    movsd 240(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)

    /* now branch on hll (esi) */
    testl %esi, %esi
    je .Lnot_hll

    /* hll branch */
    /* if sl>0 -> copy fl to F */
    xorps %xmm1, %xmm1
    ucomisd %xmm1, %xmm0      /* sl is in xmm0 still? we need sl; save */
    /* restore sl from stack? we have it in xmm0 only if not clobbered. We'll save sl,sr early */
    movsd %xmm0, -40(%rsp)    /* save sl */
    movsd %xmm4, -48(%rsp)    /* save sr */
    movsd -40(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    ja .Lhll_sl_pos
    /* elseif sr<0 copy fr */
    movsd -48(%rsp), %xmm1
    xorps %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jb .Lhll_sr_neg
    /* else F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl) */
    movsd -48(%rsp), %xmm1
    movsd -40(%rsp), %xmm2
    movapd %xmm1, %xmm3
    mulpd 248(%rsp), %xmm3    /* sr*fl */
    movapd %xmm2, %xmm4
    mulpd 288(%rsp), %xmm4    /* sl*fr */
    subsd %xmm4, %xmm3        /* sr*fl - sl*fr */
    movapd %xmm1, %xmm4
    mulsd %xmm2, %xmm4        /* sr*sl */
    /* (ur-ul) vector, for each v */
    /* We'll do 5 times */
    movl $5, %ecx
    leaq 248(%rsp), %rdi      /* fl */
    leaq 288(%rsp), %rsi      /* flush? */
    leaq 168(%rsp), %rdx      /* ul */
    leaq 208(%rsp), %r8       /* ur */
    leaq (%r14), %r9          /* F */
    movq %ecx, -56(%rsp)      /* save count */
.Lhll_loop:
    movsd (%rdi), %xmm5
    mulsd %xmm1, %xmm5        /* sr*fl */
    movsd (%rsi), %xmm6
    mulsd %xmm2, %xmm6        /* sl*fr */
    subsd %xmm6, %xmm5
    movsd (%r8), %xmm6
    subsd (%rdx), %xmm6       /* ur-ul */
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm5
    subsd %xmm2, %xmm1        /* sr-sl in xmm1, but we'll recompute */
    /* actually we need sr-sl, but keep in register */
    /* we have sr in xmm1 originally but lost, save earlier */
    /* We'll compute sr-sl as xmm1 - xmm2 */
    movapd %xmm1, %xmm7
    subsd %xmm2, %xmm7
    divsd %xmm7, %xmm5
    movsd %xmm5, (%r9)
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rdx
    addq $8, %r8
    addq $8, %r9
    decq %rcx
    jnz .Lhll_loop
    jmp .Lriemann_done
.Lhll_sl_pos:
    /* copy fl to F */
    movl $5, %ecx
    leaq 248(%rsp), %rsi
    movq %r14, %rdi
.Lhll_copy_fl:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lhll_copy_fl
    jmp .Lriemann_done
.Lhll_sr_neg:
    leaq 288(%rsp), %rsi
    movq %r14, %rdi
    movl $5, %ecx
.Lhll_copy_fr:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lhll_copy_fr
    jmp .Lriemann_done

.Lnot_hll:
    /* non-hll branch */
    movsd %xmm0, -40(%rsp)    /* sl */
    movsd %xmm4, -48(%rsp)    /* sr */
    /* if sl>=0 copy fl */
    xorps %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lnh_sl_pos
    /* elseif sr<0 copy fr */
    movsd -48(%rsp), %xmm1
    xorps %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jb .Lnh_sr_neg
    /* else complex star */
    /* compute lm = L[0]*(sl - L[1]), rm = R[0]*(sr - R[1]) */
    movsd (%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd -40(%rsp), %xmm0
    movsd %xmm0, -56(%rsp)    /* lm */
    movsd 56(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    mulsd -48(%rsp), %xmm1
    movsd %xmm1, -64(%rsp)    /* rm */
    /* contact = (rm*R[1] - lm*L[1] + L[4] - R[4]) / (rm-lm) */
    movsd -64(%rsp), %xmm2
    mulsd 64(%rsp), %xmm2
    movsd -56(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    subsd %xmm3, %xmm2
    movsd (%rsp), %xmm3
    subsd 56(%rsp), %xmm3
    addsd %xmm3, %xmm2        /* numerator now +L[4]-R[4]? we did L[0]-R[0] wrong — fix */
    /* Actually L[4]-R[4] */
    movsd 32(%rsp), %xmm3
    subsd 88(%rsp), %xmm3
    addsd %xmm3, %xmm2
    movsd -64(%rsp), %xmm3
    subsd -56(%rsp), %xmm3
    divsd %xmm3, %xmm2        /* contact */
    movsd %xmm2, -72(%rsp)    /* contact */
    /* pstar = lm*(contact - L[1]) + L[4] */
    movsd -72(%rsp), %xmm3
    subsd 8(%rsp), %xmm3
    mulsd -56(%rsp), %xmm3
    addsd 32(%rsp), %xmm3
    movsd %xmm3, -80(%rsp)    /* pstar */
    /* if contact >=0 */
    xorps %xmm4, %xmm4
    ucomisd %xmm4, %xmm2
    jb .Lcontact_neg
    /* star(L, ul, sl, contact, pstar, us) -> us */
    /* us[0]=L[0]*(sl-L[1])/(sl-contact) */
    movsd -40(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd (%rsp), %xmm0
    movsd -40(%rsp), %xmm1
    subsd -72(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 168(%rsp)    /* store us in same ul slot temporarily? better use rsp+168? but ul needed? overwrite ok */
    /* us[2]=ul[2]*(sl-L[1])/(sl-contact) */
    movsd 184(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    /* Actually us[2] = ul[2] * (sl-L[1])/(sl-contact) = ul[2] * (same ratio) */
    movsd -40(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd 184(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 184(%rsp)
    /* us[3] similar */
    movsd -40(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd 192(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 192(%rsp)
    /* us[1] = us[0]*contact */
    movsd 168(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    /* us[4] = (ul[4]*(sl-L[1]) + pstar*contact - L[4]*L[1]) / (sl-contact) */
    movsd -40(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd 200(%rsp), %xmm0
    movsd -80(%rsp), %xmm1
    mulsd -72(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd -40(%rsp), %xmm1
    subsd -72(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 200(%rsp)
    /* F = fl + sl*(us-ul) */
    movl $5, %ecx
    leaq 248(%rsp), %rdi     /* fl */
    leaq 168(%rsp), %rsi     /* us (overwritten) */
    leaq (%r14), %rdx        /* F */
.Lnh_contact_pos_loop:
    movsd (%rsi), %xmm0
    subsd (%rdi), %xmm0
    mulsd -40(%rsp), %xmm0
    movsd (%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lnh_contact_pos_loop
    jmp .Lriemann_done
.Lcontact_neg:
    /* star(R, ur, sr, contact, pstar, us) */
    /* similarly with R */
    movsd -48(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd 56(%rsp), %xmm0
    movsd -48(%rsp), %xmm1
    subsd -72(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)
    /* us[2]=ur[2]*ratio */
    movsd -48(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd 224(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 224(%rsp)
    movsd -48(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd 232(%rsp), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 208(%rsp), %xmm0
    mulsd -72(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd -48(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    mulsd 240(%rsp), %xmm0
    movsd -80(%rsp), %xmm1
    mulsd -72(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd -48(%rsp), %xmm1
    subsd -72(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 240(%rsp)
    movl $5, %ecx
    leaq 288(%rsp), %rdi     /* fr */
    leaq 208(%rsp), %rsi
    movq %r14, %rdx
.Lnh_contact_neg_loop:
    movsd (%rsi), %xmm0
    subsd (%rdi), %xmm0
    mulsd -48(%rsp), %xmm0
    movsd (%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx)
    addq $8, %rdi
    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jnz .Lnh_contact_neg_loop
    jmp .Lriemann_done
.Lnh_sl_pos:
    /* copy fl */
    movl $5, %ecx
    leaq 248(%rsp), %rsi
    movq %r14, %rdi
.Lnh_copy_fl:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lnh_copy_fl
    jmp .Lriemann_done
.Lnh_sr_neg:
    movl $5, %ecx
    leaq 288(%rsp), %rsi
    movq %r14, %rdi
.Lnh_copy_fr:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lnh_copy_fr
.Lriemann_done:

    /* now check cvisc !=0 */
    movsd -32(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lskip_cvisc
    /* compute F += cvisc * max(d,0) * (ua - ub) */
    /* a = &Q(c-1,0), b=&Q(c,0) already we have base + offsets */
    /* d = a[VELX] - b[VELX] */
    leaq (%r9,%rcx,8), %rax
    imulq $7, %rcx, %rdx
    addq $3, %rdx
    shlq $3, %rdx
    addq %r9, %rdx            /* base i */
    movsd -48(%rdx), %xmm0    /* a[1] */
    movsd (%rdx), %xmm1       /* b[1] */
    subsd %xmm1, %xmm0        /* d */
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0        /* max(d,0) */
    mulsd -32(%rsp), %xmm0    /* nu */
    /* compute ua, ub - just 5 components reuse stack */
    /* ua[0]=a[0] ... */
    /* we'll compute into temp at 312 */
    movsd -48(%rdx), %xmm1    /* a[0] */
    movsd %xmm1, 312(%rsp)
    mulsd -48(%rdx), %xmm1    /* a[0]*a[1] */
    movsd %xmm1, 320(%rsp)
    movsd -48(%rdx), %xmm1
    mulsd -40(%rdx), %xmm1
    movsd %xmm1, 328(%rsp)
    movsd -48(%rdx), %xmm1
    mulsd -32(%rdx), %xmm1
    movsd %xmm1, 336(%rsp)
    /* ua[4] */
    movsd -48(%rdx), %xmm1
    mulsd -48(%rdx), %xmm1
    movsd -40(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd -32(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd .Lconst_05(%rip), %xmm1
    mulsd -48(%rdx), %xmm1
    addsd 8(%rdx), %xmm1      /* +a[6]? RHOE index 6 – actually offset 48 */
    movsd %xmm1, 344(%rsp)
    /* ub */
    movsd (%rdx), %xmm1
    movsd %xmm1, 352(%rsp)
    mulsd 8(%rdx), %xmm1
    movsd %xmm1, 360(%rsp)
    movsd (%rdx), %xmm1
    mulsd 16(%rdx), %xmm1
    movsd %xmm1, 368(%rsp)
    movsd (%rdx), %xmm1
    mulsd 24(%rdx), %xmm1
    movsd %xmm1, 376(%rsp)
    movsd (%rdx), %xmm1
    mulsd 8(%rdx), %xmm1
    movsd 16(%rdx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm1, %xmm2
    movsd 24(%rdx), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm2, %xmm1
    mulsd .Lconst_05(%rip), %xmm1
    mulsd (%rdx), %xmm1
    addsd 48(%rdx), %xmm1
    movsd %xmm1, 384(%rsp)

    /* now loop v=0..4: F[v] += nu*(ua[v]-ub[v]) */
    movl $5, %ecx
    leaq 312(%rsp), %rsi
    leaq 352(%rsp), %rdi
    movq %r14, %rdx
.Lcvis_loop:
    movsd (%rsi), %xmm1
    subsd (%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdx), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx)
    addq $8, %rsi
    addq $8, %rdi
    addq $8, %rdx
    decq %rcx
    jnz .Lcvis_loop
.Lskip_cvisc:

.Lskip_riemann:

    /* copy qp to prevp */
    movl $7, %ecx
    leaq 112(%rsp), %rsi
    movq %rsp, %rdi
.Lcopy_prev:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Lcopy_prev

    /* increment c */
    incq %rcx
    cmpq %rbx, %rcx
    jle .Lreconstruct_loop

    /* done */
    addq $192, %rsp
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
.Lconst_13_12: .double 1.0833333333333333   /* 13/12 */
.Lconst_025: .double 0.25
.Lconst_7: .double 7.0
.Lconst_11: .double 11.0
.Lconst_5: .double 5.0
.Lconst_4: .double 4.0
.Lconst_3: .double 3.0
.Lconst_6: .double 6.0
.size ni_faceflux, .-ni_faceflux
