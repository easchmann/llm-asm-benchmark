/* spark_faceflux: x86-64 SysV, AT&T syntax, GAS */
.text
.globl spark_faceflux
.type spark_faceflux,@function

.equ Q_DENS, 0
.equ Q_VELX, 8
.equ Q_VELY, 16
.equ Q_VELZ, 24
.equ Q_PRES, 32
.equ Q_GAMC, 40
.equ Q_RHOE, 48
.equ QSZ, 56

/* Stack frame offsets (all negative from rbp, frame allocated via sub) */
.equ FR_SIZE, 1200

spark_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $FR_SIZE, %rsp

    movq    %rdi, -8(%rbp)      /* n */
    movq    %rsi, -16(%rbp)     /* q */
    movq    %rdx, -24(%rbp)     /* shock */
    movq    %rcx, -32(%rbp)     /* hybrid */
    movq    %r8,  -40(%rbp)     /* flux */
    movsd   %xmm0, -48(%rbp)    /* tiny */
    movsd   %xmm1, -56(%rbp)    /* smalldens */
    movsd   %xmm2, -64(%rbp)    /* smallpres */
    movsd   %xmm3, -72(%rbp)    /* cvisc */

    movq    $-1, -80(%rbp)      /* c */

faceflux_loop:
    movq    -80(%rbp), %rax
    cmpq    -8(%rbp), %rax
    jg      faceflux_done

    /* ---- compute flattening(q, c) ---- */
    movq    -80(%rbp), %r12     /* c */
    movsd   .Lone(%rip), %xmm15 /* m = 1.0 */
    movq    %r12, %r13
    decq    %r13                /* ii = c-1 */
flat_loop:
    movq    %r13, %rax
    cmpq    %r12, %rax
    jg      flat_loop_end
    movq    -16(%rbp), %rbx     /* q */
    leaq    4(%r13), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r14          /* r14 = &Q(ii,0) */

    movsd   56+Q_PRES(%r14), %xmm0
    movsd   -56+Q_PRES(%r14), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm2   /* dp */

    movsd   112+Q_PRES(%r14), %xmm0
    movsd   -112+Q_PRES(%r14), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm3  /* dp2 */

    movsd   %xmm2, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    movsd   %xmm3, %xmm5
    andpd   .Labsmask(%rip), %xmm5

    movsd   .Leps99(%rip), %xmm6
    maxsd   %xmm5, %xmm6
    movsd   %xmm4, %xmm7
    divsd   %xmm6, %xmm7   /* beta */

    movsd   Q_GAMC(%r14), %xmm8
    movsd   Q_PRES(%r14), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   %xmm4, %xmm9
    divsd   %xmm8, %xmm9   /* z */

    movsd   .Lc085(%rip), %xmm10
    subsd   %xmm7, %xmm10
    divsd   .Lc010(%rip), %xmm10  /* f */
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10

    movsd   56+Q_VELX(%r14), %xmm12
    movsd   -56+Q_VELX(%r14), %xmm13
    comisd  %xmm13, %xmm12
    jae     flat_else
    movsd   .Lc075(%rip), %xmm14
    subsd   %xmm9, %xmm14
    divsd   .Lc050(%rip), %xmm14
    movsd   .Lone(%rip), %xmm11
    minsd   %xmm11, %xmm14
    maxsd   %xmm14, %xmm10
    jmp     flat_endif
flat_else:
    movsd   .Lone(%rip), %xmm10
flat_endif:
    minsd   %xmm10, %xmm15

    incq    %r13
    jmp     flat_loop
flat_loop_end:
    movsd   %xmm15, -88(%rbp)   /* flattening result */

    /* ---- reconstruct ---- */
    movq    -16(%rbp), %rbx
    leaq    4(%r12), %rax
    imulq   $56, %rax, %rax
    addq    %rbx, %rax
    movq    %rax, %r14          /* &Q(c,0) base */
    movsd   -88(%rbp), %xmm15   /* f */

    xorq    %r15, %r15          /* v = 0 */
recon_vloop:
    cmpq    $7, %r15
    jge     recon_done

    movq    %r15, %rax
    imulq   $8, %rax, %rax
    movq    %r14, %rbx
    movsd   -112(%rbx,%rax), %xmm0   /* s0 */
    movsd   -56(%rbx,%rax), %xmm1    /* s1 */
    movsd   (%rbx,%rax), %xmm2       /* s2 */
    movsd   56(%rbx,%rax), %xmm3     /* s3 */
    movsd   112(%rbx,%rax), %xmm4    /* s4 */

    movsd   %xmm0, -200(%rbp)   /* s0 */
    movsd   %xmm1, -208(%rbp)   /* s1 */
    movsd   %xmm2, -216(%rbp)   /* s2 */
    movsd   %xmm3, -224(%rbp)   /* s3 */
    movsd   %xmm4, -232(%rbp)   /* s4 */

    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5     /* t */
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm6
    mulsd   .Lc4(%rip), %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    addsd   %xmm6, %xmm7    /* u */
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm7, %xmm7
    mulsd   .Lc025(%rip), %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, %xmm8    /* b1 */

    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm9    /* b2 */

    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   .L13_12(%rip), %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   .Lc025(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, %xmm10   /* b3 */

    movsd   %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labsmask(%rip), %xmm11  /* tau */

    movsd   %xmm8, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm8   /* b1 final */

    movsd   %xmm9, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm9   /* b2 final */

    movsd   %xmm10, %xmm12
    addsd   .Lc1e_36(%rip), %xmm12
    movsd   %xmm11, %xmm13
    divsd   %xmm12, %xmm13
    addsd   .Lone(%rip), %xmm13
    movsd   %xmm13, %xmm10  /* b3 final */

    movsd   %xmm8, -240(%rbp)  /* b1 */
    movsd   %xmm9, -248(%rbp)  /* b2 */
    movsd   %xmm10, -256(%rbp) /* b3 */

    /* ---- up computation ---- */
    movsd   -240(%rbp), %xmm11
    mulsd   .Lc0_1(%rip), %xmm11   /* a1 = 0.1*b1 */
    movsd   -248(%rbp), %xmm12
    mulsd   .Lc0_6(%rip), %xmm12   /* a2 = 0.6*b2 */
    movsd   -256(%rbp), %xmm13
    mulsd   .Lc0_3(%rip), %xmm13   /* a3 = 0.3*b3 */
    movsd   %xmm11, -264(%rbp)  /* a1 */
    movsd   %xmm12, -272(%rbp)  /* a2 */
    movsd   %xmm13, -280(%rbp)  /* a3 */
    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm14, %xmm0          /* inv */
    movsd   %xmm0, -288(%rbp)      /* inv */

    movsd   -200(%rbp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   -208(%rbp), %xmm2
    mulsd   .Lcm7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   .Lc11_6(%rip), %xmm2
    addsd   %xmm2, %xmm1        /* poly1 */
    mulsd   -288(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1
    movsd   %xmm1, %xmm3        /* accum up */

    movsd   -208(%rbp), %xmm1
    mulsd   .Lcm1_6(%rip), %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -224(%rbp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1        /* poly2 */
    mulsd   -288(%rbp), %xmm1
    mulsd   -272(%rbp), %xmm1
    addsd   %xmm1, %xmm3

    movsd   -216(%rbp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   -224(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -232(%rbp), %xmm2
    mulsd   .Lcm1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1        /* poly3 */
    mulsd   -288(%rbp), %xmm1
    mulsd   -280(%rbp), %xmm1
    addsd   %xmm1, %xmm3        /* up raw */

    movsd   -88(%rbp), %xmm15   /* reload f (xmm15 clobbered by calls above? no calls, but let's be safe) */
    movsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   -216(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -296(%rbp)   /* up */

    /* ---- um computation ---- */
    movsd   -240(%rbp), %xmm11
    mulsd   .Lc0_3(%rip), %xmm11   /* a1 = 0.3*b1 */
    movsd   -248(%rbp), %xmm12
    mulsd   .Lc0_6(%rip), %xmm12   /* a2 = 0.6*b2 */
    movsd   -256(%rbp), %xmm13
    mulsd   .Lc0_1(%rip), %xmm13   /* a3 = 0.1*b3 */
    movsd   %xmm11, -264(%rbp)
    movsd   %xmm12, -272(%rbp)
    movsd   %xmm13, -280(%rbp)
    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14
    movsd   .Lone(%rip), %xmm0
    divsd   %xmm14, %xmm0
    movsd   %xmm0, -288(%rbp)

    movsd   -200(%rbp), %xmm1
    mulsd   .Lcm1_6(%rip), %xmm1
    movsd   -208(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -288(%rbp), %xmm1
    mulsd   -264(%rbp), %xmm1
    movsd   %xmm1, %xmm3

    movsd   -208(%rbp), %xmm1
    mulsd   .Lc2_6(%rip), %xmm1
    movsd   -216(%rbp), %xmm2
    mulsd   .Lc5_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -224(%rbp), %xmm2
    mulsd   .Lcm1_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -288(%rbp), %xmm1
    mulsd   -272(%rbp), %xmm1
    addsd   %xmm1, %xmm3

    movsd   -216(%rbp), %xmm1
    mulsd   .Lc11_6(%rip), %xmm1
    movsd   -224(%rbp), %xmm2
    mulsd   .Lcm7_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   -232(%rbp), %xmm2
    mulsd   .Lc2_6(%rip), %xmm2
    addsd   %xmm2, %xmm1
    mulsd   -288(%rbp), %xmm1
    mulsd   -280(%rbp), %xmm1
    addsd   %xmm1, %xmm3        /* um raw */

    movsd   -88(%rbp), %xmm15
    movsd   %xmm15, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm15, %xmm5
    movsd   -216(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, -304(%rbp)   /* um */

    /* if ((up-s2)*(s2-um) <= 0) up=s2, um=s2 */
    movsd   -296(%rbp), %xmm1
    movsd   -216(%rbp), %xmm2
    subsd   %xmm2, %xmm1        /* up - s2 */
    movsd   -216(%rbp), %xmm3
    movsd   -304(%rbp), %xmm4
    subsd   %xmm4, %xmm3        /* s2 - um */
    mulsd   %xmm3, %xmm1
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm1
    ja      recon_keep
    movsd   -216(%rbp), %xmm6
    movsd   %xmm6, -296(%rbp)
    movsd   %xmm6, -304(%rbp)
recon_keep:
    movq    %r15, %r9
    imulq   $8, %r9, %r9
    movsd   -296(%rbp), %xmm7
    movsd   %xmm7, -400(%rbp,%r9)   /* qp array base -400 (7*8=56 -> -400..-345) */
    movsd   -304(%rbp), %xmm7
    movsd   %xmm7, -480(%rbp,%r9)   /* qm array base -480 (-480..-425) */

    incq    %r15
    jmp     recon_vloop

recon_done:
    /* clamp qp/qm DENS and PRES */
    movsd   -56(%rbp), %xmm0   /* smalldens */
    movsd   -400(%rbp), %xmm1  /* qp[DENS] */
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -400(%rbp)
    movsd   -64(%rbp), %xmm0   /* smallpres */
    movsd   -400+32(%rbp), %xmm1 /* qp[PRES] */
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -400+32(%rbp)
    movsd   -56(%rbp), %xmm0
    movsd   -480(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -480(%rbp)
    movsd   -64(%rbp), %xmm0
    movsd   -480+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, -480+32(%rbp)

    /* if (c >= 0) do riemann + viscosity */
    movq    -80(%rbp), %rax
    cmpq    $0, %rax
    jl      skip_face

    /* a = &Q(c-1,0), b = &Q(c,0) */
    movq    -16(%rbp), %rbx
    movq    -80(%rbp), %rax
    leaq    3(%rax), %rcx       /* c-1+4 */
    imulq   $56, %rcx, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r8           /* a pointer */
    leaq    4(%rax), %rcx       /* c+4 */
    imulq   $56, %rcx, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r9           /* b pointer */

    /* F = flux + 5*c */
    movq    -40(%rbp), %r10
    movq    -80(%rbp), %rax
    imulq   $5, %rax, %rax
    leaq    (%r10,%rax,8), %r11  /* F pointer */

    /* determine hll flag: hybrid && (shock[c] || shock[c+1]) ; shock index i -> shock[i+1] */
    xorq    %r14, %r14
    movq    -32(%rbp), %rax
    testq   %rax, %rax
    jz      hll_done
    movq    -24(%rbp), %rbx
    movq    -80(%rbp), %rax      /* c */
    /* shock[c] = shock array index (c)+1 ; shock[c+1] = index (c+1)+1 = c+2 */
    leaq    1(%rax), %rcx
    movq    (%rbx,%rcx,8), %rdx   /* shock[c+1] -> shock for cell c */
    leaq    2(%rax), %rsi
    movq    (%rbx,%rsi,8), %rsi   /* shock[c+2] -> shock for cell c+1 */
    orq     %rsi, %rdx
    testq   %rdx, %rdx
    setnz   %r14b
    movzbq  %r14b, %r14
hll_done:

    movq    %r8, -488(%rbp)   /* a */
    movq    %r9, -496(%rbp)   /* b */
    movq    %r11, -504(%rbp)  /* F */
    movq    %r14, -512(%rbp)  /* hll flag */

    /* ---- inline riemann(prevp, qm, hll, tiny, F) ---- */
    movsd   -160(%rbp), %xmm0    /* rL */
    movsd   -160+32(%rbp), %xmm2 /* pL */
    movsd   -480(%rbp), %xmm3    /* rR */
    movsd   -480+32(%rbp), %xmm5 /* pR */

    movsd   -48(%rbp), %xmm6     /* tiny */

    xorpd   %xmm7, %xmm7
    xor     %eax, %eax
    comisd  %xmm6, %xmm0
    jae     rchk1
    comisd  %xmm7, %xmm0
    jbe     rchk1
    movl    $1, %eax
rchk1:
    comisd  %xmm6, %xmm3
    jae     rchk2
    comisd  %xmm7, %xmm3
    jbe     rchk2
    movl    $1, %eax
rchk2:
    comisd  %xmm6, %xmm2
    jae     rchk3
    comisd  %xmm7, %xmm2
    jbe     rchk3
    movl    $1, %eax
rchk3:
    comisd  %xmm6, %xmm5
    jae     rchk4
    comisd  %xmm7, %xmm5
    jbe     rchk4
    movl    $1, %eax
rchk4:
    testl   %eax, %eax
    jz      riemann_normal
    movq    -504(%rbp), %r11
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end

riemann_normal:
    movsd   -160(%rbp), %xmm0
    movsd   -160+8(%rbp), %xmm1
    movsd   -160+16(%rbp), %xmm8
    movsd   -160+24(%rbp), %xmm9
    movsd   -160+32(%rbp), %xmm2
    movsd   -160+40(%rbp), %xmm10
    movsd   -160+48(%rbp), %xmm11

    movsd   -480(%rbp), %xmm3
    movsd   -480+8(%rbp), %xmm4
    movsd   -480+16(%rbp), %xmm12
    movsd   -480+24(%rbp), %xmm13
    movsd   -480+32(%rbp), %xmm5
    movsd   -480+40(%rbp), %xmm14
    movsd   -480+48(%rbp), %xmm15

    movsd   %xmm0, -520(%rbp)  /* rL */
    movsd   %xmm1, -528(%rbp)  /* uL */
    movsd   %xmm8, -536(%rbp)  /* vL */
    movsd   %xmm9, -544(%rbp)  /* wL */
    movsd   %xmm2, -552(%rbp)  /* pL */
    movsd   %xmm10, -560(%rbp) /* gamcL */
    movsd   %xmm11, -568(%rbp) /* rhoeL */
    movsd   %xmm3, -576(%rbp)  /* rR */
    movsd   %xmm4, -584(%rbp)  /* uR */
    movsd   %xmm12, -592(%rbp) /* vR */
    movsd   %xmm13, -600(%rbp) /* wR */
    movsd   %xmm5, -608(%rbp)  /* pR */
    movsd   %xmm14, -616(%rbp) /* gamcR */
    movsd   %xmm15, -624(%rbp) /* rhoeR */

    movsd   -560(%rbp), %xmm0
    mulsd   -552(%rbp), %xmm0
    divsd   -520(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -632(%rbp)  /* cL */

    movsd   -616(%rbp), %xmm0
    mulsd   -608(%rbp), %xmm0
    divsd   -576(%rbp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, -640(%rbp)  /* cR */

    movsd   -528(%rbp), %xmm0
    subsd   -632(%rbp), %xmm0
    movsd   -584(%rbp), %xmm1
    subsd   -640(%rbp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -648(%rbp)  /* SL */

    movsd   -528(%rbp), %xmm0
    addsd   -632(%rbp), %xmm0
    movsd   -584(%rbp), %xmm1
    addsd   -640(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -656(%rbp)  /* SR */

    movsd   -528(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -536(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -544(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -664(%rbp)  /* u2L */

    movsd   -584(%rbp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   -592(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   -600(%rbp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -672(%rbp)  /* u2R */

    movsd   -520(%rbp), %xmm0
    movsd   %xmm0, -680(%rbp)       /* UL0 */
    movsd   -520(%rbp), %xmm0
    mulsd   -528(%rbp), %xmm0
    movsd   %xmm0, -688(%rbp)       /* UL1 */
    movsd   -520(%rbp), %xmm0
    mulsd   -536(%rbp), %xmm0
    movsd   %xmm0, -696(%rbp)       /* UL2 */
    movsd   -520(%rbp), %xmm0
    mulsd   -544(%rbp), %xmm0
    movsd   %xmm0, -704(%rbp)       /* UL3 */
    movsd   -664(%rbp), %xmm0
    mulsd   .Lc05(%rip), %xmm0
    mulsd   -520(%rbp), %xmm0
    addsd   -568(%rbp), %xmm0
    movsd   %xmm0, -712(%rbp)       /* UL4 */

    movsd   -576(%rbp), %xmm0
    movsd   %xmm0, -720(%rbp)       /* UR0 */
    movsd   -576(%rbp), %xmm0
    mulsd   -584(%rbp), %xmm0
    movsd   %xmm0, -728(%rbp)       /* UR1 */
    movsd   -576(%rbp), %xmm0
    mulsd   -592(%rbp), %xmm0
    movsd   %xmm0, -736(%rbp)       /* UR2 */
    movsd   -576(%rbp), %xmm0
    mulsd   -600(%rbp), %xmm0
    movsd   %xmm0, -744(%rbp)       /* UR3 */
    movsd   -672(%rbp), %xmm0
    mulsd   .Lc05(%rip), %xmm0
    mulsd   -576(%rbp), %xmm0
    addsd   -624(%rbp), %xmm0
    movsd   %xmm0, -752(%rbp)       /* UR4 */

    movsd   -520(%rbp), %xmm0
    mulsd   -528(%rbp), %xmm0
    movsd   %xmm0, -760(%rbp)      /* FL0 */
    movsd   %xmm0, %xmm1
    mulsd   -528(%rbp), %xmm1
    addsd   -552(%rbp), %xmm1
    movsd   %xmm1, -768(%rbp)      /* FL1 */
    movsd   -760(%rbp), %xmm1
    mulsd   -536(%rbp), %xmm1
    movsd   %xmm1, -776(%rbp)      /* FL2 */
    movsd   -760(%rbp), %xmm1
    mulsd   -544(%rbp), %xmm1
    movsd   %xmm1, -784(%rbp)      /* FL3 */
    movsd   -712(%rbp), %xmm1
    addsd   -552(%rbp), %xmm1
    mulsd   -528(%rbp), %xmm1
    movsd   %xmm1, -792(%rbp)      /* FL4 */

    movsd   -576(%rbp), %xmm0
    mulsd   -584(%rbp), %xmm0
    movsd   %xmm0, -800(%rbp)      /* FR0 */
    movsd   %xmm0, %xmm1
    mulsd   -584(%rbp), %xmm1
    addsd   -608(%rbp), %xmm1
    movsd   %xmm1, -808(%rbp)      /* FR1 */
    movsd   -800(%rbp), %xmm1
    mulsd   -592(%rbp), %xmm1
    movsd   %xmm1, -816(%rbp)      /* FR2 */
    movsd   -800(%rbp), %xmm1
    mulsd   -600(%rbp), %xmm1
    movsd   %xmm1, -824(%rbp)      /* FR3 */
    movsd   -752(%rbp), %xmm1
    addsd   -608(%rbp), %xmm1
    mulsd   -584(%rbp), %xmm1
    movsd   %xmm1, -832(%rbp)      /* FR4 */

    movq    -512(%rbp), %rax
    testq   %rax, %rax
    jz      riemann_hllc

    /* HLL path */
    movsd   -648(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      hll_useFL
    movsd   -656(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      hll_useFR
    jmp     hll_mix
hll_useFL:
    movq    -504(%rbp), %r11
    movsd   -760(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -768(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -776(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -784(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -792(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hll_useFR:
    movq    -504(%rbp), %r11
    movsd   -800(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -808(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -816(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -824(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -832(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hll_mix:
    movq    -504(%rbp), %r11
    movsd   -656(%rbp), %xmm9   /* SR */
    movsd   -648(%rbp), %xmm10  /* SL */
    movsd   %xmm9, %xmm11
    subsd   %xmm10, %xmm11      /* SR-SL */
    movsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm12      /* SR*SL */
    xorq    %rcx, %rcx
hll_mix_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   -760(%rbp,%rdx), %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -800(%rbp,%rdx), %xmm1
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0
    movsd   -720(%rbp,%rdx), %xmm2
    movsd   -680(%rbp,%rdx), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm11, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hll_mix_loop

riemann_hllc:
    movsd   -648(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_notSL
    movq    -504(%rbp), %r11
    movsd   -760(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -768(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -776(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -784(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -792(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     riemann_end
hllc_notSL:
    movsd   -656(%rbp), %xmm0
    subsd   -584(%rbp), %xmm0
    movsd   -576(%rbp), %xmm1
    mulsd   -584(%rbp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   -648(%rbp), %xmm2
    subsd   -528(%rbp), %xmm2
    movsd   -520(%rbp), %xmm3
    mulsd   -528(%rbp), %xmm3
    mulsd   %xmm2, %xmm3
    subsd   %xmm3, %xmm1
    addsd   -552(%rbp), %xmm1
    subsd   -608(%rbp), %xmm1
    movsd   %xmm1, -840(%rbp)

    movsd   -656(%rbp), %xmm0
    subsd   -584(%rbp), %xmm0
    mulsd   -576(%rbp), %xmm0
    movsd   -648(%rbp), %xmm1
    subsd   -528(%rbp), %xmm1
    mulsd   -520(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, -848(%rbp)

    movsd   -840(%rbp), %xmm0
    divsd   -848(%rbp), %xmm0
    movsd   %xmm0, -856(%rbp)      /* qs */

    movsd   -648(%rbp), %xmm0
    subsd   -528(%rbp), %xmm0
    movsd   %xmm0, -864(%rbp)      /* nL */
    movsd   -648(%rbp), %xmm0
    subsd   -856(%rbp), %xmm0
    movsd   %xmm0, -872(%rbp)      /* dL */
    movsd   -656(%rbp), %xmm0
    subsd   -584(%rbp), %xmm0
    movsd   %xmm0, -880(%rbp)      /* nR */
    movsd   -656(%rbp), %xmm0
    subsd   -856(%rbp), %xmm0
    movsd   %xmm0, -888(%rbp)      /* dR */

    movsd   -856(%rbp), %xmm0
    subsd   -528(%rbp), %xmm0
    mulsd   -864(%rbp), %xmm0
    mulsd   -520(%rbp), %xmm0
    addsd   -552(%rbp), %xmm0
    movsd   %xmm0, -896(%rbp)      /* ps */

    movsd   -856(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_qsneg

    movsd   -648(%rbp), %xmm0
    movsd   %xmm0, -904(%rbp)      /* S */
    movsd   -680(%rbp), %xmm0
    mulsd   -864(%rbp), %xmm0
    divsd   -872(%rbp), %xmm0
    movsd   %xmm0, -912(%rbp)      /* US0 */
    movsd   %xmm0, %xmm1
    mulsd   -856(%rbp), %xmm1
    movsd   %xmm1, -920(%rbp)      /* US1 */
    movsd   -696(%rbp), %xmm0
    mulsd   -864(%rbp), %xmm0
    divsd   -872(%rbp), %xmm0
    movsd   %xmm0, -928(%rbp)      /* US2 */
    movsd   -704(%rbp), %xmm0
    mulsd   -864(%rbp), %xmm0
    divsd   -872(%rbp), %xmm0
    movsd   %xmm0, -936(%rbp)      /* US3 */
    movsd   -712(%rbp), %xmm0
    mulsd   -864(%rbp), %xmm0
    divsd   -872(%rbp), %xmm0
    movsd   -896(%rbp), %xmm1
    mulsd   -856(%rbp), %xmm1
    movsd   -552(%rbp), %xmm2
    mulsd   -528(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   -872(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -944(%rbp)      /* US4 */

    movq    -504(%rbp), %r11
    movsd   -904(%rbp), %xmm9
    xorq    %rcx, %rcx
hllc_L_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   -912(%rbp,%rdx), %xmm0
    movsd   -680(%rbp,%rdx), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -760(%rbp,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hllc_L_loop

hllc_qsneg:
    movsd   -656(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      hllc_use_FR_only

    movsd   -656(%rbp), %xmm0
    movsd   %xmm0, -904(%rbp)
    movsd   -720(%rbp), %xmm0
    mulsd   -880(%rbp), %xmm0
    divsd   -888(%rbp), %xmm0
    movsd   %xmm0, -912(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   -856(%rbp), %xmm1
    movsd   %xmm1, -920(%rbp)
    movsd   -736(%rbp), %xmm0
    mulsd   -880(%rbp), %xmm0
    divsd   -888(%rbp), %xmm0
    movsd   %xmm0, -928(%rbp)
    movsd   -744(%rbp), %xmm0
    mulsd   -880(%rbp), %xmm0
    divsd   -888(%rbp), %xmm0
    movsd   %xmm0, -936(%rbp)
    movsd   -752(%rbp), %xmm0
    mulsd   -880(%rbp), %xmm0
    divsd   -888(%rbp), %xmm0
    movsd   -896(%rbp), %xmm1
    mulsd   -856(%rbp), %xmm1
    movsd   -608(%rbp), %xmm2
    mulsd   -584(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   -888(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -944(%rbp)

    movq    -504(%rbp), %r11
    movsd   -904(%rbp), %xmm9
    xorq    %rcx, %rcx
hllc_R_loop:
    cmpq    $5, %rcx
    jge     riemann_end
    movq    %rcx, %rdx
    imulq   $8, %rdx, %rdx
    movsd   -912(%rbp,%rdx), %xmm0
    movsd   -720(%rbp,%rdx), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   -800(%rbp,%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rdx)
    incq    %rcx
    jmp     hllc_R_loop

hllc_use_FR_only:
    movq    -504(%rbp), %r11
    movsd   -800(%rbp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   -808(%rbp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   -816(%rbp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   -824(%rbp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   -832(%rbp), %xmm0
    movsd   %xmm0, 32(%r11)

riemann_end:
    /* ---- viscosity addition ---- */
    movq    -488(%rbp), %r8    /* a */
    movq    -496(%rbp), %r9    /* b */
    movq    -504(%rbp), %r11   /* F */

    movsd   Q_VELX(%r9), %xmm0
    movsd   Q_VELX(%r8), %xmm1
    subsd   %xmm1, %xmm0        /* b-a */
    xorpd   %xmm2, %xmm2
    subsd   %xmm0, %xmm2        /* d = -(b-a) */
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   -72(%rbp), %xmm4    /* cvisc */
    mulsd   %xmm2, %xmm4        /* avisc */

    movsd   Q_VELX(%r8), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   Q_VELY(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   Q_VELZ(%r8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc05(%rip), %xmm5
    mulsd   Q_DENS(%r8), %xmm5
    addsd   Q_RHOE(%r8), %xmm5
    movsd   %xmm5, -952(%rbp)   /* ea */

    movsd   Q_VELX(%r9), %xmm5
    mulsd   %xmm5, %xmm5
    movsd   Q_VELY(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movsd   Q_VELZ(%r9), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc05(%rip), %xmm5
    mulsd   Q_DENS(%r9), %xmm5
    addsd   Q_RHOE(%r9), %xmm5
    movsd   %xmm5, -960(%rbp)   /* eb */

    movsd   Q_DENS(%r8), %xmm5
    subsd   Q_DENS(%r9), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   (%r11), %xmm5
    movsd   %xmm5, (%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELX(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELX(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   8(%r11), %xmm5
    movsd   %xmm5, 8(%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELY(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELY(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   16(%r11), %xmm5
    movsd   %xmm5, 16(%r11)

    movsd   Q_DENS(%r8), %xmm5
    mulsd   Q_VELZ(%r8), %xmm5
    movsd   Q_DENS(%r9), %xmm6
    mulsd   Q_VELZ(%r9), %xmm6
    subsd   %xmm6, %xmm5
    mulsd   %xmm4, %xmm5
    addsd   24(%r11), %xmm5
    movsd   %xmm5, 24(%r11)

    movsd   -952(%rbp), %xmm5
    subsd   -960(%rbp), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   32(%r11), %xmm5
    movsd   %xmm5, 32(%r11)

skip_face:
    /* prevp[v] = qp[v] for v=0..6 */
    movq    $0, %rcx
copy_prevp:
    cmpq    $7, %rcx
    jge     copy_prevp_done
    movq    %rcx, %rax
    imulq   $8, %rax, %rax
    movsd   -400(%rbp,%rax), %xmm0
    movsd   %xmm0, -160(%rbp,%rax)
    incq    %rcx
    jmp     copy_prevp
copy_prevp_done:

    incq    -80(%rbp)
    jmp     faceflux_loop

faceflux_done:
    add     $FR_SIZE, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size spark_faceflux, .-spark_faceflux

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
.Lone:      .double 1.0
.Leps99:    .double 1e-99
.Lc085:     .double 0.85
.Lc075:     .double 0.75
.Lc050:     .double 0.5
.Lc010:     .double 0.10
.Lc4:       .double 4.0
.Lc3:       .double 3.0
.L13_12:    .double 1.0833333333333333
.Lc025:     .double 0.25
.Lc1e_36:   .double 1e-36
.Lc0_1:     .double 0.1
.Lc0_6:     .double 0.6
.Lc0_3:     .double 0.3
.Lc2_6:     .double 0.3333333333333333
.Lcm7_6:    .double -1.1666666666666667
.Lc11_6:    .double 1.8333333333333333
.Lcm1_6:    .double -0.16666666666666666
.Lc5_6:     .double 0.8333333333333334
.Lc05:      .double 0.5
