/* spark_riemann: HLLC/HLL Riemann solver, x86-64 SysV, AT&T syntax */
.text
.globl spark_riemann
.type spark_riemann,@function

/*
void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
                    long hybrid, double tiny, double *flux)

rdi = n
rsi = qm
rdx = qp
rcx = shock
r8  = hybrid
xmm0 = tiny
r9  = flux
*/

spark_riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp          /* align stack (6 pushes=48, +8=56, need 16-aligned after call; we don't call) */

    /* save args */
    movq    %rdi, %r10        /* n */
    movq    %rsi, %r11        /* qm */
    movq    %rdx, %r12        /* qp */
    movq    %rcx, %r13        /* shock */
    movq    %r8,  %r14        /* hybrid */
    movq    %r9,  %r15        /* flux */
    movsd   %xmm0, 8(%rsp)    /* tiny saved on stack */

    xorq    %rbp, %rbp        /* f = 0 */

.Lloop:
    cmpq    %r10, %rbp
    jg      .Ldone

    /* L = qp + 7*f ; R = qm + 7*(f+1) */
    movq    %rbp, %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rbx   /* rbx = L pointer */

    movq    %rbp, %rax
    incq    %rax
    imulq   $7, %rax, %rax
    leaq    (%r11,%rax,8), %r9    /* r9 = R pointer */

    /* F = flux + 5*f */
    movq    %rbp, %rax
    imulq   $5, %rax, %rax
    leaq    (%r15,%rax,8), %rcx   /* rcx = F pointer */

    /* load scalars */
    movsd   (%rbx), %xmm1    /* rL */
    movsd   8(%rbx), %xmm2   /* uL */
    movsd   32(%rbx), %xmm3  /* pL */
    movsd   (%r9), %xmm4     /* rR */
    movsd   8(%r9), %xmm5    /* uR */
    movsd   32(%r9), %xmm6   /* pR */

    movsd   8(%rsp), %xmm0   /* tiny */

    /* check tiny conditions: (v<tiny && v>0) for rL,rR,pL,pR */
    xorpd   %xmm15, %xmm15   /* zero */

    movsd   %xmm1, %xmm7
    cmpltsd %xmm0, %xmm7      /* xmm7 = rL < tiny ? allones : 0 */
    movsd   %xmm1, %xmm8
    cmpltsd %xmm15, %xmm8
    cmpeqsd %xmm15, %xmm8     /* not( rL<0 ) i.e. rL>=0 - but need rL>0 */
    movsd   %xmm1, %xmm9
    cmpnlesd %xmm15, %xmm9    /* xmm9 = rL > 0 */
    andpd   %xmm9, %xmm7      /* rL<tiny && rL>0 */
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    movsd   %xmm4, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm4, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    movsd   %xmm3, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm3, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    movsd   %xmm6, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm6, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    jmp     .Lcompute

.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lcompute:
    /* cL = sqrt(gamL*pL/rL), cR = sqrt(gamR*pR/rR) */
    movsd   40(%rbx), %xmm7   /* gamL */
    mulsd   %xmm3, %xmm7      /* gamL*pL */
    divsd   %xmm1, %xmm7      /* /rL */
    sqrtsd  %xmm7, %xmm7      /* cL */
    movsd   %xmm7, 16(%rsp)   /* cL saved */

    movsd   40(%r9), %xmm8    /* gamR */
    mulsd   %xmm6, %xmm8
    divsd   %xmm4, %xmm8
    sqrtsd  %xmm8, %xmm8      /* cR */
    movsd   %xmm8, 24(%rsp)   /* cR saved */

    /* SL = min(uL-cL, uR-cR); SR = max(uL+cL, uR+cR) */
    movsd   %xmm2, %xmm9
    subsd   %xmm7, %xmm9      /* uL-cL */
    movsd   %xmm5, %xmm10
    subsd   %xmm8, %xmm10     /* uR-cR */
    movsd   %xmm9, %xmm11
    minsd   %xmm10, %xmm11    /* SL */
    movsd   %xmm11, 32(%rsp)  /* SL */

    movsd   %xmm2, %xmm9
    addsd   %xmm7, %xmm9      /* uL+cL */
    movsd   %xmm5, %xmm10
    addsd   %xmm8, %xmm10     /* uR+cR */
    movsd   %xmm9, %xmm11
    maxsd   %xmm10, %xmm11    /* SR */
    movsd   %xmm11, 40(%rsp)  /* SR */

    /* load vy,vz for L and R */
    movsd   16(%rbx), %xmm12  /* vyL */
    movsd   24(%rbx), %xmm13  /* vzL */
    movsd   16(%r9), %xmm14   /* vyR */
    movsd   24(%r9), %xmm15  /* vzR */

    /* u2L = uL^2+vyL^2+vzL^2 */
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm12, %xmm10
    mulsd   %xmm12, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm9     /* u2L */

    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm14, %xmm7
    mulsd   %xmm14, %xmm7
    addsd   %xmm7, %xmm10
    movsd   %xmm15, %xmm7
    mulsd   %xmm15, %xmm7
    addsd   %xmm7, %xmm10     /* u2R */

    /* UL[0..4], UR[0..4] -> store at 48(rsp)..  and 88(rsp).. */
    /* UL0=rL UL1=rL*uL UL2=rL*vyL UL3=rL*vzL UL4=0.5*rL*u2L+rhoeL */
    movsd   %xmm1, 48(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm12, %xmm7
    movsd   %xmm7, 64(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm13, %xmm7
    movsd   %xmm7, 72(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm9, %xmm7
    mulsd   .Lhalf(%rip), %xmm7
    movsd   48(%rbx), %xmm8   /* rhoeL */
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 80(%rsp)

    movsd   %xmm4, 88(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm7, 96(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm7, 104(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm15, %xmm7
    movsd   %xmm7, 112(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm10, %xmm7
    mulsd   .Lhalf(%rip), %xmm7
    movsd   48(%r9), %xmm8    /* rhoeR */
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 120(%rsp)

    /* FL: FL0=rL*uL, FL1=FL0*uL+pL, FL2=FL0*vyL, FL3=FL0*vzL, FL4=(UL4+pL)*uL */
    movsd   56(%rsp), %xmm7   /* FL0 = UL1 */
    movsd   %xmm7, 128(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm8, 136(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm12, %xmm8
    movsd   %xmm8, 144(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm13, %xmm8
    movsd   %xmm8, 152(%rsp)
    movsd   80(%rsp), %xmm8   /* UL4 */
    addsd   %xmm3, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, 160(%rsp)

    /* FR */
    movsd   96(%rsp), %xmm7   /* FR0 = UR1 */
    movsd   %xmm7, 168(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, 176(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm14, %xmm8
    movsd   %xmm8, 184(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm15, %xmm8
    movsd   %xmm8, 192(%rsp)
    movsd   120(%rsp), %xmm8  /* UR4 */
    addsd   %xmm6, %xmm8
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 200(%rsp)

    /* hybrid check */
    testq   %r14, %r14
    jz      .Lnohybrid
    movq    (%r13,%rbp,8), %rax     /* shock[f] */
    movq    8(%r13,%rbp,8), %rdx    /* shock[f+1] */
    orq     %rdx, %rax
    testq   %rax, %rax
    jz      .Lnohybrid

    /* hybrid path */
    movsd   32(%rsp), %xmm11  /* SL */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    jbe     .Lhyb_notSLpos
    /* SL>0: F=FL */
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext
.Lhyb_notSLpos:
    movsd   40(%rsp), %xmm11  /* SR */
    xorpd   %xmm0, %xmm0
    comisd  %xmm11, %xmm0
    jbe     .Lhyb_mid
    /* SR<0: F=FR */
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext
.Lhyb_mid:
    /* F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v]))/(SR-SL) */
    movsd   32(%rsp), %xmm11  /* SL */
    movsd   40(%rsp), %xmm12  /* SR */
    movsd   %xmm12, %xmm13
    subsd   %xmm11, %xmm13    /* SR-SL */
    movsd   %xmm12, %xmm14
    mulsd   %xmm11, %xmm14    /* SR*SL */
    xorq    %r8, %r8
.Lhyb_mid_loop:
    movsd   48(%rsp,%r8,8), %xmm0   /* UL[v] */
    movsd   88(%rsp,%r8,8), %xmm1   /* UR[v] */
    movsd   128(%rsp,%r8,8), %xmm2  /* FL[v] */
    movsd   168(%rsp,%r8,8), %xmm3  /* FR[v] */
    subsd   %xmm0, %xmm1       /* UR-UL */
    mulsd   %xmm14, %xmm1      /* SR*SL*(UR-UL) */
    movsd   %xmm12, %xmm4
    mulsd   %xmm2, %xmm4        /* SR*FL */
    movsd   %xmm11, %xmm5
    mulsd   %xmm3, %xmm5        /* SL*FR */
    subsd   %xmm5, %xmm4
    addsd   %xmm1, %xmm4
    divsd   %xmm13, %xmm4
    movsd   %xmm4, (%rcx,%r8,8)
    incq    %r8
    cmpq    $5, %r8
    jl      .Lhyb_mid_loop
    jmp     .Lnext

.Lnohybrid:
    movsd   32(%rsp), %xmm11  /* SL */
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    jb      .Lnotsl
    /* SL>=0: F=FL */
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext
.Lnotsl:
    /* compute qs */
    movsd   40(%rsp), %xmm12  /* SR */
    movsd   32(%rsp), %xmm11  /* SL */
    movsd   %xmm12, %xmm0
    subsd   %xmm5, %xmm0       /* SR-uR */
    movsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1        /* rR*uR*(SR-uR) */

    movsd   %xmm11, %xmm0
    subsd   %xmm2, %xmm0        /* SL-uL */
    movsd   %xmm1, %xmm14        /* save term1 */
    movsd   %xmm1, 208(%rsp)
    movsd   %xmm2, %xmm7
    mulsd   %xmm1, %xmm7         /* dummy to avoid reuse issues - not used */

    /* recompute cleanly using memory to be safe */
    movsd   40(%rsp), %xmm12   /* SR */
    movsd   32(%rsp), %xmm11   /* SL */
    movsd   %xmm12, %xmm0
    subsd   %xmm5, %xmm0        /* SR-uR */
    movsd   %xmm4, %xmm1
    mulsd   %xmm5, %xmm1
    mulsd   %xmm0, %xmm1         /* num1 = rR*uR*(SR-uR) */

    movsd   %xmm11, %xmm7
    subsd   %xmm2, %xmm7         /* SL-uL */
    movsd   %xmm1, 208(%rsp)
    movsd   %xmm7, %xmm13         /* SL-uL stored */

    movsd   %xmm1, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm2, %xmm9
    mulsd   %xmm13, %xmm9        /* num2 = rL*uL*(SL-uL) -- wait xmm3 is pL not rL */

    /* Need rL (xmm1 originally) and rR (xmm4) - but xmm1,xmm3 got overwritten.
       Reload from memory saved earlier: rL in xmm1 orig but overwritten.
       Use UL0/UR0 stored at 48(rsp)/88(rsp) as rL/rR to be safe. */
    movsd   48(%rsp), %xmm1     /* rL */
    movsd   88(%rsp), %xmm4     /* rR */
    movsd   8(%rbx), %xmm2      /* uL reload */
    movsd   8(%r9), %xmm5       /* uR reload */
    movsd   32(%rbx), %xmm3     /* pL reload */
    movsd   32(%r9), %xmm6      /* pR reload */

    movsd   40(%rsp), %xmm12    /* SR */
    movsd   32(%rsp), %xmm11    /* SL */

    movsd   %xmm12, %xmm0
    subsd   %xmm5, %xmm0         /* SR-uR */
    movsd   %xmm4, %xmm8
    mulsd   %xmm5, %xmm8
    mulsd   %xmm0, %xmm8          /* rR*uR*(SR-uR) */

    movsd   %xmm11, %xmm7
    subsd   %xmm2, %xmm7          /* SL-uL */
    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9
    mulsd   %xmm7, %xmm9           /* rL*uL*(SL-uL) */

    subsd   %xmm9, %xmm8           /* rR*uR*(SR-uR) - rL*uL*(SL-uL) */
    addsd   %xmm3, %xmm8           /* + pL */
    subsd   %xmm6, %xmm8           /* - pR  => numerator */

    movsd   %xmm4, %xmm10
    mulsd   %xmm0, %xmm10           /* rR*(SR-uR) */
    movsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14            /* rL*(SL-uL) */
    subsd   %xmm14, %xmm10           /* denominator */

    movsd   %xmm8, %xmm15
    divsd   %xmm10, %xmm15           /* qs */
    movsd   %xmm15, 216(%rsp)        /* save qs */

    /* nL = SL-uL (xmm7), dL = SL-qs, nR = SR-uR (xmm0), dR = SR-qs */
    movsd   %xmm11, %xmm12b_unused   /* placeholder not used */
.Lskip_label:
    movsd   %xmm11, %xmm8            /* SL */
    subsd   %xmm15, %xmm8             /* dL = SL-qs */
    movsd   %xmm8, 224(%rsp)

    movsd   40(%rsp), %xmm9          /* SR */
    movsd   %xmm9, %xmm12
    subsd   %xmm15, %xmm12             /* dR = SR-qs */
    movsd   %xmm12, 232(%rsp)

    movsd   %xmm7, 240(%rsp)   /* nL */
    movsd   %xmm0, 248(%rsp)   /* nR */

    /* ps = rL*nL*(qs-uL)+pL */
    movsd   %xmm15, %xmm13
    subsd   %xmm2, %xmm13       /* qs-uL */
    movsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14        /* rL*nL */
    mulsd   %xmm13, %xmm14       /* rL*nL*(qs-uL) */
    addsd   %xmm3, %xmm14        /* +pL = ps */
    movsd   %xmm14, 256(%rsp)   /* ps */

    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm15       /* qs vs 0 */
    jb      .Lqsneg

    /* qs>=0: use L star */
    movsd   240(%rsp), %xmm0    /* nL */
    movsd   224(%rsp), %xmm1    /* dL */
    movsd   48(%rsp), %xmm2     /* UL0=rL */
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2         /* US0 */
    movsd   %xmm2, 264(%rsp)
    movsd   %xmm2, %xmm3
    mulsd   %xmm15, %xmm3         /* US1 = US0*qs */
    movsd   %xmm3, 272(%rsp)
    movsd   64(%rsp), %xmm4      /* UL2 */
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4
    movsd   %xmm4, 280(%rsp)
    movsd   72(%rsp), %xmm5      /* UL3 */
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 288(%rsp)
    movsd   80(%rsp), %xmm6       /* UL4 */
    mulsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6          /* UL4*nL/dL */
    movsd   256(%rsp), %xmm7      /* ps */
    mulsd   %xmm15, %xmm7          /* ps*qs */
    movsd   32(%rbx), %xmm8        /* pL */
    movsd   8(%rbx), %xmm9         /* uL */
    mulsd   %xmm9, %xmm8            /* pL*uL */
    subsd   %xmm8, %xmm7            /* ps*qs - pL*uL */
    divsd   %xmm1, %xmm7            /* /dL */
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 296(%rsp)        /* US4 */

    movsd   32(%rsp), %xmm0         /* S=SL */
    movsd   %xmm0, 304(%rsp)
    /* U = UL base at 48(rsp), FF = FL base at 128(rsp) */
    movq    $48, %rax
    movq    $128, %rdx
    jmp     .Lstarfinish

.Lqsneg:
    movsd   40(%rsp), %xmm0         /* SR */
    xorpd   %xmm10, %xmm10
    comisd  %xmm0, %xmm10
    jbe     .Lstarright
    /* SR<0: F=FR */
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lstarright:
    /* SR>=0: use R star */
    movsd   248(%rsp), %xmm0    /* nR */
    movsd   232(%rsp), %xmm1    /* dR */
    movsd   88(%rsp), %xmm2     /* UR0=rR */
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2         /* US0 */
    movsd   %xmm2, 264(%rsp)
    movsd   216(%rsp), %xmm15    /* qs */
    movsd   %xmm2, %xmm3
    mulsd   %xmm15, %xmm3
    movsd   %xmm3, 272(%rsp)
    movsd   104(%rsp), %xmm4     /* UR2 */
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4
    movsd   %xmm4, 280(%rsp)
    movsd   112(%rsp), %xmm5     /* UR3 */
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 288(%rsp)
    movsd   120(%rsp), %xmm6     /* UR4 */
    mulsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    movsd   256(%rsp), %xmm7     /* ps */
    mulsd   %xmm15, %xmm7
    movsd   32(%r9), %xmm8        /* pR */
    movsd   8(%r9), %xmm9          /* uR */
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 296(%rsp)

    movsd   40(%rsp), %xmm0        /* S=SR */
    movsd   %xmm0, 304(%rsp)
    movq    $88, %rax
    movq    $168, %rdx

.Lstarfinish:
    /* F[v] = FF[v] + S*(US[v]-U[v]) for v=0..4 */
    movsd   304(%rsp), %xmm15       /* S */
    xorq    %r8, %r8
.Lstarloop:
    movsd   264(%rsp,%r8,8), %xmm0  /* US[v] */
    movsd   (%rsp,%rax,1,%r8,8), %xmm1  /* placeholder, fixed below */
    incq    %r8
    cmpq    $5, %r8
    jl      .Lstarloop
    jmp     .Lstarloop_fixed

.Lstarloop_fixed:
    xorq    %r8, %r8
.Lstarloop2:
    movsd   264(%rsp,%r8,8), %xmm0   /* US[v] */
    movq    %rax, %r14
    addq    %r8, %r14
    /* can't scale rax by 8 with addq of r8 (index), do manual: */
    jmp     .Lstarloop2_body
.Lstarloop2_body:
    leaq    (%rsp,%rax), %r14
    movsd   (%r14,%r8,8), %xmm1       /* U[v] */
    subsd   %xmm1, %xmm0                /* US[v]-U[v] */
    mulsd   %xmm15, %xmm0                /* S*(...) */
    leaq    (%rsp,%rdx), %r14
    movsd   (%r14,%r8,8), %xmm2         /* FF[v] */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%r8,8)
    incq    %r8
    cmpq    $5, %r8
    jl      .Lstarloop2_body
    jmp     .Lnext

.Lnext:
    incq    %rbp
    jmp     .Lloop

.Ldone:
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_riemann, .-spark_riemann

.section .rodata
.align 8
.Lhalf:
    .double 0.5
