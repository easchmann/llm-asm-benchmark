/* ni_faceflux - x86-64 (SysV), AT&T syntax, SSE2/AVX/AVX2 only.
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * Integer/pointer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid, r8=flux
 * FP args: xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---------------- scratch block offsets (base %rbx, 32B aligned) ------- */
        .set    OFF_PREVP, 0            /* 7 doubles */
        .set    OFF_QM,    56           /* 7 doubles */
        .set    OFF_QP,    112          /* 7 doubles */
        .set    OFF_UL,    168          /* 5 doubles */
        .set    OFF_UR,    208          /* 5 doubles */
        .set    OFF_FL,    248          /* 5 doubles */
        .set    OFF_FR,    288          /* 5 doubles */
        .set    OFF_US,    328          /* 5 doubles */
        .set    OFF_TINY,  368
        .set    OFF_SDENS, 376
        .set    OFF_SPRES, 384
        .set    OFF_CVISC, 392
        .set    OFF_FLUX,  400
        .set    OFF_NN,    408
        .set    OFF_Q,     416
        .set    OFF_SHOCK, 424
        .set    OFF_HYB,   432
        .set    OFF_F,     440
        .set    OFF_T,     448          /* 6 doubles of candidate temporaries */
        .set    OFF_SL,    544
        .set    OFF_SR,    552
        .set    OFF_CONT,  560
        .set    OFF_PSTAR, 568
        .set    OFF_FP,    576          /* current F pointer */
        .set    FRAMESZ,   640

/* component offsets within a 7-double primitive state */
        .set    DENS, 0
        .set    VELX, 8
        .set    VELY, 16
        .set    VELZ, 24
        .set    PRES, 32
        .set    GAMC, 40
        .set    RHOE, 48

ni_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $FRAMESZ, %rsp
        andq    $-32, %rsp
        movq    %rsp, %rbx

        movq    %r8,  OFF_FLUX(%rbx)            /* flux: 5th integer arg = r8 */
        movq    %rdi, OFF_NN(%rbx)
        movq    %rsi, OFF_Q(%rbx)
        movq    %rdx, OFF_SHOCK(%rbx)
        movq    %rcx, OFF_HYB(%rbx)
        vmovsd  %xmm0, OFF_TINY(%rbx)
        vmovsd  %xmm1, OFF_SDENS(%rbx)
        vmovsd  %xmm2, OFF_SPRES(%rbx)
        vmovsd  %xmm3, OFF_CVISC(%rbx)

        movq    $-1, %r12                       /* c = -1 */

/* ====================================================================== */
.Lcloop:
        /* %r13 = &Q(c,0) = q + 56*(c+3) */
        leaq    3(%r12), %rax
        imulq   $56, %rax, %rax
        addq    OFF_Q(%rbx), %rax
        movq    %rax, %r13

/* -------------------- f = flattening(q, c) ---------------------------- */
        vmovsd  56+PRES(%r13), %xmm0
        vsubsd  -56+PRES(%r13), %xmm0, %xmm0
        vandpd  .LCabs(%rip), %xmm0, %xmm0      /* dp */
        vmovsd  112+PRES(%r13), %xmm1
        vsubsd  -112+PRES(%r13), %xmm1, %xmm1
        vandpd  .LCabs(%rip), %xmm1, %xmm1      /* dp2 */
        vmovsd  .LC1em99(%rip), %xmm2
        vmaxsd  %xmm2, %xmm1, %xmm1             /* dp2 > 1e-99 ? dp2 : 1e-99 */
        vdivsd  %xmm1, %xmm0, %xmm4             /* b */
        vmovsd  GAMC(%r13), %xmm5
        vmulsd  PRES(%r13), %xmm5, %xmm5
        vdivsd  %xmm5, %xmm0, %xmm5             /* z */
        vmovsd  .LC085(%rip), %xmm6
        vsubsd  %xmm4, %xmm6, %xmm6
        vmulsd  .LC10(%rip), %xmm6, %xmm6       /* (0.85-b)/0.10 */
        vmovsd  .LCone(%rip), %xmm7
        vminsd  %xmm7, %xmm6, %xmm6
        vxorpd  %xmm8, %xmm8, %xmm8
        vmaxsd  %xmm8, %xmm6, %xmm6             /* a */
        vmovapd %xmm7, %xmm9                    /* f = 1.0 */
        vmovsd  56+VELX(%r13), %xmm10
        vcomisd VELX(%r13), %xmm10
        jae     .Lflat_done
        vmovsd  .LC075(%rip), %xmm11
        vsubsd  %xmm5, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm11, %xmm11          /* /0.50 */
        vminsd  %xmm7, %xmm11, %xmm11           /* fz */
        vmaxsd  %xmm11, %xmm6, %xmm9            /* f = max(a,fz) */
.Lflat_done:
        vminsd  .LCone(%rip), %xmm9, %xmm9
        vmovsd  %xmm9, OFF_F(%rbx)

/* -------------------- reconstruct(q, c, f, ...) ----------------------- */
        xorl    %r14d, %r14d                    /* v*8 */
.Lvloop:
        leaq    (%r13,%r14), %r15
        vmovsd  -112(%r15), %xmm0               /* s0 */
        vmovsd  -56(%r15), %xmm1                /* s1 */
        vmovsd  (%r15), %xmm2                   /* s2 */
        vmovsd  56(%r15), %xmm3                 /* s3 */
        vmovsd  112(%r15), %xmm4                /* s4 */

        /* cp1 = (2 s0 - 7 s1 + 11 s2)/6 -> T[0] */
        vaddsd  %xmm0, %xmm0, %xmm5
        vmovsd  .LC7(%rip), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmovsd  .LC11(%rip), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  .LCsixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, OFF_T+0(%rbx)

        /* cp2 = (-s1 + 5 s2 + 2 s3)/6 -> T[1] */
        vmovsd  .LC5(%rip), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmulsd  .LCsixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, OFF_T+8(%rbx)

        /* cp3 = (2 s2 + 5 s3 - s4)/6 -> T[2] */
        vmovsd  .LC5(%rip), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5
        vmulsd  .LCsixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, OFF_T+16(%rbx)

        /* cm1 = (-s0 + 5 s1 + 2 s2)/6 -> T[3] */
        vmovsd  .LC5(%rip), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vsubsd  %xmm0, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  .LCsixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, OFF_T+24(%rbx)

        /* cm2 = (2 s1 + 5 s2 - s3)/6 -> T[4] */
        vmovsd  .LC5(%rip), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5
        vmulsd  .LCsixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, OFF_T+32(%rbx)

        /* cm3 = (11 s2 - 7 s3 + 2 s4)/6 -> T[5] */
        vmovsd  .LC11(%rip), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vmovsd  .LC7(%rip), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  .LCsixth(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, OFF_T+40(%rbx)

        /* b1 = 13/12 t^2 + 1/4 u^2 ; t = s0-2s1+s2, u = s0-4s1+3s2 */
        vmovapd %xmm0, %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmovsd  .LC4(%rip), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vmovapd %xmm0, %xmm7
        vsubsd  %xmm6, %xmm7, %xmm7
        vmovsd  .LC3(%rip), %xmm6
        vmulsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LCquarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm5, %xmm5             /* b1 -> xmm5 */

        /* b2 ; t = s1-2s2+s3, u = s1-s3 */
        vmovapd %xmm1, %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LC1312(%rip), %xmm6, %xmm6
        vmovapd %xmm1, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LCquarter(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* b2 -> xmm6 */

        /* b3 ; t = s2-2s3+s4, u = 3s2-4s3+s4 */
        vmovapd %xmm2, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vsubsd  %xmm3, %xmm7, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC1312(%rip), %xmm7, %xmm7
        vmovsd  .LC3(%rip), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vmovsd  .LC4(%rip), %xmm9
        vmulsd  %xmm3, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LCquarter(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7             /* b3 -> xmm7 */

        /* tau = |b1 - b3| */
        vmovapd %xmm5, %xmm8
        vsubsd  %xmm7, %xmm8, %xmm8
        vandpd  .LCabs(%rip), %xmm8, %xmm8      /* tau */

        vmovsd  .LCeps(%rip), %xmm9             /* 1e-36 */
        vmovsd  .LCone(%rip), %xmm10

        vaddsd  %xmm9, %xmm5, %xmm5
        vdivsd  %xmm5, %xmm8, %xmm5
        vaddsd  %xmm10, %xmm5, %xmm5            /* b1' */
        vaddsd  %xmm9, %xmm6, %xmm6
        vdivsd  %xmm6, %xmm8, %xmm6
        vaddsd  %xmm10, %xmm6, %xmm6            /* b2' */
        vaddsd  %xmm9, %xmm7, %xmm7
        vdivsd  %xmm7, %xmm8, %xmm7
        vaddsd  %xmm10, %xmm7, %xmm7            /* b3' */

        /* ---- up : w = (.1 b1, .6 b2, .3 b3) ---- */
        vmulsd  .LCp1(%rip), %xmm5, %xmm8       /* w1 */
        vmulsd  .LCp6(%rip), %xmm6, %xmm9       /* w2 */
        vmulsd  .LCp3(%rip), %xmm7, %xmm10      /* w3 */
        vaddsd  %xmm9, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11          /* sum */
        vdivsd  %xmm11, %xmm8, %xmm8
        vdivsd  %xmm11, %xmm9, %xmm9
        vdivsd  %xmm11, %xmm10, %xmm10
        vmulsd  OFF_T+0(%rbx), %xmm8, %xmm8
        vmulsd  OFF_T+8(%rbx), %xmm9, %xmm9
        vmulsd  OFF_T+16(%rbx), %xmm10, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm10, %xmm8, %xmm8            /* up -> xmm8 */

        /* ---- um : w = (.3 b1, .6 b2, .1 b3) ---- */
        vmulsd  .LCp3(%rip), %xmm5, %xmm9       /* w1 */
        vmulsd  .LCp6(%rip), %xmm6, %xmm10      /* w2 */
        vmulsd  .LCp1(%rip), %xmm7, %xmm11      /* w3 */
        vaddsd  %xmm10, %xmm9, %xmm12
        vaddsd  %xmm11, %xmm12, %xmm12          /* sum */
        vdivsd  %xmm12, %xmm9, %xmm9
        vdivsd  %xmm12, %xmm10, %xmm10
        vdivsd  %xmm12, %xmm11, %xmm11
        vmulsd  OFF_T+24(%rbx), %xmm9, %xmm9
        vmulsd  OFF_T+32(%rbx), %xmm10, %xmm10
        vmulsd  OFF_T+40(%rbx), %xmm11, %xmm11
        vaddsd  %xmm10, %xmm9, %xmm9
        vaddsd  %xmm11, %xmm9, %xmm9            /* um -> xmm9 */

        /* flatten: x = f*x + (1-f)*s2 */
        vmovsd  OFF_F(%rbx), %xmm12             /* f */
        vmovsd  .LCone(%rip), %xmm13
        vsubsd  %xmm12, %xmm13, %xmm13          /* 1-f */
        vmulsd  %xmm2, %xmm13, %xmm13           /* (1-f)*s2 */
        vmulsd  %xmm12, %xmm9, %xmm9
        vaddsd  %xmm13, %xmm9, %xmm9            /* um */
        vmulsd  %xmm12, %xmm8, %xmm8
        vaddsd  %xmm13, %xmm8, %xmm8            /* up */

        /* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
        vmovapd %xmm8, %xmm14
        vsubsd  %xmm2, %xmm14, %xmm14
        vmovapd %xmm2, %xmm15
        vsubsd  %xmm9, %xmm15, %xmm15
        vmulsd  %xmm15, %xmm14, %xmm14
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm14
        ja      .Lno_clamp
        vmovapd %xmm2, %xmm8
        vmovapd %xmm2, %xmm9
.Lno_clamp:
        vmovsd  %xmm9, OFF_QM(%rbx,%r14)
        vmovsd  %xmm8, OFF_QP(%rbx,%r14)

        addq    $8, %r14
        cmpq    $56, %r14
        jne     .Lvloop

        /* floors on density and pressure */
        vmovsd  OFF_SDENS(%rbx), %xmm0
        vmovsd  OFF_SPRES(%rbx), %xmm1
        vmovsd  OFF_QM+DENS(%rbx), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, OFF_QM+DENS(%rbx)
        vmovsd  OFF_QM+PRES(%rbx), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, OFF_QM+PRES(%rbx)
        vmovsd  OFF_QP+DENS(%rbx), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, OFF_QP+DENS(%rbx)
        vmovsd  OFF_QP+PRES(%rbx), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, OFF_QP+PRES(%rbx)

/* -------------------- if (c >= 0) solve the face ---------------------- */
        testq   %r12, %r12
        js      .Lshift

        /* F = flux + 5*c */
        movq    %r12, %rax
        imulq   $40, %rax, %rax
        addq    OFF_FLUX(%rbx), %rax
        movq    %rax, OFF_FP(%rbx)

        /* hll = hybrid && (shock[c] || shock[c+1]) */
        xorl    %r15d, %r15d
        cmpq    $0, OFF_HYB(%rbx)
        je      .Lhll_set
        movq    OFF_SHOCK(%rbx), %rax
        cmpq    $0, (%rax,%r12,8)
        jne     .Lhll_one
        cmpq    $0, 8(%rax,%r12,8)
        je      .Lhll_set
.Lhll_one:
        movl    $1, %r15d
.Lhll_set:

/* ---- riemann(prevp, qm, %r15, tiny, F) ---- */
        leaq    OFF_PREVP(%rbx), %rsi           /* L */
        leaq    OFF_QM(%rbx), %rdi              /* R */

        /* m = min(L.d, R.d, L.p, R.p) ; if (m < tiny) F = 0 */
        vmovsd  DENS(%rsi), %xmm0
        vminsd  DENS(%rdi), %xmm0, %xmm0
        vminsd  PRES(%rsi), %xmm0, %xmm0
        vminsd  PRES(%rdi), %xmm0, %xmm0
        vcomisd OFF_TINY(%rbx), %xmm0
        jae     .Lrie_go
        movq    OFF_FP(%rbx), %rax
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rax)
        vmovsd  %xmm0, 8(%rax)
        vmovsd  %xmm0, 16(%rax)
        vmovsd  %xmm0, 24(%rax)
        vmovsd  %xmm0, 32(%rax)
        jmp     .Lvisc

.Lrie_go:
        /* al, ar */
        vmovsd  GAMC(%rsi), %xmm0
        vmulsd  PRES(%rsi), %xmm0, %xmm0
        vdivsd  DENS(%rsi), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0             /* al */
        vmovsd  GAMC(%rdi), %xmm1
        vmulsd  PRES(%rdi), %xmm1, %xmm1
        vdivsd  DENS(%rdi), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1             /* ar */

        vmovsd  VELX(%rsi), %xmm2
        vmovsd  VELX(%rdi), %xmm3
        vsubsd  %xmm0, %xmm2, %xmm4             /* uL-al */
        vsubsd  %xmm1, %xmm3, %xmm5             /* uR-ar */
        vminsd  %xmm5, %xmm4, %xmm4             /* sl */
        vmovsd  %xmm4, OFF_SL(%rbx)
        vaddsd  %xmm0, %xmm2, %xmm6             /* uL+al */
        vaddsd  %xmm1, %xmm3, %xmm7             /* uR+ar */
        vmaxsd  %xmm7, %xmm6, %xmm6             /* sr */
        vmovsd  %xmm6, OFF_SR(%rbx)

        /* cons(L, ul) ; phys(L, ul, fl) */
        movq    %rsi, %r8
        leaq    OFF_UL(%rbx), %r9
        leaq    OFF_FL(%rbx), %r10
        xorl    %r11d, %r11d
        jmp     .Lcp_body
.Lcp_ret_L:
        /* cons(R, ur) ; phys(R, ur, fr) */
        movq    %rdi, %r8
        leaq    OFF_UR(%rbx), %r9
        leaq    OFF_FR(%rbx), %r10
        movl    $1, %r11d
        jmp     .Lcp_body
.Lcp_ret_R:

        testl   %r15d, %r15d
        jne     .Lhll

/* ---------------- HLLC branch ---------------- */
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  OFF_SL(%rbx), %xmm4
        vcomisd %xmm15, %xmm4
        jae     .Lcopy_fl                       /* sl >= 0 */
        vmovsd  OFF_SR(%rbx), %xmm6
        vcomisd %xmm15, %xmm6
        jb      .Lcopy_fr                       /* sr < 0 */

        /* lm = L.d*(sl - L.u) ; rm = R.d*(sr - R.u) */
        vmovsd  OFF_SL(%rbx), %xmm4
        vsubsd  VELX(%rsi), %xmm4, %xmm0
        vmulsd  DENS(%rsi), %xmm0, %xmm0        /* lm */
        vmovsd  OFF_SR(%rbx), %xmm6
        vsubsd  VELX(%rdi), %xmm6, %xmm1
        vmulsd  DENS(%rdi), %xmm1, %xmm1        /* rm */
        /* contact = (rm*R.u - lm*L.u + L.p - R.p)/(rm - lm) */
        vmulsd  VELX(%rdi), %xmm1, %xmm2
        vmulsd  VELX(%rsi), %xmm0, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  PRES(%rsi), %xmm2, %xmm2
        vsubsd  PRES(%rdi), %xmm2, %xmm2
        vmovapd %xmm1, %xmm3
        vsubsd  %xmm0, %xmm3, %xmm3
        vdivsd  %xmm3, %xmm2, %xmm2             /* contact */
        vmovsd  %xmm2, OFF_CONT(%rbx)
        /* pstar = lm*(contact - L.u) + L.p */
        vmovapd %xmm2, %xmm3
        vsubsd  VELX(%rsi), %xmm3, %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  PRES(%rsi), %xmm3, %xmm3
        vmovsd  %xmm3, OFF_PSTAR(%rbx)

        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm2
        jb      .Lstar_right

        /* ---- left star state ---- */
        movq    %rsi, %r8                       /* q = L */
        leaq    OFF_UL(%rbx), %r9               /* u = ul */
        vmovsd  OFF_SL(%rbx), %xmm14            /* bound = sl */
        leaq    OFF_FL(%rbx), %r10              /* base flux = fl */
        jmp     .Lstar_common
.Lstar_right:
        movq    %rdi, %r8                       /* q = R */
        leaq    OFF_UR(%rbx), %r9               /* u = ur */
        vmovsd  OFF_SR(%rbx), %xmm14            /* bound = sr */
        leaq    OFF_FR(%rbx), %r10
.Lstar_common:
        /* numer = bound - un ; denom = bound - contact */
        vmovsd  VELX(%r8), %xmm0
        vmovapd %xmm14, %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1             /* numer */
        vmovapd %xmm14, %xmm2
        vsubsd  OFF_CONT(%rbx), %xmm2, %xmm2    /* denom */
        vmovsd  OFF_CONT(%rbx), %xmm3           /* contact */

        /* us0 = q.d*numer/denom */
        vmovsd  DENS(%r8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vdivsd  %xmm2, %xmm4, %xmm4             /* us0 */
        /* us2, us3 */
        vmovsd  16(%r9), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vdivsd  %xmm2, %xmm5, %xmm5             /* us2 */
        vmovsd  24(%r9), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vdivsd  %xmm2, %xmm6, %xmm6             /* us3 */
        /* us1 = us0*contact */
        vmovapd %xmm4, %xmm7
        vmulsd  %xmm3, %xmm7, %xmm7             /* us1 */
        /* us4 = (u4*numer + pstar*contact - q.p*un)/denom */
        vmovsd  32(%r9), %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vmovsd  OFF_PSTAR(%rbx), %xmm9
        vmulsd  %xmm3, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  PRES(%r8), %xmm9
        vmulsd  %xmm0, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vdivsd  %xmm2, %xmm8, %xmm8             /* us4 */

        /* F[v] = base[v] + bound*(us[v] - u[v]) */
        movq    OFF_FP(%rbx), %rax
        vsubsd  0(%r9), %xmm4, %xmm4
        vmulsd  %xmm14, %xmm4, %xmm4
        vaddsd  0(%r10), %xmm4, %xmm4
        vmovsd  %xmm4, 0(%rax)
        vsubsd  8(%r9), %xmm7, %xmm7
        vmulsd  %xmm14, %xmm7, %xmm7
        vaddsd  8(%r10), %xmm7, %xmm7
        vmovsd  %xmm7, 8(%rax)
        vsubsd  16(%r9), %xmm5, %xmm5
        vmulsd  %xmm14, %xmm5, %xmm5
        vaddsd  16(%r10), %xmm5, %xmm5
        vmovsd  %xmm5, 16(%rax)
        vsubsd  24(%r9), %xmm6, %xmm6
        vmulsd  %xmm14, %xmm6, %xmm6
        vaddsd  24(%r10), %xmm6, %xmm6
        vmovsd  %xmm6, 24(%rax)
        vsubsd  32(%r9), %xmm8, %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vaddsd  32(%r10), %xmm8, %xmm8
        vmovsd  %xmm8, 32(%rax)
        jmp     .Lvisc

/* ---------------- HLL branch ---------------- */
.Lhll:
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  OFF_SL(%rbx), %xmm4
        vcomisd %xmm15, %xmm4
        ja      .Lcopy_fl                       /* sl > 0 */
        vmovsd  OFF_SR(%rbx), %xmm6
        vcomisd %xmm15, %xmm6
        jb      .Lcopy_fr                       /* sr < 0 */

        /* F = (sr*fl - sl*fr + sr*sl*(ur - ul))/(sr - sl) */
        vmovsd  OFF_SL(%rbx), %xmm4
        vmovsd  OFF_SR(%rbx), %xmm6
        vmovapd %xmm6, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7             /* sr*sl */
        vmovapd %xmm6, %xmm8
        vsubsd  %xmm4, %xmm8, %xmm8             /* sr - sl */
        movq    OFF_FP(%rbx), %rax
        xorl    %ecx, %ecx
.Lhll_loop:
        vmovsd  OFF_FL(%rbx,%rcx), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  OFF_FR(%rbx,%rcx), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  OFF_UR(%rbx,%rcx), %xmm2
        vsubsd  OFF_UL(%rbx,%rcx), %xmm2, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%rcx)
        addq    $8, %rcx
        cmpq    $40, %rcx
        jne     .Lhll_loop
        jmp     .Lvisc

.Lcopy_fl:
        movq    OFF_FP(%rbx), %rax
        vmovsd  OFF_FL+0(%rbx), %xmm0
        vmovsd  %xmm0, 0(%rax)
        vmovsd  OFF_FL+8(%rbx), %xmm0
        vmovsd  %xmm0, 8(%rax)
        vmovsd  OFF_FL+16(%rbx), %xmm0
        vmovsd  %xmm0, 16(%rax)
        vmovsd  OFF_FL+24(%rbx), %xmm0
        vmovsd  %xmm0, 24(%rax)
        vmovsd  OFF_FL+32(%rbx), %xmm0
        vmovsd  %xmm0, 32(%rax)
        jmp     .Lvisc

.Lcopy_fr:
        movq    OFF_FP(%rbx), %rax
        vmovsd  OFF_FR+0(%rbx), %xmm0
        vmovsd  %xmm0, 0(%rax)
        vmovsd  OFF_FR+8(%rbx), %xmm0
        vmovsd  %xmm0, 8(%rax)
        vmovsd  OFF_FR+16(%rbx), %xmm0
        vmovsd  %xmm0, 16(%rax)
        vmovsd  OFF_FR+24(%rbx), %xmm0
        vmovsd  %xmm0, 24(%rax)
        vmovsd  OFF_FR+32(%rbx), %xmm0
        vmovsd  %xmm0, 32(%rax)
        jmp     .Lvisc

/* ---- cons + phys inline block, entered via jmp, returns via jmp ----
 * in:  %r8 = state (7 doubles), %r9 = u[5] out, %r10 = f[5] out,
 *      %r11 = 0 -> return to .Lcp_ret_L, 1 -> .Lcp_ret_R
 */
.Lcp_body:
        vmovsd  DENS(%r8), %xmm0                /* d */
        vmovsd  VELX(%r8), %xmm1
        vmovsd  VELY(%r8), %xmm2
        vmovsd  VELZ(%r8), %xmm3
        vmovsd  %xmm0, 0(%r9)
        vmulsd  %xmm1, %xmm0, %xmm4
        vmovsd  %xmm4, 8(%r9)
        vmulsd  %xmm2, %xmm0, %xmm5
        vmovsd  %xmm5, 16(%r9)
        vmulsd  %xmm3, %xmm0, %xmm6
        vmovsd  %xmm6, 24(%r9)
        vmulsd  %xmm1, %xmm1, %xmm7
        vmulsd  %xmm2, %xmm2, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  %xmm3, %xmm3, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7
        vmulsd  .LChalf(%rip), %xmm0, %xmm8     /* 0.5*d */
        vmulsd  %xmm7, %xmm8, %xmm7             /* 0.5*d*(v.v) */
        vaddsd  RHOE(%r8), %xmm7, %xmm7
        vmovsd  %xmm7, 32(%r9)                  /* u4 */

        /* phys: f[v] = u[v]*un ; f[1] += p ; f[4] = (u4+p)*un */
        vmovsd  PRES(%r8), %xmm9
        vmulsd  %xmm1, %xmm0, %xmm10
        vmovsd  %xmm10, 0(%r10)
        vmulsd  %xmm1, %xmm4, %xmm10
        vaddsd  %xmm9, %xmm10, %xmm10
        vmovsd  %xmm10, 8(%r10)
        vmulsd  %xmm1, %xmm5, %xmm10
        vmovsd  %xmm10, 16(%r10)
        vmulsd  %xmm1, %xmm6, %xmm10
        vmovsd  %xmm10, 24(%r10)
        vaddsd  %xmm9, %xmm7, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vmovsd  %xmm10, 32(%r10)

        testl   %r11d, %r11d
        jne     .Lcp_ret_R
        jmp     .Lcp_ret_L

/* -------------------- artificial viscosity --------------------------- */
.Lvisc:
        vmovsd  OFF_CVISC(%rbx), %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        je      .Lshift

        /* a = &Q(c-1,0) = %r13 - 56 ; b = &Q(c,0) = %r13 */
        leaq    -56(%r13), %r8
        movq    %r13, %r9
        vmovsd  VELX(%r8), %xmm2
        vsubsd  VELX(%r9), %xmm2, %xmm2         /* d */
        vmaxsd  %xmm1, %xmm2, %xmm2             /* d > 0 ? d : 0 */
        vmulsd  %xmm0, %xmm2, %xmm15            /* nu */

        movq    OFF_FP(%rbx), %rax
        vmovsd  DENS(%r8), %xmm3
        vmovsd  DENS(%r9), %xmm4

        /* mass */
        vmovapd %xmm3, %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  0(%rax), %xmm5, %xmm5
        vmovsd  %xmm5, 0(%rax)

        /* x-momentum */
        vmovsd  VELX(%r8), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vmovsd  VELX(%r9), %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vaddsd  8(%rax), %xmm6, %xmm6
        vmovsd  %xmm6, 8(%rax)

        /* y-momentum */
        vmovsd  VELY(%r8), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vmovsd  VELY(%r9), %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vaddsd  16(%rax), %xmm6, %xmm6
        vmovsd  %xmm6, 16(%rax)

        /* z-momentum */
        vmovsd  VELZ(%r8), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vmovsd  VELZ(%r9), %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vaddsd  24(%rax), %xmm6, %xmm6
        vmovsd  %xmm6, 24(%rax)

        /* energy */
        vmovsd  VELX(%r8), %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmovsd  VELY(%r8), %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  VELZ(%r8), %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .LChalf(%rip), %xmm3, %xmm7
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  RHOE(%r8), %xmm6, %xmm6         /* ua4 */

        vmovsd  VELX(%r9), %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmovsd  VELY(%r9), %xmm9
        vmulsd  %xmm9, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  VELZ(%r9), %xmm9
        vmulsd  %xmm9, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  .LChalf(%rip), %xmm4, %xmm9
        vmulsd  %xmm9, %xmm8, %xmm8
        vaddsd  RHOE(%r9), %xmm8, %xmm8         /* ub4 */

        vsubsd  %xmm8, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vaddsd  32(%rax), %xmm6, %xmm6
        vmovsd  %xmm6, 32(%rax)

/* -------------------- prevp = qp ; next c ---------------------------- */
.Lshift:
        vmovupd OFF_QP+0(%rbx), %ymm0
        vmovupd %ymm0, OFF_PREVP+0(%rbx)
        vmovupd OFF_QP+32(%rbx), %xmm1
        vmovupd %xmm1, OFF_PREVP+32(%rbx)
        vmovsd  OFF_QP+48(%rbx), %xmm2
        vmovsd  %xmm2, OFF_PREVP+48(%rbx)

        incq    %r12
        cmpq    OFF_NN(%rbx), %r12
        jle     .Lcloop

        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ---------------------------- constants ------------------------------- */
        .section .rodata
        .align  16
.LCabs:     .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
        .align  8
.LCone:     .double 1.0
.LChalf:    .double 0.5
.LCquarter: .double 0.25
.LC3:       .double 3.0
.LC4:       .double 4.0
.LC5:       .double 5.0
.LC7:       .double 7.0
.LC11:      .double 11.0
.LC10:      .double 10.0
.LCsixth:   .double 0.16666666666666666
.LC1312:    .double 1.0833333333333333
.LCp1:      .double 0.1
.LCp3:      .double 0.3
.LCp6:      .double 0.6
.LC085:     .double 0.85
.LC075:     .double 0.75
.LCeps:     .double 1e-36
.LC1em99:   .double 1e-99
        .section .note.GNU-stack,"",@progbits
