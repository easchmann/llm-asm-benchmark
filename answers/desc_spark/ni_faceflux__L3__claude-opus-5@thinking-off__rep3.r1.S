/*
 * ni_faceflux : flattening + WENO-Z reconstruction + HLL/HLLC Riemann solver
 *               + artificial viscosity.
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 *   rdi = n          xmm0 = tiny
 *   rsi = q          xmm1 = smalldens
 *   rdx = shock      xmm2 = smallpres
 *   rcx = hybrid     xmm3 = cvisc
 *   r8  = flux
 *
 * x86-64 Linux, GNU as, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512).
 * No external calls; internal helpers reached with call/ret.
 *
 * Frame: the callee-saved registers are pushed FIRST, then %rbp is set from
 * %rsp and the frame is allocated below it, so all negative %rbp offsets
 * live inside the allocated frame and never alias the saved registers.
 */

        .text

/* ---------------- frame layout: offsets relative to %rbp ---------------- */

        .set    F_N,        -8
        .set    F_Q,        -16
        .set    F_SHOCK,    -24
        .set    F_HYBRID,   -32
        .set    F_FLUX,     -40
        .set    F_TINY,     -48
        .set    F_SMALLD,   -56
        .set    F_SMALLP,   -64
        .set    F_CELL,     -80
        .set    F_FLAT,     -88
        .set    F_FACE,     -96
        .set    F_CVISC,    -104

        .set    F_PREVR,    -176        /* 7 doubles */
        .set    F_CURL,     -240        /* 7 doubles */
        .set    F_CURR,     -304        /* 7 doubles */

        .set    F_UL,       -368        /* 5 doubles */
        .set    F_FL,       -432        /* 5 doubles */
        .set    F_UR,       -496        /* 5 doubles */
        .set    F_FR,       -560        /* 5 doubles */

        .set    F_T0,       -568
        .set    F_T1,       -576
        .set    F_T2,       -584
        .set    F_T3,       -592
        .set    F_T4,       -600
        .set    F_T5,       -608
        .set    F_T6,       -616
        .set    F_T7,       -624
        .set    F_T8,       -632
        .set    F_T9,       -640
        .set    F_T10,      -648
        .set    F_T11,      -656
        .set    F_T12,      -664
        .set    F_RETPAD,   -680        /* room for nested call return addrs */

        .set    FRAMESZ,    768

/* ======================================================================= */

        .globl  ni_faceflux
        .type   ni_faceflux, @function
        .p2align 4
ni_faceflux:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $FRAMESZ, %rsp

        movq    %rdi, F_N(%rbp)
        movq    %rsi, F_Q(%rbp)
        movq    %rdx, F_SHOCK(%rbp)
        movq    %rcx, F_HYBRID(%rbp)
        movq    %r8,  F_FLUX(%rbp)
        vmovsd  %xmm0, F_TINY(%rbp)
        vmovsd  %xmm1, F_SMALLD(%rbp)
        vmovsd  %xmm2, F_SMALLP(%rbp)
        vmovsd  %xmm3, F_CVISC(%rbp)

/* prevR <- right-face state of cell -1 */
        movq    $-1, %rax
        movq    %rax, F_CELL(%rbp)
        call    .Lrecon

        leaq    F_CURR(%rbp), %rsi
        leaq    F_PREVR(%rbp), %rdi
        movl    $7, %ecx
.Lcopy_init:
        vmovsd  (%rsi), %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcopy_init

/* faces f = 0 .. n */
        xorq    %r13, %r13
.Lface_loop:
        movq    %r13, F_FACE(%rbp)
        movq    %r13, F_CELL(%rbp)
        call    .Lrecon

        call    .Lriemann
        call    .Lviscosity

        leaq    F_CURR(%rbp), %rsi
        leaq    F_PREVR(%rbp), %rdi
        movl    $7, %ecx
.Lcopy_adv:
        vmovsd  (%rsi), %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decl    %ecx
        jnz     .Lcopy_adv

        movq    F_FACE(%rbp), %r13
        incq    %r13
        cmpq    F_N(%rbp), %r13
        jle     .Lface_loop

        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

/* ======================================================================= */
/*  .Lrecon : flattening + reconstruction of cell F_CELL                   */
/*  out: F_CURL[0..6] (left face), F_CURR[0..6] (right face)               */
/* ======================================================================= */
        .p2align 4
.Lrecon:
        movq    F_CELL(%rbp), %rax
        addq    $3, %rax
        imulq   $56, %rax, %rax
        addq    F_Q(%rbp), %rax
        movq    %rax, %r10                      /* base of cell c */

        /* ---- step 1 : flattening coefficient ---- */
        vmovsd  88(%r10), %xmm0                 /* p(c+1)  = 56+32 */
        vsubsd  -24(%r10), %xmm0, %xmm0         /* p(c-1)  = -56+32 */
        vandpd  .Labsmask(%rip), %xmm0, %xmm0   /* d */

        vmovsd  144(%r10), %xmm1                /* p(c+2) = 112+32 */
        vsubsd  -80(%r10), %xmm1, %xmm1         /* p(c-2) = -112+32 */
        vandpd  .Labsmask(%rip), %xmm1, %xmm1
        vmaxsd  .Ld1em99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2             /* b */

        vmovsd  40(%r10), %xmm3                 /* gamma(c) */
        vmulsd  32(%r10), %xmm3, %xmm3          /* gamma*p */
        vdivsd  %xmm3, %xmm0, %xmm3             /* z */

        vmovsd  .Ld1(%rip), %xmm15              /* default coefficient 1 */

        vmovsd  64(%r10), %xmm4                 /* u(c+1) = 56+8 */
        vmovsd  8(%r10), %xmm5                  /* u(c) */
        vcomisd %xmm5, %xmm4
        jae     .Lflat_done

        vmovsd  .Ld085(%rip), %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6             /* 0.85 - b */
        vmulsd  .Ld10(%rip), %xmm6, %xmm6       /* / 0.10 */
        vxorpd  %xmm7, %xmm7, %xmm7
        vmaxsd  %xmm7, %xmm6, %xmm6
        vminsd  .Ld1(%rip), %xmm6, %xmm6        /* t1 clamped 0..1 */

        vmovsd  .Ld075(%rip), %xmm8
        vsubsd  %xmm3, %xmm8, %xmm8             /* 0.75 - z */
        vmulsd  .Ld2(%rip), %xmm8, %xmm8        /* / 0.50 */
        vminsd  .Ld1(%rip), %xmm8, %xmm8        /* t2 capped at 1 */

        vmaxsd  %xmm8, %xmm6, %xmm15
        vminsd  .Ld1(%rip), %xmm15, %xmm15

.Lflat_done:
        vmovsd  %xmm15, F_FLAT(%rbp)

        /* ---- step 2 : reconstruction of the 7 variables ---- */
        xorq    %rbx, %rbx
.Lvar_loop:
        leaq    (%r10,%rbx,8), %r11

        vmovsd  -112(%r11), %xmm0               /* s0 */
        vmovsd  -56(%r11),  %xmm1               /* s1 */
        vmovsd  0(%r11),    %xmm2               /* s2 */
        vmovsd  56(%r11),   %xmm3               /* s3 */
        vmovsd  112(%r11),  %xmm4               /* s4 */

        /* b1 */
        vaddsd  %xmm1, %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .Ld13_12(%rip), %xmm5, %xmm5
        vmovsd  .Ld4(%rip), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmovsd  .Ld3(%rip), %xmm7
        vmulsd  %xmm2, %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Ld025(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5             /* b1 */

        /* b2 */
        vaddsd  %xmm2, %xmm2, %xmm6
        vsubsd  %xmm6, %xmm1, %xmm6
        vaddsd  %xmm3, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .Ld13_12(%rip), %xmm6, %xmm6
        vsubsd  %xmm3, %xmm1, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Ld025(%rip), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6             /* b2 */

        /* b3 */
        vaddsd  %xmm3, %xmm3, %xmm7
        vsubsd  %xmm7, %xmm2, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .Ld13_12(%rip), %xmm7, %xmm7
        vmovsd  .Ld3(%rip), %xmm8
        vmulsd  %xmm2, %xmm8, %xmm8
        vmovsd  .Ld4(%rip), %xmm9
        vmulsd  %xmm3, %xmm9, %xmm9
        vsubsd  %xmm9, %xmm8, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .Ld025(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7             /* b3 */

        /* tau = |b1 - b3| */
        vsubsd  %xmm7, %xmm5, %xmm8
        vandpd  .Labsmask(%rip), %xmm8, %xmm8

        /* c_k = 1 + tau/(b_k + 1e-36) */
        vmovsd  .Ld1em36(%rip), %xmm9
        vmovsd  .Ld1(%rip), %xmm10

        vaddsd  %xmm9, %xmm5, %xmm11
        vdivsd  %xmm11, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11          /* c1 */
        vaddsd  %xmm9, %xmm6, %xmm12
        vdivsd  %xmm12, %xmm8, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12          /* c2 */
        vaddsd  %xmm9, %xmm7, %xmm13
        vdivsd  %xmm13, %xmm8, %xmm13
        vaddsd  %xmm10, %xmm13, %xmm13          /* c3 */

        /* ---- right-face candidates ---- */
        vmovsd  .Ld2(%rip), %xmm14
        vmulsd  %xmm0, %xmm14, %xmm14
        vmovsd  .Ld7(%rip), %xmm15
        vmulsd  %xmm1, %xmm15, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vmovsd  .Ld11(%rip), %xmm15
        vmulsd  %xmm2, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  .Ld1_6(%rip), %xmm14, %xmm14
        vmovsd  %xmm14, F_T0(%rbp)              /* r1 */

        vmovsd  .Ld5(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vsubsd  %xmm1, %xmm14, %xmm14
        vmovsd  .Ld2(%rip), %xmm15
        vmulsd  %xmm3, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  .Ld1_6(%rip), %xmm14, %xmm14
        vmovsd  %xmm14, F_T1(%rbp)              /* r2 */

        vmovsd  .Ld2(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vmovsd  .Ld5(%rip), %xmm15
        vmulsd  %xmm3, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vsubsd  %xmm4, %xmm14, %xmm14
        vmulsd  .Ld1_6(%rip), %xmm14, %xmm14
        vmovsd  %xmm14, F_T2(%rbp)              /* r3 */

        /* right weights 0.1 c1, 0.6 c2, 0.3 c3 */
        vmovsd  .Ld01(%rip), %xmm14
        vmulsd  %xmm11, %xmm14, %xmm14
        vmovsd  .Ld06(%rip), %xmm15
        vmulsd  %xmm12, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm9
        vmovsd  .Ld03(%rip), %xmm10
        vmulsd  %xmm13, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9            /* sum */

        vmulsd  F_T0(%rbp), %xmm14, %xmm14
        vmulsd  F_T1(%rbp), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  F_T2(%rbp), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm14, %xmm14
        vdivsd  %xmm9, %xmm14, %xmm14
        vmovsd  %xmm14, F_T3(%rbp)              /* raw right value */

        /* ---- left-face candidates ---- */
        vmovsd  .Ld5(%rip), %xmm14
        vmulsd  %xmm1, %xmm14, %xmm14
        vsubsd  %xmm0, %xmm14, %xmm14
        vmovsd  .Ld2(%rip), %xmm15
        vmulsd  %xmm2, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  .Ld1_6(%rip), %xmm14, %xmm14
        vmovsd  %xmm14, F_T0(%rbp)              /* l1 */

        vmovsd  .Ld2(%rip), %xmm14
        vmulsd  %xmm1, %xmm14, %xmm14
        vmovsd  .Ld5(%rip), %xmm15
        vmulsd  %xmm2, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vsubsd  %xmm3, %xmm14, %xmm14
        vmulsd  .Ld1_6(%rip), %xmm14, %xmm14
        vmovsd  %xmm14, F_T1(%rbp)              /* l2 */

        vmovsd  .Ld11(%rip), %xmm14
        vmulsd  %xmm2, %xmm14, %xmm14
        vmovsd  .Ld7(%rip), %xmm15
        vmulsd  %xmm3, %xmm15, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vmovsd  .Ld2(%rip), %xmm15
        vmulsd  %xmm4, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  .Ld1_6(%rip), %xmm14, %xmm14
        vmovsd  %xmm14, F_T2(%rbp)              /* l3 */

        /* left weights 0.3 c1, 0.6 c2, 0.1 c3 */
        vmovsd  .Ld03(%rip), %xmm14
        vmulsd  %xmm11, %xmm14, %xmm14
        vmovsd  .Ld06(%rip), %xmm15
        vmulsd  %xmm12, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm9
        vmovsd  .Ld01(%rip), %xmm10
        vmulsd  %xmm13, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9

        vmulsd  F_T0(%rbp), %xmm14, %xmm14
        vmulsd  F_T1(%rbp), %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vmulsd  F_T2(%rbp), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm14, %xmm14
        vdivsd  %xmm9, %xmm14, %xmm14           /* raw left value */

        /* ---- flattening mix ---- */
        vmovsd  F_FLAT(%rbp), %xmm9
        vmovsd  .Ld1(%rip), %xmm10
        vsubsd  %xmm9, %xmm10, %xmm10
        vmulsd  %xmm2, %xmm10, %xmm10           /* (1-f)*s2 */

        vmovsd  F_T3(%rbp), %xmm11
        vmulsd  %xmm9, %xmm11, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11          /* right */
        vmulsd  %xmm9, %xmm14, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12          /* left */

        /* ---- monotonicity ---- */
        vsubsd  %xmm2, %xmm11, %xmm13
        vsubsd  %xmm12, %xmm2, %xmm15
        vmulsd  %xmm15, %xmm13, %xmm13
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm13
        ja      .Lmono_ok
        vmovapd %xmm2, %xmm11
        vmovapd %xmm2, %xmm12
.Lmono_ok:
        vmovsd  %xmm11, F_CURR(%rbp,%rbx,8)
        vmovsd  %xmm12, F_CURL(%rbp,%rbx,8)

        incq    %rbx
        cmpq    $7, %rbx
        jb      .Lvar_loop

        /* ---- floors ---- */
        vmovsd  F_SMALLD(%rbp), %xmm0
        vmovsd  F_CURR+0(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, F_CURR+0(%rbp)
        vmovsd  F_CURL+0(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, F_CURL+0(%rbp)

        vmovsd  F_SMALLP(%rbp), %xmm0
        vmovsd  F_CURR+32(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, F_CURR+32(%rbp)
        vmovsd  F_CURL+32(%rbp), %xmm1
        vmaxsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, F_CURL+32(%rbp)
        ret

/* ======================================================================= */
/*  .Lriemann : flux at face F_FACE, left = F_PREVR, right = F_CURL        */
/* ======================================================================= */
        .p2align 4
.Lriemann:
        movq    F_FACE(%rbp), %rax
        leaq    (%rax,%rax,4), %rax
        shlq    $3, %rax
        addq    F_FLUX(%rbp), %rax
        movq    %rax, %rdi                      /* &flux[5f] */

        vmovsd  F_PREVR+0(%rbp), %xmm0
        vminsd  F_CURL+0(%rbp), %xmm0, %xmm0
        vmovsd  F_PREVR+32(%rbp), %xmm1
        vminsd  F_CURL+32(%rbp), %xmm1, %xmm1
        vminsd  %xmm1, %xmm0, %xmm0
        vcomisd F_TINY(%rbp), %xmm0
        jae     .Lrm_go

        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)
        vmovsd  %xmm0, 8(%rdi)
        vmovsd  %xmm0, 16(%rdi)
        vmovsd  %xmm0, 24(%rdi)
        vmovsd  %xmm0, 32(%rdi)
        ret

.Lrm_go:
        movq    %rdi, F_T12(%rbp)               /* save flux pointer */

        leaq    F_PREVR(%rbp), %rsi
        leaq    F_UL(%rbp), %rdx
        leaq    F_FL(%rbp), %rcx
        call    .Lmakeflux
        leaq    F_CURL(%rbp), %rsi
        leaq    F_UR(%rbp), %rdx
        leaq    F_FR(%rbp), %rcx
        call    .Lmakeflux

        movq    F_T12(%rbp), %rdi

        /* sound speeds */
        vmovsd  F_PREVR+40(%rbp), %xmm0
        vmulsd  F_PREVR+32(%rbp), %xmm0, %xmm0
        vdivsd  F_PREVR+0(%rbp), %xmm0, %xmm0
        vsqrtsd %xmm0, %xmm0, %xmm0             /* aL */
        vmovsd  F_CURL+40(%rbp), %xmm1
        vmulsd  F_CURL+32(%rbp), %xmm1, %xmm1
        vdivsd  F_CURL+0(%rbp), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1             /* aR */

        vmovsd  F_PREVR+8(%rbp), %xmm2          /* uL */
        vmovsd  F_CURL+8(%rbp), %xmm3           /* uR */

        vsubsd  %xmm0, %xmm2, %xmm4
        vsubsd  %xmm1, %xmm3, %xmm5
        vminsd  %xmm5, %xmm4, %xmm4             /* SL */
        vaddsd  %xmm0, %xmm2, %xmm6
        vaddsd  %xmm1, %xmm3, %xmm7
        vmaxsd  %xmm7, %xmm6, %xmm6             /* SR */

        vmovsd  %xmm4, F_T0(%rbp)
        vmovsd  %xmm6, F_T1(%rbp)

        /* hybrid + shock -> HLL */
        cmpq    $0, F_HYBRID(%rbp)
        je      .Lhllc
        movq    F_SHOCK(%rbp), %rax
        movq    F_FACE(%rbp), %r9
        movq    (%rax,%r9,8), %r11              /* shock of cell f-1 */
        orq     8(%rax,%r9,8), %r11             /* shock of cell f   */
        testq   %r11, %r11
        jnz     .Lhll

/* ---------------------------- HLLC ---------------------------- */
.Lhllc:
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  F_T0(%rbp), %xmm4
        vcomisd %xmm15, %xmm4
        jae     .Lrm_left                       /* SL >= 0 */
        vmovsd  F_T1(%rbp), %xmm6
        vcomisd %xmm15, %xmm6
        jb      .Lrm_right                      /* SR < 0 */

        vmovsd  F_T0(%rbp), %xmm4
        vsubsd  F_PREVR+8(%rbp), %xmm4, %xmm8
        vmulsd  F_PREVR+0(%rbp), %xmm8, %xmm8   /* mL */
        vmovsd  F_T1(%rbp), %xmm6
        vsubsd  F_CURL+8(%rbp), %xmm6, %xmm9
        vmulsd  F_CURL+0(%rbp), %xmm9, %xmm9    /* mR */

        vmulsd  F_CURL+8(%rbp), %xmm9, %xmm10   /* mR uR */
        vmulsd  F_PREVR+8(%rbp), %xmm8, %xmm11  /* mL uL */
        vsubsd  %xmm11, %xmm10, %xmm10
        vaddsd  F_PREVR+32(%rbp), %xmm10, %xmm10
        vsubsd  F_CURL+32(%rbp), %xmm10, %xmm10
        vsubsd  %xmm8, %xmm9, %xmm11            /* mR - mL */
        vdivsd  %xmm11, %xmm10, %xmm10          /* qs */
        vmovsd  %xmm10, F_T2(%rbp)

        vsubsd  F_PREVR+8(%rbp), %xmm10, %xmm12
        vmulsd  %xmm8, %xmm12, %xmm12
        vaddsd  F_PREVR+32(%rbp), %xmm12, %xmm12
        vmovsd  %xmm12, F_T3(%rbp)              /* ps */

        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm10
        jb      .Lhllc_right

        leaq    F_PREVR(%rbp), %rsi
        leaq    F_UL(%rbp), %rdx
        leaq    F_FL(%rbp), %rcx
        vmovsd  F_T0(%rbp), %xmm13              /* S = SL */
        jmp     .Lhllc_star

.Lhllc_right:
        leaq    F_CURL(%rbp), %rsi
        leaq    F_UR(%rbp), %rdx
        leaq    F_FR(%rbp), %rcx
        vmovsd  F_T1(%rbp), %xmm13              /* S = SR */

.Lhllc_star:
        vmovsd  %xmm13, F_T4(%rbp)              /* S */
        vsubsd  8(%rsi), %xmm13, %xmm0          /* k = S - u */
        vmovsd  %xmm0, F_T6(%rbp)
        vmovsd  F_T4(%rbp), %xmm1
        vsubsd  F_T2(%rbp), %xmm1, %xmm1        /* d = S - qs */
        vmovsd  %xmm1, F_T5(%rbp)
        vdivsd  %xmm1, %xmm0, %xmm2             /* k/d */

        vmovsd  0(%rsi), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm4             /* rho k/d */
        vmovsd  %xmm4, F_T7(%rbp)
        vmulsd  F_T2(%rbp), %xmm4, %xmm5        /* * qs */
        vmovsd  %xmm5, F_T8(%rbp)
        vmulsd  16(%rsi), %xmm4, %xmm6          /* * v */
        vmovsd  %xmm6, F_T9(%rbp)
        vmulsd  24(%rsi), %xmm4, %xmm7          /* * w */
        vmovsd  %xmm7, F_T10(%rbp)

        vmovsd  32(%rdx), %xmm8                 /* E */
        vmulsd  F_T6(%rbp), %xmm8, %xmm8        /* E k */
        vmovsd  F_T3(%rbp), %xmm9
        vmulsd  F_T2(%rbp), %xmm9, %xmm9        /* ps qs */
        vaddsd  %xmm9, %xmm8, %xmm8
        vmovsd  32(%rsi), %xmm9
        vmulsd  8(%rsi), %xmm9, %xmm9           /* p u */
        vsubsd  %xmm9, %xmm8, %xmm8
        vdivsd  F_T5(%rbp), %xmm8, %xmm8
        vmovsd  %xmm8, F_T11(%rbp)

        vmovsd  F_T4(%rbp), %xmm15              /* S */

        vmovsd  F_T7(%rbp), %xmm0
        vsubsd  0(%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  0(%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdi)

        vmovsd  F_T8(%rbp), %xmm0
        vsubsd  8(%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  8(%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rdi)

        vmovsd  F_T9(%rbp), %xmm0
        vsubsd  16(%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  16(%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, 16(%rdi)

        vmovsd  F_T10(%rbp), %xmm0
        vsubsd  24(%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  24(%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, 24(%rdi)

        vmovsd  F_T11(%rbp), %xmm0
        vsubsd  32(%rdx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  32(%rcx), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%rdi)
        ret

/* ---------------------------- HLL ---------------------------- */
.Lhll:
        vxorpd  %xmm15, %xmm15, %xmm15
        vmovsd  F_T0(%rbp), %xmm4
        vcomisd %xmm15, %xmm4
        ja      .Lrm_left                       /* SL > 0 */
        vmovsd  F_T1(%rbp), %xmm6
        vcomisd %xmm15, %xmm6
        jb      .Lrm_right                      /* SR < 0 */

        vmovsd  F_T0(%rbp), %xmm4               /* SL */
        vmovsd  F_T1(%rbp), %xmm6               /* SR */
        vmulsd  %xmm4, %xmm6, %xmm7             /* SR*SL */
        vsubsd  %xmm4, %xmm6, %xmm8             /* SR-SL */

        xorl    %eax, %eax
.Lhll_loop:
        vmovsd  F_FL(%rbp,%rax,8), %xmm0
        vmulsd  %xmm6, %xmm0, %xmm0
        vmovsd  F_FR(%rbp,%rax,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  F_UR(%rbp,%rax,8), %xmm2
        vsubsd  F_UL(%rbp,%rax,8), %xmm2, %xmm2
        vmulsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jb      .Lhll_loop
        ret

/* ------------------------- upwind copies ------------------------- */
.Lrm_left:
        xorl    %eax, %eax
.Lrml_loop:
        vmovsd  F_FL(%rbp,%rax,8), %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jb      .Lrml_loop
        ret

.Lrm_right:
        xorl    %eax, %eax
.Lrmr_loop:
        vmovsd  F_FR(%rbp,%rax,8), %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jb      .Lrmr_loop
        ret

/* ======================================================================= */
/*  .Lmakeflux : rsi = primitive[7], rdx = conserved[5], rcx = flux[5]     */
/* ======================================================================= */
        .p2align 4
.Lmakeflux:
        vmovsd  0(%rsi),  %xmm0                 /* rho  */
        vmovsd  8(%rsi),  %xmm1                 /* u    */
        vmovsd  16(%rsi), %xmm2                 /* v    */
        vmovsd  24(%rsi), %xmm3                 /* w    */
        vmovsd  32(%rsi), %xmm4                 /* p    */
        vmovsd  48(%rsi), %xmm5                 /* eint */

        vmovsd  %xmm0, 0(%rdx)
        vmulsd  %xmm0, %xmm1, %xmm6
        vmovsd  %xmm6, 8(%rdx)
        vmulsd  %xmm0, %xmm2, %xmm7
        vmovsd  %xmm7, 16(%rdx)
        vmulsd  %xmm0, %xmm3, %xmm8
        vmovsd  %xmm8, 24(%rdx)

        vmulsd  %xmm1, %xmm1, %xmm9
        vmulsd  %xmm2, %xmm2, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm0, %xmm9, %xmm9
        vmulsd  .Ld05(%rip), %xmm9, %xmm9
        vaddsd  %xmm5, %xmm9, %xmm9             /* E */
        vmovsd  %xmm9, 32(%rdx)

        vmulsd  %xmm1, %xmm0, %xmm10
        vmovsd  %xmm10, 0(%rcx)
        vmulsd  %xmm1, %xmm6, %xmm11
        vaddsd  %xmm4, %xmm11, %xmm11
        vmovsd  %xmm11, 8(%rcx)
        vmulsd  %xmm1, %xmm7, %xmm12
        vmovsd  %xmm12, 16(%rcx)
        vmulsd  %xmm1, %xmm8, %xmm13
        vmovsd  %xmm13, 24(%rcx)
        vaddsd  %xmm4, %xmm9, %xmm14
        vmulsd  %xmm1, %xmm14, %xmm14
        vmovsd  %xmm14, 32(%rcx)
        ret

/* ======================================================================= */
/*  .Lviscosity : flux += cvisc*max(uA-uB,0) * (U(A) - U(B))               */
/*                A = cell f-1, B = cell f (raw q values)                  */
/* ======================================================================= */
        .p2align 4
.Lviscosity:
        vmovsd  F_CVISC(%rbp), %xmm15
        vxorpd  %xmm14, %xmm14, %xmm14
        vucomisd %xmm14, %xmm15
        jp      .Lvisc_do
        je      .Lvisc_ret
.Lvisc_do:
        movq    F_FACE(%rbp), %rax
        addq    $2, %rax
        imulq   $56, %rax, %rax
        addq    F_Q(%rbp), %rax
        movq    %rax, %rsi                      /* cell f-1 */
        leaq    56(%rax), %r9                   /* cell f   */
        movq    %r9, F_T1(%rbp)

        vmovsd  8(%rsi), %xmm0
        vsubsd  8(%r9), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0            /* nu */
        vmovsd  %xmm0, F_T0(%rbp)

        leaq    F_UL(%rbp), %rdx
        leaq    F_FL(%rbp), %rcx
        call    .Lmakeflux                      /* A */
        movq    F_T1(%rbp), %rsi
        leaq    F_UR(%rbp), %rdx
        leaq    F_FR(%rbp), %rcx
        call    .Lmakeflux                      /* B */

        movq    F_FACE(%rbp), %rax
        leaq    (%rax,%rax,4), %rax
        shlq    $3, %rax
        addq    F_FLUX(%rbp), %rax
        movq    %rax, %rdi

        vmovsd  F_T0(%rbp), %xmm15
        xorl    %eax, %eax
.Lvisc_loop:
        vmovsd  F_UL(%rbp,%rax,8), %xmm0
        vsubsd  F_UR(%rbp,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)
        incl    %eax
        cmpl    $5, %eax
        jb      .Lvisc_loop
.Lvisc_ret:
        ret

        .size   ni_faceflux, .-ni_faceflux

/* ======================================================================= */
        .section .rodata
        .p2align 5
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Ld1:       .double 1.0
.Ld2:       .double 2.0
.Ld3:       .double 3.0
.Ld4:       .double 4.0
.Ld5:       .double 5.0
.Ld7:       .double 7.0
.Ld11:      .double 11.0
.Ld05:      .double 0.5
.Ld025:     .double 0.25
.Ld1_6:     .double 0.16666666666666666666666666666667
.Ld13_12:   .double 1.08333333333333333333333333333333
.Ld01:      .double 0.1
.Ld03:      .double 0.3
.Ld06:      .double 0.6
.Ld075:     .double 0.75
.Ld085:     .double 0.85
.Ld10:      .double 10.0
.Ld1em36:   .double 1.0e-36
.Ld1em99:   .double 1.0e-99

        .section .note.GNU-stack,"",@progbits
