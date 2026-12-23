/*
 *  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux);
 *
 *  System V AMD64 ABI:
 *      rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *      xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
 *
 *  q holds 7 doubles (rho,u,v,w,p,gamma,eint) per cell, cells -4..n+3.
 *  Cell i starts at q + 56*(i+4).
 *
 *  Working stack frame (512 bytes):
 *      0   n                 8   hybrid        16  cvisc      24  tiny
 *      32  smalldens         40  smallpres     48  coef       56  1-coef
 *      64  prevR[0..6]  (right face state of cell c-1)
 *      120 L[0..6]     (left  face state of cell c)
 *      176 R[0..6]     (right face state of cell c)
 *      232 b1|c1       240 b2|c2      248 b3|c3
 *      256 UL[0..4]    296 UR[0..4]   (later U_A, U_B for viscosity)
 *      336 FL[0..4]    376 FR[0..4]
 *      416 SL 424 SR 432 qs 440 ps 448 csL 456 E_L 464 csR 472 E_R 480 r 488 S-qs
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        subq    $512, %rsp
        movq    %rdi, 0(%rsp)            /* n */
        movq    %rcx, 8(%rsp)            /* hybrid */
        movsd   %xmm3, 16(%rsp)          /* cvisc */
        movsd   %xmm0, 24(%rsp)          /* tiny */
        movsd   %xmm1, 32(%rsp)          /* smalldens */
        movsd   %xmm2, 40(%rsp)          /* smallpres */

        leaq    168(%rsi), %r11          /* &q[7*(c+4)] for c = -1 */
        movq    $-1, %r9
        jmp     .Ltest

.Lcell:
        /* ================= 1. flattening coefficient ================= */
        movsd   .LC_one(%rip), %xmm10    /* running min */
        leaq    -56(%r11), %rax          /* &q[7*(j+4)] for j = c-1 */
        movl    $3, %ecx                 /* j = c-1, c, c+1 */
.Lflat:
        /* d = |p_{j+1} - p_{j-1}| */
        movsd   88(%rax), %xmm0
        subsd   -24(%rax), %xmm0
        andpd   .LC_abs(%rip), %xmm0
        /* denominator = max(|p_{j+2} - p_{j-2}|, 1e-99) */
        movsd   144(%rax), %xmm1
        subsd   -80(%rax), %xmm1
        andpd   .LC_abs(%rip), %xmm1
        maxsd   .LC_1e99(%rip), %xmm1
        /* beta = d / denominator */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        /* z = d / (gamma_j * p_j) */
        movsd   40(%rax), %xmm3
        mulsd   32(%rax), %xmm3
        divsd   %xmm3, %xmm0
        /* if u_{j+1} < u_{j-1} ... */
        movsd   64(%rax), %xmm4
        comisd  -48(%rax), %xmm4
        jae     .Lflat1                  /* ... else value = 1 */
        movsd   .LC_085(%rip), %xmm5
        subsd   %xmm2, %xmm5             /* 0.85 - beta */
        divsd   .LC_01(%rip), %xmm5      /* /(0.85-0.75) */
        maxsd   .LC_zero(%rip), %xmm5
        minsd   .LC_one(%rip), %xmm5     /* clamp to [0,1] */
        movsd   .LC_075(%rip), %xmm6
        subsd   %xmm0, %xmm6             /* 0.75 - z */
        divsd   .LC_half(%rip), %xmm6    /* /(0.75-0.25) */
        minsd   .LC_one(%rip), %xmm6     /* cap at 1 */
        maxsd   %xmm6, %xmm5             /* max of the two */
        minsd   %xmm5, %xmm10            /* min over j */
.Lflat1:
        addq    $56, %rax
        decl    %ecx
        jnz     .Lflat
        movsd   %xmm10, 48(%rsp)         /* coef */
        movsd   .LC_one(%rip), %xmm0
        subsd   %xmm10, %xmm0
        movsd   %xmm0, 56(%rsp)          /* 1 - coef */

        /* ================= 2. WENO5 reconstruction ================= */
        movq    %r11, %rax
        xorl    %ecx, %ecx
.Lrec:
        movsd   -112(%rax), %xmm0        /* s0 */
        movsd   -56(%rax), %xmm1         /* s1 */
        movsd   (%rax), %xmm2            /* s2 */
        movsd   56(%rax), %xmm3          /* s3 */
        movsd   112(%rax), %xmm4         /* s4 */

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5             /* 2 s1 */
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6             /* e1 */
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        addsd   %xmm5, %xmm5             /* 4 s1 */
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7             /* s0 - 4 s1 */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5             /* 2 s2 */
        addsd   %xmm2, %xmm5             /* 3 s2 */
        addsd   %xmm5, %xmm7             /* f1 */
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quart(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 232(%rsp)         /* b1 */

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm1, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm3, %xmm6             /* e2 */
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        movsd   %xmm1, %xmm7
        subsd   %xmm3, %xmm7             /* f2 */
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quart(%rip), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm6, 240(%rsp)         /* b2 */

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5             /* 2 s3 */
        movsd   %xmm2, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm4, %xmm6             /* e3 */
        mulsd   %xmm6, %xmm6
        mulsd   .LC_13_12(%rip), %xmm6
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5             /* 2 s2 */
        addsd   %xmm2, %xmm5             /* 3 s2 */
        movsd   %xmm3, %xmm7
        addsd   %xmm7, %xmm7             /* 2 s3 */
        addsd   %xmm7, %xmm7             /* 4 s3 */
        subsd   %xmm7, %xmm5
        addsd   %xmm4, %xmm5             /* f3 */
        mulsd   %xmm5, %xmm5
        mulsd   .LC_quart(%rip), %xmm5
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 248(%rsp)         /* b3 */

        /* tau = |b1 - b3| ; c_k = 1 + tau/(b_k + 1e-36) */
        movsd   232(%rsp), %xmm5
        subsd   248(%rsp), %xmm5
        andpd   .LC_abs(%rip), %xmm5     /* tau */
        movsd   232(%rsp), %xmm6
        addsd   .LC_1e36(%rip), %xmm6
        movsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .LC_one(%rip), %xmm7
        movsd   %xmm7, 232(%rsp)         /* c1 */
        movsd   240(%rsp), %xmm6
        addsd   .LC_1e36(%rip), %xmm6
        movsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .LC_one(%rip), %xmm7
        movsd   %xmm7, 240(%rsp)         /* c2 */
        movsd   248(%rsp), %xmm6
        addsd   .LC_1e36(%rip), %xmm6
        movsd   %xmm5, %xmm7
        divsd   %xmm6, %xmm7
        addsd   .LC_one(%rip), %xmm7
        movsd   %xmm7, 248(%rsp)         /* c3 */

        /* right face value, weights 0.1*c1, 0.6*c2, 0.3*c3 */
        movsd   232(%rsp), %xmm5
        mulsd   .LC_01(%rip), %xmm5      /* w1 */
        movsd   240(%rsp), %xmm6
        mulsd   .LC_w06(%rip), %xmm6     /* w2 */
        movsd   248(%rsp), %xmm7
        mulsd   .LC_w03(%rip), %xmm7     /* w3 */
        movsd   %xmm5, %xmm8
        addsd   %xmm6, %xmm8
        addsd   %xmm7, %xmm8             /* sum of weights */
        movsd   %xmm0, %xmm9
        addsd   %xmm9, %xmm9             /* 2 s0 */
        movsd   %xmm1, %xmm10
        mulsd   .LC_7(%rip), %xmm10
        subsd   %xmm10, %xmm9
        movsd   %xmm2, %xmm10
        mulsd   .LC_11(%rip), %xmm10
        addsd   %xmm10, %xmm9
        divsd   .LC_6(%rip), %xmm9       /* (2s0-7s1+11s2)/6 */
        mulsd   %xmm9, %xmm5
        movsd   %xmm2, %xmm9
        mulsd   .LC_5(%rip), %xmm9
        subsd   %xmm1, %xmm9
        movsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        divsd   .LC_6(%rip), %xmm9       /* (-s1+5s2+2s3)/6 */
        mulsd   %xmm9, %xmm6
        addsd   %xmm6, %xmm5
        movsd   %xmm2, %xmm9
        addsd   %xmm9, %xmm9
        movsd   %xmm3, %xmm10
        mulsd   .LC_5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm4, %xmm9
        divsd   .LC_6(%rip), %xmm9       /* (2s2+5s3-s4)/6 */
        mulsd   %xmm9, %xmm7
        addsd   %xmm7, %xmm5
        divsd   %xmm8, %xmm5             /* right face value */

        /* left face value, weights 0.3*c1, 0.6*c2, 0.1*c3 */
        movsd   232(%rsp), %xmm6
        mulsd   .LC_w03(%rip), %xmm6
        movsd   240(%rsp), %xmm7
        mulsd   .LC_w06(%rip), %xmm7
        movsd   248(%rsp), %xmm8
        mulsd   .LC_01(%rip), %xmm8
        movsd   %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9
        movsd   %xmm1, %xmm10
        mulsd   .LC_5(%rip), %xmm10
        subsd   %xmm0, %xmm10
        movsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC_6(%rip), %xmm10      /* (-s0+5s1+2s2)/6 */
        mulsd   %xmm10, %xmm6
        movsd   %xmm1, %xmm10
        addsd   %xmm10, %xmm10
        movsd   %xmm2, %xmm11
        mulsd   .LC_5(%rip), %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm3, %xmm10
        divsd   .LC_6(%rip), %xmm10      /* (2s1+5s2-s3)/6 */
        mulsd   %xmm10, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm2, %xmm10
        mulsd   .LC_11(%rip), %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .LC_7(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        divsd   .LC_6(%rip), %xmm10      /* (11s2-7s3+2s4)/6 */
        mulsd   %xmm10, %xmm8
        addsd   %xmm8, %xmm6
        divsd   %xmm9, %xmm6             /* left face value */

        /* mix with cell value */
        movsd   56(%rsp), %xmm7
        mulsd   %xmm2, %xmm7             /* (1-coef) s2 */
        mulsd   48(%rsp), %xmm5
        addsd   %xmm7, %xmm5             /* right */
        mulsd   48(%rsp), %xmm6
        addsd   %xmm7, %xmm6             /* left */

        /* extremum: if (right-s2)*(s2-left) <= 0 both become s2 */
        movsd   %xmm5, %xmm8
        subsd   %xmm2, %xmm8
        movsd   %xmm2, %xmm9
        subsd   %xmm6, %xmm9
        mulsd   %xmm9, %xmm8
        comisd  .LC_zero(%rip), %xmm8
        jbe     .Lrecmono
        jmp     .Lrecst
.Lrecmono:
        movsd   %xmm2, %xmm5
        movsd   %xmm2, %xmm6
.Lrecst:
        movsd   %xmm5, 176(%rsp,%rcx,8)  /* R[v] */
        movsd   %xmm6, 120(%rsp,%rcx,8)  /* L[v] */
        addq    $8, %rax
        incl    %ecx
        cmpl    $7, %ecx
        jl      .Lrec

        /* floors on density and pressure */
        movsd   120(%rsp), %xmm0
        maxsd   32(%rsp), %xmm0
        movsd   %xmm0, 120(%rsp)
        movsd   176(%rsp), %xmm0
        maxsd   32(%rsp), %xmm0
        movsd   %xmm0, 176(%rsp)
        movsd   152(%rsp), %xmm0
        maxsd   40(%rsp), %xmm0
        movsd   %xmm0, 152(%rsp)
        movsd   208(%rsp), %xmm0
        maxsd   40(%rsp), %xmm0
        movsd   %xmm0, 208(%rsp)

        /* face f = c only exists for c >= 0 */
        testq   %r9, %r9
        js      .Lnext

        leaq    (%r9,%r9,4), %r10
        leaq    (%r8,%r10,8), %r10       /* &flux[5*c] */

        /* ================= 3. Riemann solver ================= */
        /* ---- left state (L) ---- */
        movsd   120(%rsp), %xmm0         /* rhoL */
        movsd   128(%rsp), %xmm1         /* uL */
        movsd   136(%rsp), %xmm2         /* vL */
        movsd   144(%rsp), %xmm3         /* wL */
        movsd   152(%rsp), %xmm4         /* pL */
        movsd   160(%rsp), %xmm5         /* gL */
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 448(%rsp)         /* csL */
        movsd   168(%rsp), %xmm6         /* eL */
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   .LC_half(%rip), %xmm7
        addsd   %xmm6, %xmm7             /* E_L */
        movsd   %xmm7, 456(%rsp)
        movsd   %xmm0, 256(%rsp)         /* UL[0] */
        movsd   %xmm1, %xmm6
        mulsd   %xmm0, %xmm6             /* rhoL uL */
        movsd   %xmm6, 264(%rsp)         /* UL[1] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 272(%rsp)         /* UL[2] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 280(%rsp)         /* UL[3] */
        movsd   %xmm7, 288(%rsp)         /* UL[4] */
        movsd   %xmm6, 336(%rsp)         /* FL[0] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 344(%rsp)         /* FL[1] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 352(%rsp)         /* FL[2] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 360(%rsp)         /* FL[3] */
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 368(%rsp)         /* FL[4] */

        /* ---- right state (prevR) ---- */
        movsd   64(%rsp), %xmm0          /* rhoR */
        movsd   72(%rsp), %xmm1          /* uR */
        movsd   80(%rsp), %xmm2          /* vR */
        movsd   88(%rsp), %xmm3          /* wR */
        movsd   96(%rsp), %xmm4          /* pR */
        movsd   104(%rsp), %xmm5         /* gR */
        mulsd   %xmm4, %xmm5
        divsd   %xmm0, %xmm5
        sqrtsd  %xmm5, %xmm5
        movsd   %xmm5, 464(%rsp)         /* csR */
        movsd   112(%rsp), %xmm6         /* eR */
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   .LC_half(%rip), %xmm7
        addsd   %xmm6, %xmm7             /* E_R */
        movsd   %xmm7, 472(%rsp)
        movsd   %xmm0, 296(%rsp)         /* UR[0] */
        movsd   %xmm1, %xmm6
        mulsd   %xmm0, %xmm6             /* rhoR uR */
        movsd   %xmm6, 304(%rsp)         /* UR[1] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 312(%rsp)         /* UR[2] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 320(%rsp)         /* UR[3] */
        movsd   %xmm7, 328(%rsp)         /* UR[4] */
        movsd   %xmm6, 376(%rsp)         /* FR[0] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm1, %xmm8
        addsd   %xmm4, %xmm8
        movsd   %xmm8, 384(%rsp)         /* FR[1] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 392(%rsp)         /* FR[2] */
        movsd   %xmm6, %xmm8
        mulsd   %xmm3, %xmm8
        movsd   %xmm8, 400(%rsp)         /* FR[3] */
        addsd   %xmm4, %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 408(%rsp)         /* FR[4] */

        /* Davis wave speeds */
        movsd   128(%rsp), %xmm0
        subsd   448(%rsp), %xmm0
        movsd   72(%rsp), %xmm1
        subsd   464(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, 416(%rsp)         /* SL */
        movsd   128(%rsp), %xmm0
        addsd   448(%rsp), %xmm0
        movsd   72(%rsp), %xmm1
        addsd   464(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, 424(%rsp)         /* SR */

        /* tiny check: 0 < value < tiny  ->  zero flux */
        movsd   24(%rsp), %xmm15
        movsd   120(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     1f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
1:      movsd   64(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     2f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
2:      movsd   152(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     3f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
3:      movsd   96(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jbe     4f
        comisd  %xmm15, %xmm0
        jb      .Lzeroflux
4:

        /* solver select */
        cmpq    $0, 8(%rsp)
        je      .Lhllc
        movq    (%rdx,%r9,8), %rdi       /* shock[f] */
        orq     8(%rdx,%r9,8), %rdi      /* or shock[f+1] */
        jne     .Lhll

        /* ---- HLLC ---- */
.Lhllc:
        movsd   416(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jae     .LfluxFL

        /* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR)
               / (rhoR (SR-uR) - rhoL (SL-uL)) */
        movsd   424(%rsp), %xmm0
        subsd   72(%rsp), %xmm0          /* SR - uR */
        movsd   416(%rsp), %xmm1
        subsd   128(%rsp), %xmm1         /* SL - uL */
        movsd   64(%rsp), %xmm2          /* rhoR */
        movsd   %xmm2, %xmm3
        mulsd   %xmm0, %xmm3             /* rhoR (SR-uR) */
        mulsd   72(%rsp), %xmm2
        mulsd   %xmm0, %xmm2             /* rhoR uR (SR-uR) */
        movsd   120(%rsp), %xmm4         /* rhoL */
        movsd   %xmm4, %xmm5
        mulsd   %xmm1, %xmm5             /* rhoL (SL-uL) */
        mulsd   128(%rsp), %xmm4
        mulsd   %xmm1, %xmm4             /* rhoL uL (SL-uL) */
        subsd   %xmm4, %xmm2
        addsd   152(%rsp), %xmm2
        subsd   96(%rsp), %xmm2
        subsd   %xmm5, %xmm3
        divsd   %xmm3, %xmm2             /* qs */
        movsd   %xmm2, 432(%rsp)
        /* ps = rhoL (SL-uL)(qs-uL) + pL */
        movsd   %xmm2, %xmm0
        subsd   128(%rsp), %xmm0
        mulsd   %xmm5, %xmm0
        addsd   152(%rsp), %xmm0
        movsd   %xmm0, 440(%rsp)         /* ps */

        comisd  .LC_zero(%rip), %xmm2
        jae     .LstarL                  /* qs >= 0 : left side, S = SL */
        movsd   424(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jae     .LstarR                  /* qs < 0 and SR >= 0 : right side */
        jmp     .LfluxFR                 /* SR < 0 */

        /* ---- HLL (hybrid + shock) ---- */
.Lhll:
        movsd   416(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        ja      .LfluxFL                 /* SL > 0 */
        movsd   424(%rsp), %xmm0
        comisd  .LC_zero(%rip), %xmm0
        jb      .LfluxFR                 /* SR < 0 */
        movsd   424(%rsp), %xmm1         /* SR */
        movsd   416(%rsp), %xmm3         /* SL */
        movsd   %xmm1, %xmm4
        mulsd   %xmm3, %xmm4             /* SR*SL */
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5             /* SR - SL */
        xorl    %ecx, %ecx
.Lhllv:
        movsd   336(%rsp,%rcx,8), %xmm0
        mulsd   %xmm1, %xmm0
        movsd   376(%rsp,%rcx,8), %xmm2
        mulsd   %xmm3, %xmm2
        subsd   %xmm2, %xmm0
        movsd   296(%rsp,%rcx,8), %xmm2
        subsd   256(%rsp,%rcx,8), %xmm2
        mulsd   %xmm4, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm5, %xmm0
        movsd   %xmm0, (%r10,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lhllv
        jmp     .Lvisc

        /* ---- star state with S = SL, side = left ---- */
.LstarL:
        movsd   416(%rsp), %xmm15        /* S */
        movsd   %xmm15, %xmm0
        subsd   432(%rsp), %xmm0         /* S - qs */
        movsd   %xmm0, 488(%rsp)
        movsd   %xmm15, %xmm1
        subsd   128(%rsp), %xmm1         /* S - u */
        divsd   %xmm0, %xmm1             /* r */
        movsd   %xmm1, 480(%rsp)
        movsd   120(%rsp), %xmm2
        mulsd   %xmm1, %xmm2             /* rho r */
        subsd   256(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   336(%rsp), %xmm2
        movsd   %xmm2, 0(%r10)
        movsd   120(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   432(%rsp), %xmm2         /* rho r qs */
        subsd   264(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   344(%rsp), %xmm2
        movsd   %xmm2, 8(%r10)
        movsd   120(%rsp), %xmm2
        mulsd   136(%rsp), %xmm2         /* rho v */
        mulsd   %xmm1, %xmm2
        subsd   272(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   352(%rsp), %xmm2
        movsd   %xmm2, 16(%r10)
        movsd   120(%rsp), %xmm2
        mulsd   144(%rsp), %xmm2         /* rho w */
        mulsd   %xmm1, %xmm2
        subsd   280(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   360(%rsp), %xmm2
        movsd   %xmm2, 24(%r10)
        movsd   456(%rsp), %xmm2         /* E */
        mulsd   %xmm1, %xmm2             /* E r */
        movsd   440(%rsp), %xmm3         /* ps */
        mulsd   432(%rsp), %xmm3         /* ps qs */
        movsd   152(%rsp), %xmm4
        mulsd   128(%rsp), %xmm4         /* p u */
        subsd   %xmm4, %xmm3
        divsd   488(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        subsd   288(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   368(%rsp), %xmm2
        movsd   %xmm2, 32(%r10)
        jmp     .Lvisc

        /* ---- star state with S = SR, side = right ---- */
.LstarR:
        movsd   424(%rsp), %xmm15        /* S */
        movsd   %xmm15, %xmm0
        subsd   432(%rsp), %xmm0         /* S - qs */
        movsd   %xmm0, 488(%rsp)
        movsd   %xmm15, %xmm1
        subsd   72(%rsp), %xmm1          /* S - u */
        divsd   %xmm0, %xmm1             /* r */
        movsd   %xmm1, 480(%rsp)
        movsd   64(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   296(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   376(%rsp), %xmm2
        movsd   %xmm2, 0(%r10)
        movsd   64(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   432(%rsp), %xmm2
        subsd   304(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   384(%rsp), %xmm2
        movsd   %xmm2, 8(%r10)
        movsd   64(%rsp), %xmm2
        mulsd   80(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   312(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   392(%rsp), %xmm2
        movsd   %xmm2, 16(%r10)
        movsd   64(%rsp), %xmm2
        mulsd   88(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        subsd   320(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   400(%rsp), %xmm2
        movsd   %xmm2, 24(%r10)
        movsd   472(%rsp), %xmm2         /* E */
        mulsd   %xmm1, %xmm2
        movsd   440(%rsp), %xmm3
        mulsd   432(%rsp), %xmm3
        movsd   96(%rsp), %xmm4
        mulsd   72(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   488(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        subsd   328(%rsp), %xmm2
        mulsd   %xmm15, %xmm2
        addsd   408(%rsp), %xmm2
        movsd   %xmm2, 32(%r10)
        jmp     .Lvisc

        /* ---- trivial copies of FL / FR / zero flux ---- */
.LfluxFL:
        movsd   336(%rsp), %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   344(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   352(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   360(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   368(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        jmp     .Lvisc

.LfluxFR:
        movsd   376(%rsp), %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   384(%rsp), %xmm0
        movsd   %xmm0, 8(%r10)
        movsd   392(%rsp), %xmm0
        movsd   %xmm0, 16(%r10)
        movsd   400(%rsp), %xmm0
        movsd   %xmm0, 24(%r10)
        movsd   408(%rsp), %xmm0
        movsd   %xmm0, 32(%r10)
        jmp     .Lvisc

.Lzeroflux:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%r10)
        movsd   %xmm0, 8(%r10)
        movsd   %xmm0, 16(%r10)
        movsd   %xmm0, 24(%r10)
        movsd   %xmm0, 32(%r10)

        /* ================= 4. viscosity ================= */
.Lvisc:
        /* nu = cvisc * max(uA - uB, 0) */
        movsd   -48(%r11), %xmm0         /* uA (cell f-1) */
        subsd   8(%r11), %xmm0           /* - uB (cell f) */
        maxsd   .LC_zero(%rip), %xmm0
        mulsd   16(%rsp), %xmm0          /* * cvisc */
        movsd   %xmm0, 488(%rsp)

        /* conserved vector of cell A */
        movsd   -56(%r11), %xmm1
        movsd   -48(%r11), %xmm2
        movsd   -40(%r11), %xmm3
        movsd   -32(%r11), %xmm4
        movsd   -8(%r11), %xmm5
        movsd   %xmm1, 256(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 264(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, 272(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   %xmm6, 280(%rsp)
        movsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 288(%rsp)

        /* conserved vector of cell B */
        movsd   (%r11), %xmm1
        movsd   8(%r11), %xmm2
        movsd   16(%r11), %xmm3
        movsd   24(%r11), %xmm4
        movsd   48(%r11), %xmm5
        movsd   %xmm1, 296(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm2, %xmm6
        movsd   %xmm6, 304(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm3, %xmm6
        movsd   %xmm6, 312(%rsp)
        movsd   %xmm1, %xmm6
        mulsd   %xmm4, %xmm6
        movsd   %xmm6, 320(%rsp)
        movsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        addsd   %xmm7, %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   .LC_half(%rip), %xmm6
        addsd   %xmm5, %xmm6
        movsd   %xmm6, 328(%rsp)

        /* flux += nu * (U_A - U_B) */
        movsd   488(%rsp), %xmm8
        xorl    %ecx, %ecx
.Lviscv:
        movsd   256(%rsp,%rcx,8), %xmm0
        subsd   296(%rsp,%rcx,8), %xmm0
        mulsd   %xmm8, %xmm0
        addsd   (%r10,%rcx,8), %xmm0
        movsd   %xmm0, (%r10,%rcx,8)
        incl    %ecx
        cmpl    $5, %ecx
        jl      .Lviscv

        /* ---- advance to next cell ---- */
.Lnext:
        movq    176(%rsp), %rax
        movq    %rax, 64(%rsp)
        movq    184(%rsp), %rax
        movq    %rax, 72(%rsp)
        movq    192(%rsp), %rax
        movq    %rax, 80(%rsp)
        movq    200(%rsp), %rax
        movq    %rax, 88(%rsp)
        movq    208(%rsp), %rax
        movq    %rax, 96(%rsp)
        movq    216(%rsp), %rax
        movq    %rax, 104(%rsp)
        movq    224(%rsp), %rax
        movq    %rax, 112(%rsp)
        incq    %r9
        addq    $56, %r11

.Ltest:
        cmpq    0(%rsp), %r9
        jle     .Lcell

        addq    $512, %rsp
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_zero:
        .double 0.0
.LC_one:
        .double 1.0
.LC_half:
        .double 0.5
.LC_01:
        .double 0.1
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75
.LC_quart:
        .double 0.25
.LC_13_12:
        .double 1.0833333333333333
.LC_5:
        .double 5.0
.LC_6:
        .double 6.0
.LC_7:
        .double 7.0
.LC_11:
        .double 11.0
.LC_w03:
        .double 0.3
.LC_w06:
        .double 0.6
.LC_1e36:
        .double 1e-36
.LC_1e99:
        .double 1e-99
