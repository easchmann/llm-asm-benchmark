/* spark_faceflux: face fluxes along x for a compressible flow solver
 * call-id: 114907
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * rdi=n  rsi=q  rdx=shock  rcx=hybrid  xmm0=tiny xmm1=smalldens
 * xmm2=smallpres xmm3=cvisc  r8=flux
 */

        .section .rodata
        .align 32
.LAbs:      .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
            .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .align 32
.LOne:      .quad 0x3FF0000000000000, 0x3FF0000000000000
            .quad 0x3FF0000000000000, 0x3FF0000000000000
        .align 32
.LThree:    .quad 0x4008000000000000, 0x4008000000000000
            .quad 0x4008000000000000, 0x4008000000000000
        .align 32
.LFour:     .quad 0x4010000000000000, 0x4010000000000000
            .quad 0x4010000000000000, 0x4010000000000000
        .align 32
.LQ25:      .quad 0x3FD0000000000000, 0x3FD0000000000000   /* 0.25  */
            .quad 0x3FD0000000000000, 0x3FD0000000000000
        .align 32
.L1312:     .quad 0x3FF1555555555555, 0x3FF1555555555555   /* 13/12 */
            .quad 0x3FF1555555555555, 0x3FF1555555555555
        .align 32
.LEps36:    .double 1e-36, 1e-36, 1e-36, 1e-36
        .align 32
.L13:       .quad 0x3FD5555555555555, 0x3FD5555555555555   /* 1/3   */
            .quad 0x3FD5555555555555, 0x3FD5555555555555
        .align 32
.L76:       .quad 0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB   /* 7/6   */
            .quad 0x3FF2AAAAAAAAAAAB, 0x3FF2AAAAAAAAAAAB
        .align 32
.L116:      .quad 0x3FFD555555555555, 0x3FFD555555555555   /* 11/6  */
            .quad 0x3FFD555555555555, 0x3FFD555555555555
        .align 32
.L16:       .quad 0x3FC5555555555555, 0x3FC5555555555555   /* 1/6   */
            .quad 0x3FC5555555555555, 0x3FC5555555555555
        .align 32
.L56:       .quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB   /* 5/6   */
            .quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
        .align 32
.L01:       .quad 0x3FB999999999999A, 0x3FB999999999999A   /* 0.1   */
            .quad 0x3FB999999999999A, 0x3FB999999999999A
        .align 32
.L06:       .quad 0x3FE3333333333333, 0x3FE3333333333333   /* 0.6   */
            .quad 0x3FE3333333333333, 0x3FE3333333333333
        .align 32
.L03:       .quad 0x3FD3333333333333, 0x3FD3333333333333   /* 0.3   */
            .quad 0x3FD3333333333333, 0x3FD3333333333333
        .align 32
.LHalf:     .quad 0x3FE0000000000000, 0x3FE0000000000000
.LC085:     .double 0.85, 0.85
.LC075:     .double 0.75, 0.75
.LC010:     .quad 0x3FB9999999999998, 0x3FB9999999999998  /* 0.85-0.75 */
.LEta:      .double 1e-99, 1e-99

/* ------------------------------------------------------------------ */
        .text

/* ---- flattening f~_j ; \base = pointer to cell j, result -> \outoff(%rsp) */
.macro FLAT base, outoff
        vmovsd  88(\base), %xmm4
        vsubsd  -24(\base), %xmm4, %xmm4
        vandpd  .LAbs(%rip), %xmm4, %xmm4          /* dp = |p[j+1]-p[j-1]| */
        vmovsd  144(\base), %xmm5
        vsubsd  -80(\base), %xmm5, %xmm5
        vandpd  .LAbs(%rip), %xmm5, %xmm5
        vmaxsd  .LEta(%rip), %xmm5, %xmm5          /* max(eta,|p+2-p-2|) */
        vdivsd  %xmm5, %xmm4, %xmm6                /* b */
        vmovsd  .LC085(%rip), %xmm7
        vsubsd  %xmm6, %xmm7, %xmm6
        vdivsd  .LC010(%rip), %xmm6, %xmm6
        vminsd  .LOne(%rip), %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        vmaxsd  %xmm7, %xmm6, %xmm6                /* a_j */
        vmovsd  40(\base), %xmm8
        vmulsd  32(\base), %xmm8, %xmm8
        vdivsd  %xmm8, %xmm4, %xmm8                /* Z_j */
        vmovsd  .LC075(%rip), %xmm9
        vsubsd  %xmm8, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm9, %xmm9                /* /(0.75-0.25) */
        vminsd  .LOne(%rip), %xmm9, %xmm9
        vmaxsd  %xmm6, %xmm9, %xmm9
        vmovsd  64(\base), %xmm10
        vcmpsd  $1, -48(\base), %xmm10, %xmm11     /* u[j+1] < u[j-1] */
        vmovsd  .LOne(%rip), %xmm12
        vblendvpd %xmm11, %xmm9, %xmm12, %xmm9
        vmovsd  %xmm9, \outoff(%rsp)
.endm

/* ---- WENO reconstruction, 4 variables starting at byte \off of the cell */
.macro RECON off
        vmovupd \off-112(%r13), %ymm0              /* q_{-2} */
        vmovupd \off-56(%r13), %ymm1               /* q_{-1} */
        vmovupd \off(%r13), %ymm2                  /* q_0    */
        vmovupd \off+56(%r13), %ymm3               /* q_{+1} */
        vmovupd \off+112(%r13), %ymm4              /* q_{+2} */

        /* beta1 */
        vaddpd  %ymm1, %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  .L1312(%rip), %ymm5, %ymm5
        vmulpd  .LFour(%rip), %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm6
        vmulpd  .LThree(%rip), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  .LQ25(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        /* beta2 */
        vaddpd  %ymm2, %ymm2, %ymm6
        vsubpd  %ymm6, %ymm1, %ymm6
        vaddpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  .L1312(%rip), %ymm6, %ymm6
        vsubpd  %ymm3, %ymm1, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  .LQ25(%rip), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        /* beta3 */
        vaddpd  %ymm3, %ymm3, %ymm7
        vsubpd  %ymm7, %ymm2, %ymm7
        vaddpd  %ymm4, %ymm7, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  .L1312(%rip), %ymm7, %ymm7
        vmulpd  .LThree(%rip), %ymm2, %ymm8
        vmulpd  .LFour(%rip), %ymm3, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  .LQ25(%rip), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7
        /* tau5 */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  .LAbs(%rip), %ymm8, %ymm8
        /* t_k = 1 + tau5/(beta_k+1e-36) */
        vaddpd  .LEps36(%rip), %ymm5, %ymm5
        vdivpd  %ymm5, %ymm8, %ymm5
        vaddpd  .LOne(%rip), %ymm5, %ymm5
        vaddpd  .LEps36(%rip), %ymm6, %ymm6
        vdivpd  %ymm6, %ymm8, %ymm6
        vaddpd  .LOne(%rip), %ymm6, %ymm6
        vaddpd  .LEps36(%rip), %ymm7, %ymm7
        vdivpd  %ymm7, %ymm8, %ymm7
        vaddpd  .LOne(%rip), %ymm7, %ymm7

        /* ---- plus side */
        vmulpd  .L01(%rip), %ymm5, %ymm9
        vmulpd  .L06(%rip), %ymm6, %ymm10
        vmulpd  .L03(%rip), %ymm7, %ymm11
        vaddpd  %ymm10, %ymm9, %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12
        /* P1 */
        vmulpd  .L13(%rip), %ymm0, %ymm8
        vmulpd  .L76(%rip), %ymm1, %ymm14
        vsubpd  %ymm14, %ymm8, %ymm8
        vmulpd  .L116(%rip), %ymm2, %ymm14
        vaddpd  %ymm14, %ymm8, %ymm8
        vmulpd  %ymm9, %ymm8, %ymm13
        /* P2 */
        vmulpd  .L56(%rip), %ymm2, %ymm8
        vmulpd  .L16(%rip), %ymm1, %ymm14
        vsubpd  %ymm14, %ymm8, %ymm8
        vmulpd  .L13(%rip), %ymm3, %ymm14
        vaddpd  %ymm14, %ymm8, %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm13, %ymm13
        /* P3 */
        vmulpd  .L13(%rip), %ymm2, %ymm8
        vmulpd  .L56(%rip), %ymm3, %ymm14
        vaddpd  %ymm14, %ymm8, %ymm8
        vmulpd  .L16(%rip), %ymm4, %ymm14
        vsubpd  %ymm14, %ymm8, %ymm8
        vmulpd  %ymm11, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm13, %ymm13
        vdivpd  %ymm12, %ymm13, %ymm13             /* wp */

        /* ---- minus side */
        vmulpd  .L03(%rip), %ymm5, %ymm9
        vmulpd  .L01(%rip), %ymm7, %ymm11
        vaddpd  %ymm10, %ymm9, %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12
        /* M1 */
        vmulpd  .L56(%rip), %ymm1, %ymm8
        vmulpd  .L16(%rip), %ymm0, %ymm15
        vsubpd  %ymm15, %ymm8, %ymm8
        vmulpd  .L13(%rip), %ymm2, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vmulpd  %ymm9, %ymm8, %ymm14
        /* M2 */
        vmulpd  .L13(%rip), %ymm1, %ymm8
        vmulpd  .L56(%rip), %ymm2, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vmulpd  .L16(%rip), %ymm3, %ymm15
        vsubpd  %ymm15, %ymm8, %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm14, %ymm14
        /* M3 */
        vmulpd  .L116(%rip), %ymm2, %ymm8
        vmulpd  .L76(%rip), %ymm3, %ymm15
        vsubpd  %ymm15, %ymm8, %ymm8
        vmulpd  .L13(%rip), %ymm4, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vmulpd  %ymm11, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm14, %ymm14
        vdivpd  %ymm12, %ymm14, %ymm14             /* wm */

        /* ---- flattening blend + monotonicity */
        vbroadcastsd 256(%rsp), %ymm15
        vmulpd  %ymm15, %ymm13, %ymm13
        vmulpd  %ymm15, %ymm14, %ymm14
        vmovupd .LOne(%rip), %ymm5
        vsubpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm2, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm13, %ymm13              /* q+ */
        vaddpd  %ymm5, %ymm14, %ymm14              /* q- */
        vsubpd  %ymm2, %ymm13, %ymm6
        vsubpd  %ymm14, %ymm2, %ymm7
        vmulpd  %ymm7, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vcmppd  $2, %ymm7, %ymm6, %ymm6            /* prod <= 0 */
        vblendvpd %ymm6, %ymm2, %ymm13, %ymm13
        vblendvpd %ymm6, %ymm2, %ymm14, %ymm14
        vmovupd %ymm13, \off(%rsp)
        vmovupd %ymm14, \off+64(%rsp)
.endm

/* ---- plain flux F_s from a state in the stack buffer */
.macro PLAINF ro,uo,vo,wo,po,Eo
        vmovsd  \ro(%rsp), %xmm0
        vmovsd  \uo(%rsp), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm4                /* m = rho*u */
        vmovsd  %xmm4, (%r14)
        vmulsd  %xmm1, %xmm4, %xmm5
        vaddsd  \po(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 8(%r14)
        vmulsd  \vo(%rsp), %xmm4, %xmm5
        vmovsd  %xmm5, 16(%r14)
        vmulsd  \wo(%rsp), %xmm4, %xmm5
        vmovsd  %xmm5, 24(%r14)
        vmovsd  \Eo(%rsp), %xmm5
        vaddsd  \po(%rsp), %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r14)
.endm

/* ---- F_s + S_s (U*_s - U_s) */
.macro STARF ro,uo,vo,wo,po,Eo,So,No
        vmovsd  \So(%rsp), %xmm8                   /* S */
        vmovsd  296(%rsp), %xmm14                  /* q* */
        vsubsd  %xmm14, %xmm8, %xmm13              /* D = S - q* */
        vmovsd  \ro(%rsp), %xmm0
        vmovsd  \uo(%rsp), %xmm1
        vmovsd  \No(%rsp), %xmm2                   /* N */
        vmulsd  %xmm2, %xmm0, %xmm3
        vdivsd  %xmm13, %xmm3, %xmm3               /* A = rho*N/D */
        vmulsd  %xmm1, %xmm0, %xmm4                /* m */
        /* mass */
        vsubsd  %xmm0, %xmm3, %xmm5
        vmulsd  %xmm8, %xmm5, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%r14)
        /* x-mom */
        vmulsd  %xmm14, %xmm3, %xmm5
        vsubsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm4, %xmm6
        vaddsd  \po(%rsp), %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, 8(%r14)
        /* y-mom */
        vmovsd  \vo(%rsp), %xmm7
        vmulsd  %xmm7, %xmm3, %xmm5
        vmulsd  %xmm7, %xmm0, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm4, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, 16(%r14)
        /* z-mom */
        vmovsd  \wo(%rsp), %xmm7
        vmulsd  %xmm7, %xmm3, %xmm5
        vmulsd  %xmm7, %xmm0, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm5, %xmm5
        vmulsd  %xmm7, %xmm4, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, 24(%r14)
        /* energy */
        vmovsd  \Eo(%rsp), %xmm7                   /* E */
        vmulsd  %xmm2, %xmm7, %xmm5
        vmovsd  304(%rsp), %xmm6
        vmulsd  %xmm14, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  \po(%rsp), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vdivsd  %xmm13, %xmm5, %xmm5               /* U*_4 */
        vsubsd  %xmm7, %xmm5, %xmm5
        vmulsd  %xmm8, %xmm5, %xmm5
        vaddsd  \po(%rsp), %xmm7, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, 32(%r14)
.endm

/* ---- one HLL-average component; xmm8=SL xmm9=SR xmm13=SR-SL */
.macro HLLMIX fl, fr, ul, ur, off
        vmulsd  %xmm9, \fl, %xmm14
        vmulsd  %xmm8, \fr, %xmm15
        vsubsd  %xmm15, %xmm14, %xmm14
        vsubsd  \ul, \ur, %xmm15
        vmulsd  %xmm8, %xmm15, %xmm15
        vmulsd  %xmm9, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm14, %xmm14
        vdivsd  %xmm13, %xmm14, %xmm14
        vmovsd  %xmm14, \off(%r14)
.endm

/* ================================================================== */
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $392, %rsp

        /* stack map (from %rsp):
           0   cur_plus[8]      64  cur_minus[8]     128 prev_plus[8]
           192 tiny  200 smalldens  208 smallpres  216 cvisc  224 hybrid
           232 ft[C-1] 240 ft[C] 248 ft[C+1] 256 fC
           264 EL 272 ER 280 SL 288 SR 296 q* 304 p* 312 NL 320 NR      */

        vmovsd  %xmm0, 192(%rsp)
        vmovsd  %xmm1, 200(%rsp)
        vmovsd  %xmm2, 208(%rsp)
        vmovsd  %xmm3, 216(%rsp)
        movq    %rcx, 224(%rsp)

        movq    %rdi, %r15                 /* n */
        movq    %r8,  %r14                 /* flux */
        leaq    224(%rsi), %r13            /* -> cell 0 */
        leaq    -8(%rdx), %rbp             /* shock + 8*(-1) */

        /* f~ for j = -2 and j = -1 */
        leaq    -112(%r13), %rax
        FLAT    %rax, 232
        leaq    -56(%r13), %rax
        FLAT    %rax, 240

        movq    $-1, %r12                  /* C */
        subq    $56, %r13                  /* -> cell -1 */

/* ---------------------------- main loop --------------------------- */
.Lloop:
        leaq    56(%r13), %rax
        FLAT    %rax, 248                  /* f~_{C+1} */

        vmovsd  232(%rsp), %xmm0
        vminsd  240(%rsp), %xmm0, %xmm0
        vminsd  248(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 256(%rsp)           /* f_C */

        RECON   0
        RECON   24

        testq   %r12, %r12
        js      .Lnoface

        /* ------------------- face flux (face f = C) ---------------- */
        vmovsd  200(%rsp), %xmm1
        vmovsd  208(%rsp), %xmm2
        vmaxsd  128(%rsp), %xmm1, %xmm0
        vmovsd  %xmm0, 128(%rsp)           /* rhoL */
        vmaxsd  64(%rsp), %xmm1, %xmm3
        vmovsd  %xmm3, 64(%rsp)            /* rhoR */
        vmaxsd  160(%rsp), %xmm2, %xmm4
        vmovsd  %xmm4, 160(%rsp)           /* pL */
        vmaxsd  96(%rsp), %xmm2, %xmm5
        vmovsd  %xmm5, 96(%rsp)            /* pR */

        vminsd  %xmm3, %xmm0, %xmm6
        vminsd  %xmm5, %xmm4, %xmm7
        vminsd  %xmm7, %xmm6, %xmm6
        vcomisd 192(%rsp), %xmm6
        jb      .Lzero

        vmovsd  168(%rsp), %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vdivsd  %xmm0, %xmm6, %xmm6
        vsqrtsd %xmm6, %xmm6, %xmm6        /* cL */
        vmovsd  104(%rsp), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7
        vdivsd  %xmm3, %xmm7, %xmm7
        vsqrtsd %xmm7, %xmm7, %xmm7        /* cR */
        vmovsd  136(%rsp), %xmm1           /* uL */
        vmovsd  72(%rsp), %xmm2            /* uR */
        vsubsd  %xmm6, %xmm1, %xmm8
        vsubsd  %xmm7, %xmm2, %xmm9
        vminsd  %xmm9, %xmm8, %xmm8        /* SL */
        vmovsd  %xmm8, 280(%rsp)
        vaddsd  %xmm6, %xmm1, %xmm9
        vaddsd  %xmm7, %xmm2, %xmm10
        vmaxsd  %xmm10, %xmm9, %xmm9       /* SR */
        vmovsd  %xmm9, 288(%rsp)
        vsubsd  %xmm1, %xmm8, %xmm10
        vmovsd  %xmm10, 312(%rsp)          /* NL */
        vsubsd  %xmm2, %xmm9, %xmm10
        vmovsd  %xmm10, 320(%rsp)          /* NR */

        /* EL */
        vmulsd  %xmm1, %xmm1, %xmm10
        vmovsd  144(%rsp), %xmm11
        vmulsd  %xmm11, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  152(%rsp), %xmm11
        vmulsd  %xmm11, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm0, %xmm10, %xmm10
        vmulsd  .LHalf(%rip), %xmm10, %xmm10
        vaddsd  176(%rsp), %xmm10, %xmm10
        vmovsd  %xmm10, 264(%rsp)
        /* ER */
        vmulsd  %xmm2, %xmm2, %xmm10
        vmovsd  80(%rsp), %xmm11
        vmulsd  %xmm11, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  88(%rsp), %xmm11
        vmulsd  %xmm11, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm3, %xmm10, %xmm10
        vmulsd  .LHalf(%rip), %xmm10, %xmm10
        vaddsd  112(%rsp), %xmm10, %xmm10
        vmovsd  %xmm10, 272(%rsp)

        cmpq    $0, 224(%rsp)
        je      .Lnohyb
        cmpq    $0, (%rbp)
        jne     .Lhyb
        cmpq    $0, 8(%rbp)
        jne     .Lhyb

/* ----------------------------- HLLC ------------------------------- */
.Lnohyb:
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm8
        jae     .Lfl                       /* SL >= 0 */
        vmovsd  312(%rsp), %xmm4
        vmovsd  320(%rsp), %xmm5
        vmulsd  %xmm5, %xmm3, %xmm6        /* rhoR*NR */
        vmulsd  %xmm4, %xmm0, %xmm7        /* rhoL*NL */
        vsubsd  %xmm7, %xmm6, %xmm10       /* denom */
        vmulsd  %xmm2, %xmm6, %xmm11
        vmulsd  %xmm1, %xmm7, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vaddsd  160(%rsp), %xmm11, %xmm11
        vsubsd  96(%rsp), %xmm11, %xmm11
        vdivsd  %xmm10, %xmm11, %xmm11     /* q* */
        vmovsd  %xmm11, 296(%rsp)
        vsubsd  %xmm1, %xmm11, %xmm12
        vmulsd  %xmm7, %xmm12, %xmm12
        vaddsd  160(%rsp), %xmm12, %xmm12  /* p* */
        vmovsd  %xmm12, 304(%rsp)
        vcomisd %xmm15, %xmm11
        jae     .Lsl                       /* q* >= 0 */
        vcomisd %xmm15, %xmm9
        jae     .Lsr                       /* SR >= 0 */
        jmp     .Lfr

/* ------------------------ hybrid HLL path ------------------------- */
.Lhyb:
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm8
        ja      .Lfl                       /* SL > 0 */
        vcomisd %xmm15, %xmm9
        jb      .Lfr                       /* SR < 0 */
        vsubsd  %xmm8, %xmm9, %xmm13       /* SR - SL */
        vmulsd  %xmm1, %xmm0, %xmm4        /* mL */
        vmulsd  %xmm2, %xmm3, %xmm5        /* mR */
        HLLMIX  %xmm4, %xmm5, %xmm0, %xmm3, 0
        vmulsd  %xmm1, %xmm4, %xmm6
        vaddsd  160(%rsp), %xmm6, %xmm6
        vmulsd  %xmm2, %xmm5, %xmm7
        vaddsd  96(%rsp), %xmm7, %xmm7
        HLLMIX  %xmm6, %xmm7, %xmm4, %xmm5, 8
        vmovsd  144(%rsp), %xmm6
        vmovsd  80(%rsp), %xmm7
        vmulsd  %xmm6, %xmm4, %xmm10
        vmulsd  %xmm7, %xmm5, %xmm11
        vmulsd  %xmm6, %xmm0, %xmm6
        vmulsd  %xmm7, %xmm3, %xmm7
        HLLMIX  %xmm10, %xmm11, %xmm6, %xmm7, 16
        vmovsd  152(%rsp), %xmm6
        vmovsd  88(%rsp), %xmm7
        vmulsd  %xmm6, %xmm4, %xmm10
        vmulsd  %xmm7, %xmm5, %xmm11
        vmulsd  %xmm6, %xmm0, %xmm6
        vmulsd  %xmm7, %xmm3, %xmm7
        HLLMIX  %xmm10, %xmm11, %xmm6, %xmm7, 24
        vmovsd  264(%rsp), %xmm6
        vmovsd  272(%rsp), %xmm7
        vaddsd  160(%rsp), %xmm6, %xmm10
        vmulsd  %xmm1, %xmm10, %xmm10
        vaddsd  96(%rsp), %xmm7, %xmm11
        vmulsd  %xmm2, %xmm11, %xmm11
        HLLMIX  %xmm10, %xmm11, %xmm6, %xmm7, 32
        jmp     .Lvisc

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovupd %xmm0, (%r14)
        vmovupd %xmm0, 16(%r14)
        vmovsd  %xmm0, 32(%r14)
        jmp     .Lvisc

.Lfl:
        PLAINF  128, 136, 144, 152, 160, 264
        jmp     .Lvisc
.Lfr:
        PLAINF  64, 72, 80, 88, 96, 272
        jmp     .Lvisc
.Lsl:
        STARF   128, 136, 144, 152, 160, 264, 280, 312
        jmp     .Lvisc
.Lsr:
        STARF   64, 72, 80, 88, 96, 272, 288, 320
        jmp     .Lvisc

/* ------------------- artificial viscosity ------------------------- */
.Lvisc:
        vmovsd  -48(%r13), %xmm0           /* uA */
        vsubsd  8(%r13), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  216(%rsp), %xmm0, %xmm0    /* nu */
        vmovsd  -56(%r13), %xmm2           /* rhoA */
        vmovsd  (%r13), %xmm3              /* rhoB */
        /* mass */
        vsubsd  %xmm3, %xmm2, %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vaddsd  (%r14), %xmm4, %xmm4
        vmovsd  %xmm4, (%r14)
        /* x-mom */
        vmovsd  -48(%r13), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm6
        vmovsd  8(%r13), %xmm7
        vmulsd  %xmm3, %xmm7, %xmm8
        vsubsd  %xmm8, %xmm6, %xmm6
        vmulsd  %xmm0, %xmm6, %xmm6
        vaddsd  8(%r14), %xmm6, %xmm6
        vmovsd  %xmm6, 8(%r14)
        /* y-mom */
        vmovsd  -40(%r13), %xmm9
        vmulsd  %xmm2, %xmm9, %xmm10
        vmovsd  16(%r13), %xmm11
        vmulsd  %xmm3, %xmm11, %xmm12
        vsubsd  %xmm12, %xmm10, %xmm10
        vmulsd  %xmm0, %xmm10, %xmm10
        vaddsd  16(%r14), %xmm10, %xmm10
        vmovsd  %xmm10, 16(%r14)
        /* z-mom */
        vmovsd  -32(%r13), %xmm13
        vmulsd  %xmm2, %xmm13, %xmm14
        vmovsd  24(%r13), %xmm15
        vmulsd  %xmm3, %xmm15, %xmm1
        vsubsd  %xmm1, %xmm14, %xmm14
        vmulsd  %xmm0, %xmm14, %xmm14
        vaddsd  24(%r14), %xmm14, %xmm14
        vmovsd  %xmm14, 24(%r14)
        /* energy */
        vmulsd  %xmm5, %xmm5, %xmm1
        vmulsd  %xmm9, %xmm9, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        vmulsd  %xmm13, %xmm13, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vmulsd  .LHalf(%rip), %xmm1, %xmm1
        vaddsd  -8(%r13), %xmm1, %xmm1     /* E_A */
        vmulsd  %xmm7, %xmm7, %xmm4
        vmulsd  %xmm11, %xmm11, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm15, %xmm15, %xmm6
        vaddsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmulsd  .LHalf(%rip), %xmm4, %xmm4
        vaddsd  48(%r13), %xmm4, %xmm4     /* E_B */
        vsubsd  %xmm4, %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  32(%r14), %xmm1, %xmm1
        vmovsd  %xmm1, 32(%r14)
        addq    $40, %r14

/* --------------------------- loop tail ---------------------------- */
.Lnoface:
        vmovupd (%rsp), %ymm0
        vmovupd 32(%rsp), %ymm1
        vmovupd %ymm0, 128(%rsp)
        vmovupd %ymm1, 160(%rsp)
        movq    240(%rsp), %rax
        movq    %rax, 232(%rsp)
        movq    248(%rsp), %rax
        movq    %rax, 240(%rsp)
        addq    $56, %r13
        addq    $8, %rbp
        incq    %r12
        cmpq    %r15, %r12
        jle     .Lloop

        vzeroupper
        addq    $392, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   spark_faceflux, .-spark_faceflux
        .section .note.GNU-stack,"",@progbits
