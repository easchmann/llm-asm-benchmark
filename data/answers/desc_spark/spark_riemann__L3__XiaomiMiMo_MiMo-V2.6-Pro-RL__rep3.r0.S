/*
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux);
 *
 * HLLC / HLLE Riemann flux, x86-64 System V ABI, AT&T syntax (GNU as).
 *
 * Register use
 *   rdi  = remaining number of faces
 *   r10  = &qp[7*f]       left state of face f   (cell f-1, right face)
 *   r11  = &qm[7*(f+1)]   right state of face f  (cell f,   left  face)
 *   rax  = &shock[f]
 *   rcx  = &flux[5*f]
 *   r8   = hybrid
 *   xmm0 = tiny (never modified)
 *
 * Local frame (rsp relative), one 0xA0 block per side
 *   +0x00 left side block, +0xA0 right side block
 *   block[base + d]:
 *     d+0x00 rho, d+0x08 u, d+0x10 v, d+0x18 w, d+0x20 p,
 *     d+0x28 internal energy per volume, d+0x30 gamma,
 *     d+0x38 sound speed, d+0x40 total energy E,
 *     d+0x48 U[0..4], d+0x70 F[0..4]
 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        subq    $0x140, %rsp

        movq    %rdx, %r10              /* left  state pointer   */
        leaq    56(%rsi), %r11          /* right state pointer   */
        movq    %rcx, %rax              /* shock pointer         */
        movq    %r9, %rcx               /* flux pointer          */
        incq    %rdi                    /* number of faces = n+1 */

.Lface:
        movq    %r10, %rsi              /* first side input      */
        movq    %rsp, %rdx              /* first side block      */
        movl    $2, %r9d                /* two sides per face    */

.Lside:
        /* ---- load the primitive state of this side ---- */
        vmovsd  (%rsi),        %xmm1    /* density               */
        vmovsd  8(%rsi),       %xmm2    /* x-velocity            */
        vmovsd  16(%rsi),      %xmm3    /* y-velocity            */
        vmovsd  24(%rsi),      %xmm4    /* z-velocity            */
        vmovsd  32(%rsi),      %xmm5    /* pressure              */
        vmovsd  40(%rsi),      %xmm6    /* gamma                 */
        vmovsd  48(%rsi),      %xmm7    /* internal energy / vol */
        vmovsd  %xmm1, 0x00(%rdx)
        vmovsd  %xmm2, 0x08(%rdx)
        vmovsd  %xmm3, 0x10(%rdx)
        vmovsd  %xmm4, 0x18(%rdx)
        vmovsd  %xmm5, 0x20(%rdx)
        vmovsd  %xmm7, 0x28(%rdx)       /* internal energy       */
        vmovsd  %xmm6, 0x30(%rdx)       /* gamma                 */

        /* ---- \"0 < value < tiny\" kills the face flux ---- */
        vxorpd  %xmm15, %xmm15, %xmm15  /* +0.0 */
        vcomisd %xmm15, %xmm1           /* density ? 0     */
        jbe     .Lden_ok                /* density <= 0    */
        vcomisd %xmm0, %xmm1            /* density ? tiny  */
        jb      .Lzero_flux             /* 0 < rho < tiny  */
.Lden_ok:
        vcomisd %xmm15, %xmm5           /* pressure ? 0    */
        jbe     .Lpres_ok               /* pressure <= 0   */
        vcomisd %xmm0, %xmm5            /* pressure ? tiny */
        jb      .Lzero_flux             /* 0 < p < tiny    */
.Lpres_ok:

        /* ---- sound speed sqrt(gamma*p/rho) ---- */
        vmulsd  %xmm5, %xmm6, %xmm8     /* gamma*p              */
        vdivsd  %xmm1, %xmm8, %xmm8     /* /rho                 */
        vsqrtsd %xmm8, %xmm8, %xmm8
        vmovsd  %xmm8, 0x38(%rdx)

        /* ---- total energy E = 0.5*rho*(u^2+v^2+w^2) + eint ---- */
        vmulsd  %xmm2, %xmm2, %xmm9     /* u^2                  */
        vmulsd  %xmm3, %xmm3, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9
        vmulsd  %xmm4, %xmm4, %xmm10
        vaddsd  %xmm10, %xmm9, %xmm9    /* u^2+v^2+w^2          */
        vmulsd  %xmm1, %xmm9, %xmm9     /* *rho                 */
        vmulsd  .Lconst_half(%rip), %xmm9, %xmm9
        vaddsd  %xmm7, %xmm9, %xmm9     /* + eint  ->  E        */
        vmovsd  %xmm9, 0x40(%rdx)

        /* ---- conserved vector U = (rho, rho u, rho v, rho w, E) ---- */
        vmovsd  %xmm1, 0x48(%rdx)       /* rho                  */
        vmulsd  %xmm2, %xmm1, %xmm10    /* rho*u                */
        vmovsd  %xmm10, 0x50(%rdx)
        vmulsd  %xmm3, %xmm1, %xmm11    /* rho*v                */
        vmovsd  %xmm11, 0x58(%rdx)
        vmulsd  %xmm4, %xmm1, %xmm12    /* rho*w                */
        vmovsd  %xmm12, 0x60(%rdx)
        vmovsd  %xmm9, 0x68(%rdx)       /* E                    */

        /* ---- physical flux F ---- */
        vmovsd  %xmm10, 0x70(%rdx)      /* rho*u                */
        vmulsd  %xmm2, %xmm10, %xmm13   /* rho*u^2              */
        vaddsd  %xmm5, %xmm13, %xmm13   /* + p                  */
        vmovsd  %xmm13, 0x78(%rdx)
        vmulsd  %xmm3, %xmm10, %xmm13   /* rho*u*v              */
        vmovsd  %xmm13, 0x80(%rdx)
        vmulsd  %xmm4, %xmm10, %xmm13   /* rho*u*w              */
        vmovsd  %xmm13, 0x88(%rdx)
        vaddsd  %xmm5, %xmm9, %xmm13    /* E + p                */
        vmulsd  %xmm2, %xmm13, %xmm13   /* *(u)                 */
        vmovsd  %xmm13, 0x90(%rdx)

        /* ---- next side ---- */
        movq    %r11, %rsi
        addq    $0xA0, %rdx
        decl    %r9d
        jnz     .Lside

        /* ---- Davis wave speed estimates ---- */
        vmovsd  0x08(%rsp), %xmm1       /* uL                   */
        vmovsd  0x38(%rsp), %xmm2       /* cL                   */
        vsubsd  %xmm2, %xmm1, %xmm3     /* uL - cL              */
        vaddsd  %xmm2, %xmm1, %xmm4     /* uL + cL              */
        vmovsd  0xA8(%rsp), %xmm5       /* uR                   */
        vmovsd  0xD8(%rsp), %xmm6       /* cR                   */
        vsubsd  %xmm6, %xmm5, %xmm7     /* uR - cR              */
        vminsd  %xmm7, %xmm3, %xmm8     /* SL = min(...)        */
        vaddsd  %xmm6, %xmm5, %xmm7     /* uR + cR              */
        vmaxsd  %xmm7, %xmm4, %xmm9     /* SR = max(...)        */

        /* ---- solver selection ---- */
        testq   %r8, %r8
        jz      .Lhllc                  /* not hybrid -> HLLC   */
        cmpq    $0, (%rax)              /* shock of cell f-1    */
        jne     .Lhlle
        cmpq    $0, 8(%rax)             /* shock of cell f      */
        jne     .Lhlle

.Lhllc:
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm8           /* SL ? 0               */
        jb      .Lhllc_contact
        jp      .Lhllc_contact
        /* SL >= 0 : left physical flux */
        jmp     .LcopyFL

.Lhllc_contact:
        /* aL = SL - uL, aR = SR - uR */
        vmovsd  0x08(%rsp), %xmm1       /* uL                   */
        vsubsd  %xmm1, %xmm8, %xmm2     /* aL                   */
        vmovsd  0xA8(%rsp), %xmm3       /* uR                   */
        vsubsd  %xmm3, %xmm9, %xmm4     /* aR                   */
        vmovsd  0x00(%rsp), %xmm5       /* rhoL                 */
        vmovsd  0xA0(%rsp), %xmm6       /* rhoR                 */
        vmulsd  %xmm2, %xmm5, %xmm7     /* rhoL*aL              */
        vmulsd  %xmm4, %xmm6, %xmm10    /* rhoR*aR              */
        vsubsd  %xmm7, %xmm10, %xmm11   /* den                  */
        vmulsd  %xmm1, %xmm7, %xmm12    /* rhoL*uL*aL           */
        vmulsd  %xmm3, %xmm10, %xmm13   /* rhoR*uR*aR           */
        vsubsd  %xmm12, %xmm13, %xmm13
        vaddsd  0x20(%rsp), %xmm13, %xmm13   /* + pL            */
        vsubsd  0xC0(%rsp), %xmm13, %xmm13   /* - pR            */
        vdivsd  %xmm11, %xmm13, %xmm12  /* qs = num/den         */
        /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
        vsubsd  %xmm1, %xmm12, %xmm13   /* qs - uL              */
        vmulsd  %xmm7, %xmm13, %xmm13   /* rhoL*aL*(qs-uL)      */
        vaddsd  0x20(%rsp), %xmm13, %xmm13   /* + pL  ->  ps     */

        /* ---- choose the working side ---- */
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm12          /* qs ? 0               */
        jb      .Lhllc_right
        movq    %rsp, %rsi
        vmovapd %xmm8, %xmm14           /* S = SL               */
        jmp     .Lstar
.Lhllc_right:
        vcomisd %xmm15, %xmm9           /* SR ? 0               */
        jb      .LcopyFR                /* SR < 0 : right flux  */
        leaq    0xA0(%rsp), %rsi
        vmovapd %xmm9, %xmm14           /* S = SR               */

        /* ---- HLLC star state and flux ---- */
.Lstar:
        /* xmm12 = qs, xmm13 = ps, xmm14 = S, rsi = side block  */
        vmovsd  0x08(%rsi), %xmm1       /* u                    */
        vsubsd  %xmm12, %xmm14, %xmm2   /* S - qs               */
        vsubsd  %xmm1, %xmm12, %xmm5    /* qs - u               */
        vdivsd  %xmm2, %xmm5, %xmm5     /* g = (qs-u)/(S-qs)    */
        /* term = (ps*qs - p*u)/(S-qs)                          */
        vmovsd  0x20(%rsi), %xmm6       /* p                    */
        vmulsd  %xmm12, %xmm13, %xmm7   /* ps*qs                */
        vmulsd  %xmm1, %xmm6, %xmm8     /* p*u                  */
        vsubsd  %xmm8, %xmm7, %xmm7
        vdivsd  %xmm2, %xmm7, %xmm7     /* term                 */
        /* A = u + S*g                                          */
        vmulsd  %xmm5, %xmm14, %xmm9    /* S*g                  */
        vaddsd  %xmm1, %xmm9, %xmm9     /* A                    */
        /* mass flux = rho*A                                    */
        vmovsd  0x00(%rsi), %xmm10      /* rho                  */
        vmulsd  %xmm9, %xmm10, %xmm11
        vmovsd  %xmm11, (%rcx)
        /* y- and z-momentum flux                               */
        vmulsd  0x10(%rsi), %xmm10, %xmm11  /* rho*v            */
        vmulsd  %xmm9, %xmm11, %xmm11
        vmovsd  %xmm11, 16(%rcx)
        vmulsd  0x18(%rsi), %xmm10, %xmm11  /* rho*w            */
        vmulsd  %xmm9, %xmm11, %xmm11
        vmovsd  %xmm11, 24(%rcx)
        /* x-momentum flux = F1 + rho*S^2*g                     */
        vmulsd  %xmm14, %xmm14, %xmm12  /* S^2                  */
        vmulsd  %xmm5, %xmm12, %xmm12   /* S^2*g                */
        vmulsd  %xmm10, %xmm12, %xmm12  /* rho*S^2*g            */
        vaddsd  0x78(%rsi), %xmm12, %xmm12  /* + F1             */
        vmovsd  %xmm12, 8(%rcx)
        /* energy flux = F4 + S*(E*g + term)                    */
        vmovsd  0x40(%rsi), %xmm11      /* E                    */
        vmulsd  %xmm5, %xmm11, %xmm11   /* E*g                  */
        vaddsd  %xmm7, %xmm11, %xmm11   /* + term               */
        vmulsd  %xmm14, %xmm11, %xmm11  /* *S                   */
        vaddsd  0x90(%rsi), %xmm11, %xmm11  /* + F4             */
        vmovsd  %xmm11, 32(%rcx)
        jmp     .Lface_end

        /* ---- HLLE flux ---- */
.Lhlle:
        vxorpd  %xmm15, %xmm15, %xmm15
        vcomisd %xmm15, %xmm8           /* SL ? 0               */
        ja      .LcopyFL                /* SL > 0               */
        vcomisd %xmm15, %xmm9           /* SR ? 0               */
        jb      .LcopyFR                /* SR < 0               */
        /* (SR*FL - SL*FR + SR*SL*(UR-UL))/(SR-SL)              */
        vsubsd  %xmm8, %xmm9, %xmm2     /* SR - SL              */
        vmulsd  %xmm9, %xmm8, %xmm4     /* SR*SL                */
        leaq    0x70(%rsp), %rsi        /* &FL[0]               */
        movq    %rcx, %rdx
        movl    $5, %r9d
.Lhlle_loop:
        vmovsd  (%rsi), %xmm1           /* FL[k]                */
        vmulsd  %xmm9, %xmm1, %xmm1     /* SR*FL[k]             */
        vmovsd  0xA0(%rsi), %xmm3       /* FR[k]                */
        vmulsd  %xmm8, %xmm3, %xmm3     /* SL*FR[k]             */
        vsubsd  %xmm3, %xmm1, %xmm1     /* SR*FL - SL*FR        */
        vmovsd  0x78(%rsi), %xmm3       /* UR[k]                */
        vsubsd  -0x28(%rsi), %xmm3, %xmm3   /* UR[k]-UL[k]      */
        vmulsd  %xmm4, %xmm3, %xmm3     /* SR*SL*(UR-UL)        */
        vaddsd  %xmm3, %xmm1, %xmm1
        vdivsd  %xmm2, %xmm1, %xmm1     /* /(SR-SL)             */
        vmovsd  %xmm1, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decl    %r9d
        jnz     .Lhlle_loop
        jmp     .Lface_end

        /* ---- store the left physical flux ---- */
.LcopyFL:
        vmovsd  0x70(%rsp), %xmm1
        vmovsd  %xmm1, (%rcx)
        vmovsd  0x78(%rsp), %xmm1
        vmovsd  %xmm1, 8(%rcx)
        vmovsd  0x80(%rsp), %xmm1
        vmovsd  %xmm1, 16(%rcx)
        vmovsd  0x88(%rsp), %xmm1
        vmovsd  %xmm1, 24(%rcx)
        vmovsd  0x90(%rsp), %xmm1
        vmovsd  %xmm1, 32(%rcx)
        jmp     .Lface_end

        /* ---- store the right physical flux ---- */
.LcopyFR:
        vmovsd  0x110(%rsp), %xmm1
        vmovsd  %xmm1, (%rcx)
        vmovsd  0x118(%rsp), %xmm1
        vmovsd  %xmm1, 8(%rcx)
        vmovsd  0x120(%rsp), %xmm1
        vmovsd  %xmm1, 16(%rcx)
        vmovsd  0x128(%rsp), %xmm1
        vmovsd  %xmm1, 24(%rcx)
        vmovsd  0x130(%rsp), %xmm1
        vmovsd  %xmm1, 32(%rcx)
        jmp     .Lface_end

        /* ---- zero flux ---- */
.Lzero_flux:
        vxorpd  %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)
        vmovsd  %xmm1, 8(%rcx)
        vmovsd  %xmm1, 16(%rcx)
        vmovsd  %xmm1, 24(%rcx)
        vmovsd  %xmm1, 32(%rcx)

        /* ---- next face ---- */
.Lface_end:
        addq    $56, %r10
        addq    $56, %r11
        addq    $8, %rax
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lface

        addq    $0x140, %rsp
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align 8
.Lconst_half:
        .double 0.5
