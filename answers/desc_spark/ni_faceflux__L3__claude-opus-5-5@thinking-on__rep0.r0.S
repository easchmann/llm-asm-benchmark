        .text
        .globl  ni_faceflux
        .type   ni_faceflux, @function

        .set OFF_TINY,   0
        .set OFF_SDENS,  8
        .set OFF_SPRES,  16
        .set OFF_CVISC,  24
        .set OFF_COEF,   32
        .set OFF_OMC,    64
        .set OFF_CL,     96
        .set OFF_CR,     160
        .set OFF_PR,     224
        .set OFF_UL,     288
        .set OFF_FL,     328
        .set OFF_UR,     368
        .set OFF_FR,     408
        .set FRAME,      448

/* ---------------- reconstruction of 4 variables at offset off -------- */
.macro RECON off, hi
.if \hi
        vmovupd HMASK(%rip), %ymm15
        vmaskmovpd \off-112(%r10), %ymm15, %ymm0
        vmaskmovpd \off-56(%r10), %ymm15, %ymm1
        vmaskmovpd \off(%r10), %ymm15, %ymm2
        vmaskmovpd \off+56(%r10), %ymm15, %ymm3
        vmaskmovpd \off+112(%r10), %ymm15, %ymm4
.else
        vmovupd \off-112(%r10), %ymm0
        vmovupd \off-56(%r10), %ymm1
        vmovupd \off(%r10), %ymm2
        vmovupd \off+56(%r10), %ymm3
        vmovupd \off+112(%r10), %ymm4
.endif
        /* b1 */
        vaddpd  %ymm1, %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  C4(%rip), %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm6
        vmulpd  C3(%rip), %ymm2, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  C1312(%rip), %ymm5, %ymm8
        vmulpd  %ymm5, %ymm8, %ymm8
        vmulpd  C025(%rip), %ymm6, %ymm9
        vmulpd  %ymm6, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm5
        /* b2 */
        vaddpd  %ymm2, %ymm2, %ymm6
        vsubpd  %ymm6, %ymm1, %ymm6
        vaddpd  %ymm3, %ymm6, %ymm6
        vsubpd  %ymm3, %ymm1, %ymm7
        vmulpd  C1312(%rip), %ymm6, %ymm8
        vmulpd  %ymm6, %ymm8, %ymm8
        vmulpd  C025(%rip), %ymm7, %ymm9
        vmulpd  %ymm7, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm6
        /* b3 */
        vaddpd  %ymm3, %ymm3, %ymm7
        vsubpd  %ymm7, %ymm2, %ymm7
        vaddpd  %ymm4, %ymm7, %ymm7
        vmulpd  C3(%rip), %ymm2, %ymm8
        vmulpd  C4(%rip), %ymm3, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  C1312(%rip), %ymm7, %ymm9
        vmulpd  %ymm7, %ymm9, %ymm9
        vmulpd  C025(%rip), %ymm8, %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm7
        /* tau, c_k */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  ABSM(%rip), %ymm8, %ymm8
        vaddpd  EPS(%rip), %ymm5, %ymm5
        vdivpd  %ymm5, %ymm8, %ymm5
        vaddpd  ONE4(%rip), %ymm5, %ymm5
        vaddpd  EPS(%rip), %ymm6, %ymm6
        vdivpd  %ymm6, %ymm8, %ymm6
        vaddpd  ONE4(%rip), %ymm6, %ymm6
        vaddpd  EPS(%rip), %ymm7, %ymm7
        vdivpd  %ymm7, %ymm8, %ymm7
        vaddpd  ONE4(%rip), %ymm7, %ymm7
        /* right weights */
        vmulpd  C01(%rip), %ymm5, %ymm9
        vmulpd  C06(%rip), %ymm6, %ymm10
        vmulpd  C03(%rip), %ymm7, %ymm11
        vaddpd  %ymm10, %ymm9, %ymm12
        vaddpd  %ymm11, %ymm12, %ymm12
        vdivpd  %ymm12, %ymm9, %ymm9
        vdivpd  %ymm12, %ymm10, %ymm10
        vdivpd  %ymm12, %ymm11, %ymm11
        /* p1 */
        vaddpd  %ymm0, %ymm0, %ymm8
        vmulpd  C7(%rip), %ymm1, %ymm15
        vsubpd  %ymm15, %ymm8, %ymm8
        vmulpd  C11(%rip), %ymm2, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  %ymm8, %ymm9, %ymm9
        /* p2 */
        vmulpd  C5(%rip), %ymm2, %ymm8
        vsubpd  %ymm1, %ymm8, %ymm8
        vaddpd  %ymm3, %ymm3, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        /* p3 */
        vaddpd  %ymm2, %ymm2, %ymm8
        vmulpd  C5(%rip), %ymm3, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vsubpd  %ymm4, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  %ymm8, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9
        /* left weights */
        vmulpd  C03(%rip), %ymm5, %ymm10
        vmulpd  C06(%rip), %ymm6, %ymm11
        vmulpd  C01(%rip), %ymm7, %ymm12
        vaddpd  %ymm11, %ymm10, %ymm13
        vaddpd  %ymm12, %ymm13, %ymm13
        vdivpd  %ymm13, %ymm10, %ymm10
        vdivpd  %ymm13, %ymm11, %ymm11
        vdivpd  %ymm13, %ymm12, %ymm12
        /* q1 */
        vmulpd  C5(%rip), %ymm1, %ymm8
        vsubpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm2, %ymm2, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  %ymm8, %ymm10, %ymm10
        /* q2 */
        vaddpd  %ymm1, %ymm1, %ymm8
        vmulpd  C5(%rip), %ymm2, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vsubpd  %ymm3, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  %ymm8, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm10, %ymm10
        /* q3 */
        vmulpd  C11(%rip), %ymm2, %ymm8
        vmulpd  C7(%rip), %ymm3, %ymm15
        vsubpd  %ymm15, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm4, %ymm15
        vaddpd  %ymm15, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  %ymm8, %ymm12, %ymm12
        vaddpd  %ymm12, %ymm10, %ymm10
        /* flattening mix */
        vmovupd OFF_OMC(%rsp), %ymm13
        vmulpd  %ymm2, %ymm13, %ymm13
        vmulpd  OFF_COEF(%rsp), %ymm9, %ymm9
        vaddpd  %ymm13, %ymm9, %ymm9
        vmulpd  OFF_COEF(%rsp), %ymm10, %ymm10
        vaddpd  %ymm13, %ymm10, %ymm10
        /* monotonicity */
        vsubpd  %ymm2, %ymm9, %ymm8
        vsubpd  %ymm10, %ymm2, %ymm15
        vmulpd  %ymm15, %ymm8, %ymm8
        vxorpd  %ymm15, %ymm15, %ymm15
        vcmppd  $2, %ymm15, %ymm8, %ymm8
        vblendvpd %ymm8, %ymm2, %ymm9, %ymm9
        vblendvpd %ymm8, %ymm2, %ymm10, %ymm10
        vmovupd %ymm9, OFF_CR+\off(%rsp)
        vmovupd %ymm10, OFF_CL+\off(%rsp)
.endm

/* ---------------- per-side Riemann quantities ------------------------ */
.macro SIDE base, UU, FF, rm, rp
        vmovsd  \base(%rsp), %xmm0
        vmovsd  \base+8(%rsp), %xmm1
        vmovsd  \base+16(%rsp), %xmm2
        vmovsd  \base+24(%rsp), %xmm3
        vmovsd  \base+32(%rsp), %xmm4
        vmulsd  %xmm1, %xmm0, %xmm5
        vmulsd  %xmm2, %xmm0, %xmm6
        vmulsd  %xmm3, %xmm0, %xmm7
        vmulsd  %xmm1, %xmm1, %xmm8
        vmulsd  %xmm2, %xmm2, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm3, %xmm3, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  C05(%rip), %xmm0, %xmm9
        vmulsd  %xmm8, %xmm9, %xmm9
        vaddsd  \base+48(%rsp), %xmm9, %xmm9
        vmovsd  %xmm0, \UU(%rsp)
        vmovsd  %xmm5, \UU+8(%rsp)
        vmovsd  %xmm6, \UU+16(%rsp)
        vmovsd  %xmm7, \UU+24(%rsp)
        vmovsd  %xmm9, \UU+32(%rsp)
        vmovsd  %xmm5, \FF(%rsp)
        vmulsd  %xmm1, %xmm5, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmovsd  %xmm8, \FF+8(%rsp)
        vmulsd  %xmm1, %xmm6, %xmm8
        vmovsd  %xmm8, \FF+16(%rsp)
        vmulsd  %xmm1, %xmm7, %xmm8
        vmovsd  %xmm8, \FF+24(%rsp)
        vaddsd  %xmm4, %xmm9, %xmm8
        vmulsd  %xmm1, %xmm8, %xmm8
        vmovsd  %xmm8, \FF+32(%rsp)
        vmovsd  \base+40(%rsp), %xmm10
        vmulsd  %xmm4, %xmm10, %xmm10
        vdivsd  %xmm0, %xmm10, %xmm10
        vsqrtsd %xmm10, %xmm10, %xmm10
        vsubsd  %xmm10, %xmm1, \rm
        vaddsd  %xmm10, %xmm1, \rp
.endm

/* conserved vector of cell at r10+base into r0..r4 */
.macro CONS base, r0, r1, r2, r3, r4
        vmovsd  \base(%r10), \r0
        vmulsd  \base+8(%r10), \r0, \r1
        vmulsd  \base+16(%r10), \r0, \r2
        vmulsd  \base+24(%r10), \r0, \r3
        vmovsd  \base+8(%r10), %xmm11
        vmulsd  %xmm11, %xmm11, %xmm11
        vmovsd  \base+16(%r10), %xmm12
        vmulsd  %xmm12, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmovsd  \base+24(%r10), %xmm12
        vmulsd  %xmm12, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  C05(%rip), \r0, %xmm12
        vmulsd  %xmm11, %xmm12, \r4
        vaddsd  \base+48(%r10), \r4, \r4
.endm

ni_faceflux:
        pushq   %rbx
        pushq   %r12
        subq    $FRAME, %rsp
        vmovsd  %xmm0, OFF_TINY(%rsp)
        vmovsd  %xmm1, OFF_SDENS(%rsp)
        vmovsd  %xmm2, OFF_SPRES(%rsp)
        vmovsd  %xmm3, OFF_CVISC(%rsp)

        movq    $-1, %r9
        leaq    112(%rsi), %r10
        movq    %r8, %r11

.Lcell:
        /* ---- flattening ---- */
        vmovsd  88(%r10), %xmm0
        vsubsd  -24(%r10), %xmm0, %xmm0
        vandpd  ABSM(%rip), %xmm0, %xmm0
        vmovsd  144(%r10), %xmm1
        vsubsd  -80(%r10), %xmm1, %xmm1
        vandpd  ABSM(%rip), %xmm1, %xmm1
        vmaxsd  C1EM99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm1
        vmovsd  40(%r10), %xmm2
        vmulsd  32(%r10), %xmm2, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2
        vmovsd  ONE4(%rip), %xmm3
        vmovsd  64(%r10), %xmm4
        vucomisd 8(%r10), %xmm4
        jae     .Lnoflat
        vmovsd  C085(%rip), %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vdivsd  C010(%rip), %xmm5, %xmm5
        vxorpd  %xmm6, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  %xmm3, %xmm5, %xmm5
        vmovsd  C075(%rip), %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vdivsd  C05(%rip), %xmm6, %xmm6
        vminsd  %xmm3, %xmm6, %xmm6
        vmaxsd  %xmm6, %xmm5, %xmm5
        vminsd  %xmm3, %xmm5, %xmm3
.Lnoflat:
        vmovsd  ONE4(%rip), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vbroadcastsd %xmm3, %ymm3
        vbroadcastsd %xmm4, %ymm4
        vmovupd %ymm3, OFF_COEF(%rsp)
        vmovupd %ymm4, OFF_OMC(%rsp)

        /* ---- reconstruction ---- */
        RECON 0, 0
        RECON 32, 1

        /* ---- floors ---- */
        vmovsd  OFF_CR(%rsp), %xmm0
        vmaxsd  OFF_SDENS(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_CR(%rsp)
        vmovsd  OFF_CL(%rsp), %xmm0
        vmaxsd  OFF_SDENS(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_CL(%rsp)
        vmovsd  OFF_CR+32(%rsp), %xmm0
        vmaxsd  OFF_SPRES(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_CR+32(%rsp)
        vmovsd  OFF_CL+32(%rsp), %xmm0
        vmaxsd  OFF_SPRES(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, OFF_CL+32(%rsp)

        testq   %r9, %r9
        js      .Lskipface

        /* ---- Riemann solver at face f = r9 ---- */
        vmovsd  OFF_PR(%rsp), %xmm0
        vminsd  OFF_CL(%rsp), %xmm0, %xmm0
        vminsd  OFF_PR+32(%rsp), %xmm0, %xmm0
        vminsd  OFF_CL+32(%rsp), %xmm0, %xmm0
        vucomisd OFF_TINY(%rsp), %xmm0
        jb      .Lzero

        SIDE OFF_PR, OFF_UL, OFF_FL, %xmm11, %xmm12
        SIDE OFF_CL, OFF_UR, OFF_FR, %xmm13, %xmm14
        vminsd  %xmm13, %xmm11, %xmm11          /* SL */
        vmaxsd  %xmm14, %xmm12, %xmm12          /* SR */
        vxorpd  %xmm15, %xmm15, %xmm15

        testq   %rcx, %rcx
        jz      .Lhllc
        movq    (%rdx,%r9,8), %rax
        orq     8(%rdx,%r9,8), %rax
        jz      .Lhllc

        /* HLL */
        vucomisd %xmm15, %xmm11
        ja      .LuseFL
        vucomisd %xmm15, %xmm12
        jb      .LuseFR
        vmulsd  %xmm11, %xmm12, %xmm13
        vsubsd  %xmm11, %xmm12, %xmm14
        xorl    %eax, %eax
.Lhll_loop:
        vmulsd  OFF_FL(%rsp,%rax,8), %xmm12, %xmm0
        vmulsd  OFF_FR(%rsp,%rax,8), %xmm11, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  OFF_UR(%rsp,%rax,8), %xmm1
        vsubsd  OFF_UL(%rsp,%rax,8), %xmm1, %xmm1
        vmulsd  %xmm1, %xmm13, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jne     .Lhll_loop
        jmp     .Lvisc

.Lhllc:
        vucomisd %xmm15, %xmm11
        jae     .LuseFL
        vucomisd %xmm15, %xmm12
        jb      .LuseFR
        vmovsd  OFF_PR+8(%rsp), %xmm1           /* uL */
        vmovsd  OFF_CL+8(%rsp), %xmm2           /* uR */
        vsubsd  %xmm1, %xmm11, %xmm3
        vmulsd  OFF_PR(%rsp), %xmm3, %xmm3      /* mL */
        vsubsd  %xmm2, %xmm12, %xmm4
        vmulsd  OFF_CL(%rsp), %xmm4, %xmm4      /* mR */
        vmulsd  %xmm2, %xmm4, %xmm5
        vmulsd  %xmm1, %xmm3, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vaddsd  OFF_PR+32(%rsp), %xmm5, %xmm5
        vsubsd  OFF_CL+32(%rsp), %xmm5, %xmm5
        vsubsd  %xmm3, %xmm4, %xmm6
        vdivsd  %xmm6, %xmm5, %xmm5             /* qs */
        vsubsd  %xmm1, %xmm5, %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6
        vaddsd  OFF_PR+32(%rsp), %xmm6, %xmm6   /* ps */
        vucomisd %xmm15, %xmm5
        jae     .Lhl_left
        leaq    OFF_CL(%rsp), %rax
        leaq    OFF_UR(%rsp), %rbx
        leaq    OFF_FR(%rsp), %r12
        vmovapd %xmm12, %xmm7
        jmp     .Lstar
.Lhl_left:
        leaq    OFF_PR(%rsp), %rax
        leaq    OFF_UL(%rsp), %rbx
        leaq    OFF_FL(%rsp), %r12
        vmovapd %xmm11, %xmm7
.Lstar:
        vmovsd  8(%rax), %xmm8                  /* u */
        vsubsd  %xmm8, %xmm7, %xmm9             /* k */
        vsubsd  %xmm5, %xmm7, %xmm10            /* d */
        vmulsd  (%rax), %xmm9, %xmm0
        vdivsd  %xmm10, %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm1
        vmulsd  16(%rbx), %xmm9, %xmm2
        vdivsd  %xmm10, %xmm2, %xmm2
        vmulsd  24(%rbx), %xmm9, %xmm3
        vdivsd  %xmm10, %xmm3, %xmm3
        vmulsd  32(%rbx), %xmm9, %xmm4
        vmulsd  %xmm5, %xmm6, %xmm11
        vaddsd  %xmm11, %xmm4, %xmm4
        vmovsd  32(%rax), %xmm11
        vmulsd  %xmm8, %xmm11, %xmm11
        vsubsd  %xmm11, %xmm4, %xmm4
        vdivsd  %xmm10, %xmm4, %xmm4
.irp i,0,1,2,3,4
        vsubsd  \i*8(%rbx), %xmm\i, %xmm\i
        vmulsd  %xmm7, %xmm\i, %xmm\i
        vaddsd  \i*8(%r12), %xmm\i, %xmm\i
        vmovsd  %xmm\i, \i*8(%r11)
.endr
        jmp     .Lvisc

.LuseFL:
        vmovupd OFF_FL(%rsp), %ymm0
        vmovupd %ymm0, (%r11)
        vmovsd  OFF_FL+32(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r11)
        jmp     .Lvisc
.LuseFR:
        vmovupd OFF_FR(%rsp), %ymm0
        vmovupd %ymm0, (%r11)
        vmovsd  OFF_FR+32(%rsp), %xmm0
        vmovsd  %xmm0, 32(%r11)
        jmp     .Lvisc
.Lzero:
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        vmovsd  %xmm0, 32(%r11)

.Lvisc:
        vmovsd  OFF_CVISC(%rsp), %xmm0
        vxorpd  %xmm15, %xmm15, %xmm15
        vucomisd %xmm15, %xmm0
        je      .Lvdone
        vmovsd  -48(%r10), %xmm1
        vsubsd  8(%r10), %xmm1, %xmm1
        vmaxsd  %xmm15, %xmm1, %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0             /* nu */
        CONS -56, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5
        CONS 0, %xmm6, %xmm7, %xmm8, %xmm9, %xmm10
        vsubsd  %xmm6, %xmm1, %xmm1
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  0(%r11), %xmm1, %xmm1
        vmovsd  %xmm1, 0(%r11)
        vsubsd  %xmm7, %xmm2, %xmm2
        vmulsd  %xmm2, %xmm0, %xmm2
        vaddsd  8(%r11), %xmm2, %xmm2
        vmovsd  %xmm2, 8(%r11)
        vsubsd  %xmm8, %xmm3, %xmm3
        vmulsd  %xmm3, %xmm0, %xmm3
        vaddsd  16(%r11), %xmm3, %xmm3
        vmovsd  %xmm3, 16(%r11)
        vsubsd  %xmm9, %xmm4, %xmm4
        vmulsd  %xmm4, %xmm0, %xmm4
        vaddsd  24(%r11), %xmm4, %xmm4
        vmovsd  %xmm4, 24(%r11)
        vsubsd  %xmm10, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm0, %xmm5
        vaddsd  32(%r11), %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r11)
.Lvdone:
        addq    $40, %r11

.Lskipface:
        vmovupd OFF_CR(%rsp), %ymm0
        vmovupd %ymm0, OFF_PR(%rsp)
        vmovupd OFF_CR+32(%rsp), %ymm0
        vmovupd %ymm0, OFF_PR+32(%rsp)

        addq    $56, %r10
        incq    %r9
        cmpq    %rdi, %r9
        jle     .Lcell

        vzeroupper
        addq    $FRAME, %rsp
        popq    %r12
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .rodata
        .align  32
HMASK:  .quad   -1, -1, -1, 0
ABSM:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
ONE4:   .double 1.0, 1.0, 1.0, 1.0
C3:     .double 3.0, 3.0, 3.0, 3.0
C4:     .double 4.0, 4.0, 4.0, 4.0
C5:     .double 5.0, 5.0, 5.0, 5.0
C6:     .double 6.0, 6.0, 6.0, 6.0
C7:     .double 7.0, 7.0, 7.0, 7.0
C11:    .double 11.0, 11.0, 11.0, 11.0
C1312:  .quad   0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555
C025:   .double 0.25, 0.25, 0.25, 0.25
EPS:    .double 1e-36, 1e-36, 1e-36, 1e-36
C01:    .double 0.1, 0.1, 0.1, 0.1
C03:    .double 0.3, 0.3, 0.3, 0.3
C06:    .double 0.6, 0.6, 0.6, 0.6
C05:    .double 0.5, 0.5, 0.5, 0.5
C1EM99: .double 1e-99, 1e-99
C085:   .double 0.85, 0.85
C010:   .double 0.10, 0.10
C075:   .double 0.75, 0.75

        .section .note.GNU-stack,"",@progbits
