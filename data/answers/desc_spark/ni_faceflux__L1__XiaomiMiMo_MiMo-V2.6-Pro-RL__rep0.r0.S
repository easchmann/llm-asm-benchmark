/*
 *  ni_faceflux :  x86-64, System V AMD64 ABI
 *
 *  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux);
 *
 *  q     : 7 consecutive doubles per cell, cells -3 .. n+2
 *          (rho,u,v,w,p,gamma,re)
 *  shock : shock[i+1] is the flag of cell i (i = -1 .. n)
 *  flux  : 5 doubles per face, faces 0 .. n
 *
 *  Only reads q / shock, only writes flux, no external calls.
 *
 *  Stack frame (456 bytes):
 *      0    RSH[7]  right state of cell f-1   (L of face f)
 *     56    LFT[7]  left  state of cell f     (R of face f)
 *    112    FLAT1   flat[f-1]
 *    120    FLAT2   flat[f]
 *    128    b1,136 b2, 144 b3
 *    152    tiny
 *    160    smalldens
 *    168    smallpres
 *    176    cvisc
 *    184    U_L[5]      224  U_R[5]
 *    264    F_L[5]      304  F_R[5]
 *    344    RES[5]      (result flux of the face)
 *    384    SL          392  SR
 *    400    lm   408 rm  416 qs  424 ps  432 nk  440 dk
 */

        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

/* ---------------------------------------------------------------------
 *  WENOSTATE flatoff, destoff, destPoff, mode
 *
 *  WENO5 reconstruction of the 7 variables of cell c.
 *      %rax          : address of q[c][0]
 *      flatoff       : stack offset of flat[c]
 *      destoff       : stack offset of the output buffer (7 doubles)
 *      destPoff      : stack offset of its pressure slot (destoff+32)
 *      mode          : 0 -> store right biased value r
 *                      1 -> store left  biased value l
 *  clobbers rax (kept), rcx, rdi, xmm0..xmm15
 * --------------------------------------------------------------------- */
        .macro  WENOSTATE flatoff, destoff, destPoff, mode
        xorl    %ecx, %ecx
.Lwtop\@:
        leaq    (%rax,%rcx,8), %rdi         /* &q[c][k] */

        vmovsd  -112(%rdi), %xmm2           /* s0 */
        vmovsd   -56(%rdi), %xmm3           /* s1 */
        vmovsd     (%rdi), %xmm4           /* s2 */
        vmovsd    56(%rdi), %xmm5           /* s3 */
        vmovsd   112(%rdi), %xmm6           /* s4 */

        /* ---- smoothness indicators ---- */
        vmulsd  .LC2(%rip), %xmm3, %xmm0
        vsubsd  %xmm0, %xmm2, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7         /* t1 */
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC4(%rip), %xmm3, %xmm0
        vsubsd  %xmm0, %xmm2, %xmm8
        vmulsd  .LC3(%rip), %xmm4, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8         /* u1 */
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LC1312(%rip), %xmm7, %xmm7
        vmulsd  .LC25(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7         /* b1 */
        vmovsd  %xmm7, 128(%rsp)

        vmulsd  .LC2(%rip), %xmm4, %xmm0
        vsubsd  %xmm0, %xmm3, %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7         /* t2 */
        vmulsd  %xmm7, %xmm7, %xmm7
        vsubsd  %xmm5, %xmm3, %xmm8         /* u2 */
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LC1312(%rip), %xmm7, %xmm7
        vmulsd  .LC25(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7         /* b2 */
        vmovsd  %xmm7, 136(%rsp)

        vmulsd  .LC2(%rip), %xmm5, %xmm0
        vsubsd  %xmm0, %xmm4, %xmm7
        vaddsd  %xmm6, %xmm7, %xmm7         /* t3 */
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  .LC3(%rip), %xmm4, %xmm0
        vmulsd  .LC4(%rip), %xmm5, %xmm9
        vsubsd  %xmm9, %xmm0, %xmm8
        vaddsd  %xmm6, %xmm8, %xmm8         /* u3 */
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  .LC1312(%rip), %xmm7, %xmm7
        vmulsd  .LC25(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7         /* b3 */
        vmovsd  %xmm7, 144(%rsp)

        /* ---- candidate stencils ---- */
        /* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
        vmulsd  .LC2(%rip), %xmm2, %xmm0
        vmulsd  .LC7(%rip), %xmm3, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  .LC11(%rip), %xmm4, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  .LC6(%rip), %xmm0, %xmm7
        /* R2 = (-s1 + 5*s2 + 2*s3)/6 */
        vmulsd  .LC5(%rip), %xmm4, %xmm0
        vsubsd  %xmm3, %xmm0, %xmm0
        vmulsd  .LC2(%rip), %xmm5, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  .LC6(%rip), %xmm0, %xmm8
        /* R3 = (2*s2 + 5*s3 - s4)/6 */
        vmulsd  .LC2(%rip), %xmm4, %xmm0
        vmulsd  .LC5(%rip), %xmm5, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm6, %xmm0, %xmm0
        vdivsd  .LC6(%rip), %xmm0, %xmm9
        /* L1 = (-s0 + 5*s1 + 2*s2)/6 */
        vmulsd  .LC5(%rip), %xmm3, %xmm0
        vsubsd  %xmm2, %xmm0, %xmm0
        vmulsd  .LC2(%rip), %xmm4, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  .LC6(%rip), %xmm0, %xmm10
        /* L2 = (2*s1 + 5*s2 - s3)/6 */
        vmulsd  .LC2(%rip), %xmm3, %xmm0
        vmulsd  .LC5(%rip), %xmm4, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vsubsd  %xmm5, %xmm0, %xmm0
        vdivsd  .LC6(%rip), %xmm0, %xmm11
        /* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
        vmulsd  .LC11(%rip), %xmm4, %xmm0
        vmulsd  .LC7(%rip), %xmm5, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  .LC2(%rip), %xmm6, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  .LC6(%rip), %xmm0, %xmm12

        /* ---- tau = |b1 - b3| ---- */
        vmovsd  128(%rsp), %xmm0
        vsubsd  144(%rsp), %xmm0, %xmm0
        vandpd  .LABS(%rip), %xmm0, %xmm0

        /* ---- ck = 1 + tau/(bk + 1e-36) ---- */
        vmovsd  128(%rsp), %xmm2
        vaddsd  .LC1E36(%rip), %xmm2, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2
        vaddsd  .LC1(%rip), %xmm2, %xmm2
        vmovsd  136(%rsp), %xmm3
        vaddsd  .LC1E36(%rip), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3
        vaddsd  .LC1(%rip), %xmm3, %xmm3
        vmovsd  144(%rsp), %xmm5
        vaddsd  .LC1E36(%rip), %xmm5, %xmm5
        vdivsd  %xmm5, %xmm0, %xmm5
        vaddsd  .LC1(%rip), %xmm5, %xmm5

        /* ---- left weights (0.3,0.6,0.1)*ck, l ---- */
        vmulsd  .LCw30(%rip), %xmm2, %xmm13
        vmulsd  .LCw60(%rip), %xmm3, %xmm14
        vmulsd  .LCw10(%rip), %xmm5, %xmm15
        vaddsd  %xmm14, %xmm13, %xmm0
        vaddsd  %xmm15, %xmm0, %xmm0
        vdivsd  %xmm0, %xmm13, %xmm13
        vdivsd  %xmm0, %xmm14, %xmm14
        vdivsd  %xmm0, %xmm15, %xmm15
        vmulsd  %xmm10, %xmm13, %xmm13
        vmulsd  %xmm11, %xmm14, %xmm14
        vmulsd  %xmm12, %xmm15, %xmm15
        vaddsd  %xmm14, %xmm13, %xmm13
        vaddsd  %xmm15, %xmm13, %xmm13      /* l */

        /* ---- right weights (0.1,0.6,0.3)*ck, r ---- */
        vmulsd  .LCw10(%rip), %xmm2, %xmm2
        vmulsd  .LCw60(%rip), %xmm3, %xmm3
        vmulsd  .LCw30(%rip), %xmm5, %xmm5
        vaddsd  %xmm3, %xmm2, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0
        vdivsd  %xmm0, %xmm2, %xmm2
        vdivsd  %xmm0, %xmm3, %xmm3
        vdivsd  %xmm0, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm2, %xmm2
        vmulsd  %xmm8, %xmm3, %xmm3
        vmulsd  %xmm9, %xmm5, %xmm5
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm5, %xmm2, %xmm2         /* r */

        /* ---- flattening blend ---- */
        vmovsd  \flatoff(%rsp), %xmm0
        vmovsd  .LC1(%rip), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1         /* 1 - flat */
        vmulsd  %xmm4, %xmm1, %xmm1         /* (1-flat)*s2 */
        vmulsd  %xmm0, %xmm13, %xmm13
        vaddsd  %xmm1, %xmm13, %xmm13       /* l */
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2         /* r */

        /* ---- extremum check ---- */
        vsubsd  %xmm4, %xmm2, %xmm5         /* r - s2 */
        vsubsd  %xmm13, %xmm4, %xmm6        /* s2 - l */
        vmulsd  %xmm6, %xmm5, %xmm5
        vcomisd .LC0(%rip), %xmm5
        jp      .Lwno\@
        ja      .Lwno\@
        vmovapd %xmm4, %xmm13               /* l = s2 */
        vmovapd %xmm4, %xmm2                /* r = s2 */
.Lwno\@:
        .if \mode == 0
        vmovsd  %xmm2, \destoff(%rsp,%rcx,8)
        .else
        vmovsd  %xmm13, \destoff(%rsp,%rcx,8)
        .endif

        incl    %ecx
        cmpl    $7, %ecx
        jb      .Lwtop\@

        /* ---- floors on density and pressure ---- */
        vmovsd  \destoff(%rsp), %xmm0
        vmaxsd  160(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, \destoff(%rsp)
        vmovsd  \destPoff(%rsp), %xmm1
        vmaxsd  168(%rsp), %xmm1, %xmm1
        vmovsd  %xmm1, \destPoff(%rsp)
        .endm


/* ================================================================== */
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $456, %rsp

        movq    %rdi, %rbx                  /* n          */
        movq    %rsi, %r12                  /* q          */
        movq    %rdx, %r13                  /* shock      */
        movq    %rcx, %r14                  /* hybrid     */
        movq    %r8,  %rbp                  /* flux       */
        vmovsd  %xmm0, 152(%rsp)            /* tiny       */
        vmovsd  %xmm1, 160(%rsp)            /* smalldens  */
        vmovsd  %xmm2, 168(%rsp)            /* smallpres  */
        vmovsd  %xmm3, 176(%rsp)            /* cvisc      */

        movq    %r12, %r11                  /* B = q + 56*f  */
        xorl    %r15d, %r15d                /* f = 0 */
        jmp     .Lface

/* ===================== main loop over faces ======================= */
.Lface:
        /* ---------------- flattening coefficient of cell f-1 -------- */
        vmovsd  200(%r11), %xmm0            /* p[f]     */
        vmovsd   88(%r11), %xmm1            /* p[f-2]   */
        vsubsd  %xmm1, %xmm0, %xmm0
        vandpd  .LABS(%rip), %xmm0, %xmm0   /* d1 */
        vmovsd  256(%r11), %xmm1            /* p[f+1]   */
        vmovsd   32(%r11), %xmm2            /* p[f-3]   */
        vsubsd  %xmm2, %xmm1, %xmm1
        vandpd  .LABS(%rip), %xmm1, %xmm1   /* d2 */
        vmaxsd  .LC1E99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm1         /* b */
        vmovsd  152(%r11), %xmm2            /* gamma[f-1] */
        vmulsd  144(%r11), %xmm2, %xmm2     /* *p[f-1]  */
        vdivsd  %xmm2, %xmm0, %xmm2         /* z */
        vmovsd  .LC085(%rip), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vdivsd  .LC010(%rip), %xmm3, %xmm3
        vminsd  .LC1(%rip), %xmm3, %xmm3
        vmaxsd  .LC0(%rip), %xmm3, %xmm3    /* a */
        vmovsd  .LC1(%rip), %xmm4           /* g = 1 */
        vmovsd  176(%r11), %xmm5            /* u[f]    */
        vmovsd  120(%r11), %xmm6            /* u[f-1]  */
        vcomisd %xmm6, %xmm5
        jp      .Lf1done
        jae     .Lf1done                    /* only if u[f] < u[f-1] */
        vmovsd  .LC075(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vdivsd  .LC050(%rip), %xmm4, %xmm4
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vmaxsd  %xmm3, %xmm4, %xmm4
.Lf1done:
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vmovsd  %xmm4, 112(%rsp)            /* flat[f-1] */

        /* ---------------- flattening coefficient of cell f ---------- */
        vmovsd  256(%r11), %xmm0            /* p[f+1]   */
        vmovsd  144(%r11), %xmm1            /* p[f-1]   */
        vsubsd  %xmm1, %xmm0, %xmm0
        vandpd  .LABS(%rip), %xmm0, %xmm0   /* d1 */
        vmovsd  312(%r11), %xmm1            /* p[f+2]   */
        vmovsd   88(%r11), %xmm2            /* p[f-2]   */
        vsubsd  %xmm2, %xmm1, %xmm1
        vandpd  .LABS(%rip), %xmm1, %xmm1   /* d2 */
        vmaxsd  .LC1E99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm1         /* b */
        vmovsd  208(%r11), %xmm2            /* gamma[f] */
        vmulsd  200(%r11), %xmm2, %xmm2     /* *p[f]    */
        vdivsd  %xmm2, %xmm0, %xmm2         /* z */
        vmovsd  .LC085(%rip), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vdivsd  .LC010(%rip), %xmm3, %xmm3
        vminsd  .LC1(%rip), %xmm3, %xmm3
        vmaxsd  .LC0(%rip), %xmm3, %xmm3    /* a */
        vmovsd  .LC1(%rip), %xmm4           /* g = 1 */
        vmovsd  232(%r11), %xmm5            /* u[f+1]  */
        vmovsd  176(%r11), %xmm6            /* u[f]    */
        vcomisd %xmm6, %xmm5
        jp      .Lf2done
        jae     .Lf2done
        vmovsd  .LC075(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vdivsd  .LC050(%rip), %xmm4, %xmm4
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vmaxsd  %xmm3, %xmm4, %xmm4
.Lf2done:
        vminsd  .LC1(%rip), %xmm4, %xmm4
        vmovsd  %xmm4, 120(%rsp)            /* flat[f] */

        /* ---------------- face states ------------------------------- */
        movq    %r11, %rax
        addq    $112, %rax                  /* cell f-1 */
        WENOSTATE 112, 0, 32, 0             /* -> RSH (right[f-1]) */
        movq    %r11, %rax
        addq    $168, %rax                  /* cell f */
        WENOSTATE 120, 56, 88, 1            /* -> LFT (left[f]) */

        /* ---------------- Riemann flux ------------------------------ */
        vmovsd  0(%rsp), %xmm0              /* rho_L */
        vminsd  56(%rsp), %xmm0, %xmm0
        vminsd  32(%rsp), %xmm0, %xmm0
        vminsd  88(%rsp), %xmm0, %xmm0
        vcomisd 152(%rsp), %xmm0            /* min vs tiny */
        jb      .Lzeroflux

        /* sound speeds */
        vmovsd  40(%rsp), %xmm1
        vmulsd  32(%rsp), %xmm1, %xmm1
        vdivsd  0(%rsp), %xmm1, %xmm1
        vsqrtsd %xmm1, %xmm1, %xmm1         /* cL */
        vmovsd  96(%rsp), %xmm2
        vmulsd  88(%rsp), %xmm2, %xmm2
        vdivsd  56(%rsp), %xmm2, %xmm2
        vsqrtsd %xmm2, %xmm2, %xmm2         /* cR */

        vmovsd  8(%rsp), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm4         /* uL - cL */
        vaddsd  %xmm1, %xmm3, %xmm5         /* uL + cL */
        vmovsd  64(%rsp), %xmm6
        vsubsd  %xmm2, %xmm6, %xmm7         /* uR - cR */
        vaddsd  %xmm2, %xmm6, %xmm8         /* uR + cR */
        vminsd  %xmm7, %xmm4, %xmm4         /* SL */
        vmaxsd  %xmm8, %xmm5, %xmm5         /* SR */
        vmovsd  %xmm4, 384(%rsp)
        vmovsd  %xmm5, 392(%rsp)

        /* ---- U_L ---- */
        vmovsd  0(%rsp), %xmm0
        vmovsd  %xmm0, 184(%rsp)
        vmulsd  8(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 192(%rsp)
        vmulsd  16(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 200(%rsp)
        vmulsd  24(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 208(%rsp)
        vmovsd  8(%rsp), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vmovsd  16(%rsp), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vmovsd  24(%rsp), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmulsd  .LC050(%rip), %xmm1, %xmm1
        vaddsd  48(%rsp), %xmm1, %xmm1
        vmovsd  %xmm1, 216(%rsp)

        /* ---- F_L ---- */
        vmovsd  8(%rsp), %xmm4              /* uL */
        vmovsd  184(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 264(%rsp)
        vmovsd  192(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  32(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 272(%rsp)
        vmovsd  200(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 280(%rsp)
        vmovsd  208(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 288(%rsp)
        vmovsd  216(%rsp), %xmm0
        vaddsd  32(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 296(%rsp)

        /* ---- U_R ---- */
        vmovsd  56(%rsp), %xmm0
        vmovsd  %xmm0, 224(%rsp)
        vmulsd  64(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 232(%rsp)
        vmulsd  72(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 240(%rsp)
        vmulsd  80(%rsp), %xmm0, %xmm1
        vmovsd  %xmm1, 248(%rsp)
        vmovsd  64(%rsp), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vmovsd  72(%rsp), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vmovsd  80(%rsp), %xmm3
        vmulsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmulsd  .LC050(%rip), %xmm1, %xmm1
        vaddsd  104(%rsp), %xmm1, %xmm1
        vmovsd  %xmm1, 256(%rsp)

        /* ---- F_R ---- */
        vmovsd  64(%rsp), %xmm4             /* uR */
        vmovsd  224(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 304(%rsp)
        vmovsd  232(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  88(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 312(%rsp)
        vmovsd  240(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 320(%rsp)
        vmovsd  248(%rsp), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 328(%rsp)
        vmovsd  256(%rsp), %xmm0
        vaddsd  88(%rsp), %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 336(%rsp)

        /* ---- dispatch ---- */
        leaq    (%r13,%r15,8), %r10         /* &shock[f] */
        testq   %r14, %r14
        jz      .Lnohyb
        cmpq    $0, (%r10)
        jne     .Lhyb
        cmpq    $0, 8(%r10)
        jne     .Lhyb
.Lnohyb:
        vmovsd  384(%rsp), %xmm0
        vcomisd .LC0(%rip), %xmm0
        jae     .LcopyL                     /* SL >= 0 */
        vmovsd  392(%rsp), %xmm0
        vcomisd .LC0(%rip), %xmm0
        jb      .LcopyR                     /* SR < 0 */
        jmp     .Lhllc
.Lhyb:
        vmovsd  384(%rsp), %xmm0
        vcomisd .LC0(%rip), %xmm0
        ja      .LcopyL                     /* SL > 0 */
        vmovsd  392(%rsp), %xmm0
        vcomisd .LC0(%rip), %xmm0
        jb      .LcopyR                     /* SR < 0 */
        /* ---- pure HLL for shocked faces ---- */
        vmovsd  384(%rsp), %xmm8            /* SL */
        vmovsd  392(%rsp), %xmm9            /* SR */
        vmulsd  %xmm9, %xmm8, %xmm10        /* SL*SR */
        vsubsd  %xmm8, %xmm9, %xmm11        /* SR - SL */

        vmovsd  264(%rsp), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  304(%rsp), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  224(%rsp), %xmm2
        vsubsd  184(%rsp), %xmm2, %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, 344(%rsp)

        vmovsd  272(%rsp), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  312(%rsp), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  232(%rsp), %xmm2
        vsubsd  192(%rsp), %xmm2, %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, 352(%rsp)

        vmovsd  280(%rsp), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  320(%rsp), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  240(%rsp), %xmm2
        vsubsd  200(%rsp), %xmm2, %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, 360(%rsp)

        vmovsd  288(%rsp), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  328(%rsp), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  248(%rsp), %xmm2
        vsubsd  208(%rsp), %xmm2, %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, 368(%rsp)

        vmovsd  296(%rsp), %xmm0
        vmulsd  %xmm9, %xmm0, %xmm0
        vmovsd  336(%rsp), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  256(%rsp), %xmm2
        vsubsd  216(%rsp), %xmm2, %xmm2
        vmulsd  %xmm10, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm11, %xmm0, %xmm0
        vmovsd  %xmm0, 376(%rsp)
        jmp     .Lvisc

        /* ---- F = F_L ---- */
.LcopyL:
        vmovsd  264(%rsp), %xmm0
        vmovsd  %xmm0, 344(%rsp)
        vmovsd  272(%rsp), %xmm0
        vmovsd  %xmm0, 352(%rsp)
        vmovsd  280(%rsp), %xmm0
        vmovsd  %xmm0, 360(%rsp)
        vmovsd  288(%rsp), %xmm0
        vmovsd  %xmm0, 368(%rsp)
        vmovsd  296(%rsp), %xmm0
        vmovsd  %xmm0, 376(%rsp)
        jmp     .Lvisc

        /* ---- F = F_R ---- */
.LcopyR:
        vmovsd  304(%rsp), %xmm0
        vmovsd  %xmm0, 344(%rsp)
        vmovsd  312(%rsp), %xmm0
        vmovsd  %xmm0, 352(%rsp)
        vmovsd  320(%rsp), %xmm0
        vmovsd  %xmm0, 360(%rsp)
        vmovsd  328(%rsp), %xmm0
        vmovsd  %xmm0, 368(%rsp)
        vmovsd  336(%rsp), %xmm0
        vmovsd  %xmm0, 376(%rsp)
        jmp     .Lvisc

        /* ---- HLLC ---- */
.Lhllc:
        vmovsd  384(%rsp), %xmm0            /* SL */
        vsubsd  8(%rsp), %xmm0, %xmm0
        vmulsd  0(%rsp), %xmm0, %xmm0       /* lm */
        vmovsd  %xmm0, 400(%rsp)

        vmovsd  392(%rsp), %xmm1            /* SR */
        vsubsd  64(%rsp), %xmm1, %xmm1
        vmulsd  56(%rsp), %xmm1, %xmm1      /* rm */
        vmovsd  %xmm1, 408(%rsp)

        vmulsd  64(%rsp), %xmm1, %xmm2      /* rm*uR */
        vmulsd  8(%rsp), %xmm0, %xmm3       /* lm*uL */
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  32(%rsp), %xmm2, %xmm2
        vsubsd  88(%rsp), %xmm2, %xmm2
        vsubsd  %xmm0, %xmm1, %xmm3         /* rm - lm */
        vdivsd  %xmm3, %xmm2, %xmm2         /* qs */
        vmovsd  %xmm2, 416(%rsp)

        vsubsd  8(%rsp), %xmm2, %xmm3       /* qs - uL */
        vmulsd  %xmm0, %xmm3, %xmm3
        vaddsd  32(%rsp), %xmm3, %xmm3      /* ps */
        vmovsd  %xmm3, 424(%rsp)

        xorl    %r8d, %r8d                  /* state offset  */
        xorl    %r9d, %r9d                  /* U/F offset    */
        vmovsd  384(%rsp), %xmm15           /* S = SL */
        vcomisd .LC0(%rip), %xmm2           /* qs ? 0 */
        jae     .LKsel
        movl    $56, %r8d
        movl    $40, %r9d
        vmovsd  392(%rsp), %xmm15           /* S = SR */
.LKsel:
        vmovsd  %xmm15, %xmm0
        vsubsd  8(%rsp,%r8), %xmm0, %xmm0   /* nk = S - uK */
        vmovsd  %xmm0, 432(%rsp)
        vmovsd  %xmm15, %xmm1
        vsubsd  416(%rsp), %xmm1, %xmm1     /* dk = S - qs */
        vmovsd  %xmm1, 440(%rsp)

        vmovsd  (%rsp,%r8), %xmm2           /* rhoK */
        vmulsd  %xmm0, %xmm2, %xmm2
        vdivsd  %xmm1, %xmm2, %xmm2         /* Us[0] */
        vmulsd  416(%rsp), %xmm2, %xmm3     /* Us[1] = Us[0]*qs */
        vmovsd  200(%rsp,%r9), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vdivsd  %xmm1, %xmm4, %xmm4         /* Us[2] */
        vmovsd  208(%rsp,%r9), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vdivsd  %xmm1, %xmm5, %xmm5         /* Us[3] */
        vmovsd  216(%rsp,%r9), %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vmovsd  424(%rsp), %xmm7
        vmulsd  416(%rsp), %xmm7, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  32(%rsp,%r8), %xmm7
        vmulsd  8(%rsp,%r8), %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vdivsd  %xmm1, %xmm6, %xmm6         /* Us[4] */

        /* F = F_K + S*(Us - U_K) */
        vmovsd  184(%rsp,%r9), %xmm7
        vsubsd  %xmm7, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  264(%rsp,%r9), %xmm2, %xmm2
        vmovsd  %xmm2, 344(%rsp)

        vmovsd  192(%rsp,%r9), %xmm7
        vsubsd  %xmm7, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vaddsd  272(%rsp,%r9), %xmm3, %xmm3
        vmovsd  %xmm3, 352(%rsp)

        vmovsd  200(%rsp,%r9), %xmm7
        vsubsd  %xmm7, %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  280(%rsp,%r9), %xmm4, %xmm4
        vmovsd  %xmm4, 360(%rsp)

        vmovsd  208(%rsp,%r9), %xmm7
        vsubsd  %xmm7, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  288(%rsp,%r9), %xmm5, %xmm5
        vmovsd  %xmm5, 368(%rsp)

        vmovsd  216(%rsp,%r9), %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm15, %xmm6, %xmm6
        vaddsd  296(%rsp,%r9), %xmm6, %xmm6
        vmovsd  %xmm6, 376(%rsp)
        jmp     .Lvisc

        /* ---- degenerate state: zero flux ---- */
.Lzeroflux:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 344(%rsp)
        vmovsd  %xmm0, 352(%rsp)
        vmovsd  %xmm0, 360(%rsp)
        vmovsd  %xmm0, 368(%rsp)
        vmovsd  %xmm0, 376(%rsp)

        /* ---- artificial viscosity and store ---- */
.Lvisc:
        vmovsd  176(%rsp), %xmm8            /* cvisc */
        vcomisd .LC0(%rip), %xmm8
        je      .Lstore

        vmovsd  120(%r11), %xmm0            /* u[f-1] */
        vmovsd  176(%r11), %xmm1            /* u[f]   */
        vsubsd  %xmm1, %xmm0, %xmm0
        vmaxsd  .LC0(%rip), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm8         /* nu */

        vmovsd  112(%r11), %xmm0
        vsubsd  168(%r11), %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  344(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 344(%rsp)

        vmovsd  112(%r11), %xmm0
        vmulsd  120(%r11), %xmm0, %xmm0
        vmovsd  168(%r11), %xmm1
        vmulsd  176(%r11), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  352(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 352(%rsp)

        vmovsd  112(%r11), %xmm0
        vmulsd  128(%r11), %xmm0, %xmm0
        vmovsd  168(%r11), %xmm1
        vmulsd  184(%r11), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  360(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 360(%rsp)

        vmovsd  112(%r11), %xmm0
        vmulsd  136(%r11), %xmm0, %xmm0
        vmovsd  168(%r11), %xmm1
        vmulsd  192(%r11), %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  368(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 368(%rsp)

        /* energy of C_A */
        vmovsd  120(%r11), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vmovsd  128(%r11), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vmovsd  136(%r11), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  112(%r11), %xmm0, %xmm0
        vmulsd  .LC050(%rip), %xmm0, %xmm0
        vaddsd  160(%r11), %xmm0, %xmm10    /* C_A[4] */

        /* energy of C_B */
        vmovsd  176(%r11), %xmm0
        vmulsd  %xmm0, %xmm0, %xmm0
        vmovsd  184(%r11), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vmovsd  192(%r11), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vmulsd  168(%r11), %xmm0, %xmm0
        vmulsd  .LC050(%rip), %xmm0, %xmm0
        vaddsd  216(%r11), %xmm0, %xmm11    /* C_B[4] */

        vsubsd  %xmm11, %xmm10, %xmm0
        vmulsd  %xmm8, %xmm0, %xmm0
        vaddsd  376(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 376(%rsp)

.Lstore:
        vmovsd  344(%rsp), %xmm0
        vmovsd  %xmm0, 0(%rbp)
        vmovsd  352(%rsp), %xmm0
        vmovsd  %xmm0, 8(%rbp)
        vmovsd  360(%rsp), %xmm0
        vmovsd  %xmm0, 16(%rbp)
        vmovsd  368(%rsp), %xmm0
        vmovsd  %xmm0, 24(%rbp)
        vmovsd  376(%rsp), %xmm0
        vmovsd  %xmm0, 32(%rbp)

        /* ---- next face ---- */
        addq    $56, %r11                   /* B += 56  */
        addq    $40, %rbp                   /* flux += 5 */
        incq    %r15
        cmpq    %rbx, %r15
        jle     .Lface

        addq    $456, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

/* ------------------- constants ------------------- */
        .section .rodata
        .p2align 4
.LABS:  .quad   0x7fffffffffffffff
        .quad   0x0000000000000000
        .p2align 3
.LC0:   .double 0.0
.LC1:   .double 1.0
.LC2:   .double 2.0
.LC3:   .double 3.0
.LC4:   .double 4.0
.LC5:   .double 5.0
.LC6:   .double 6.0
.LC7:   .double 7.0
.LC11:  .double 11.0
.LC25:  .double 0.25
.LCw10: .double 0.1
.LCw60: .double 0.6
.LCw30: .double 0.3
.LC010: .double 0.10
.LC050: .double 0.50
.LC075: .double 0.75
.LC085: .double 0.85
.LC1312:.double 1.0833333333333333
.LC1E99:.double 1e-99
.LC1E36:.double 1e-36

        .section .note.GNU-stack,"",@progbits
