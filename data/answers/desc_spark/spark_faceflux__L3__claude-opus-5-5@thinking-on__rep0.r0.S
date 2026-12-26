# spark_faceflux: flattening + WENO reconstruction + HLL/HLLC + viscosity
# GNU as, AT&T syntax, x86-64 SysV.  Uses AVX/AVX2 only.

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

# stack layout (rsp aligned to 32)
#   0   COEF[4]     32  OMC[4]
#   64  CURL[8]    128  CURR[8]   192 PREVR[8]
#   256 UL[8]      320  FL[8]     384 UR[8]   448 FR[8]
#   512 UST[8]     576  FO[8]     640 UA[8]   704 UB[8]
#   768 C1312[4]   800  KFL  808 TINY  816 SD  824 SP  832 CVISC

        .macro SIDE S, U, F
        vmovsd  \S(%rsp), %xmm0
        vmovsd  \S+8(%rsp), %xmm1
        vmovsd  \S+16(%rsp), %xmm2
        vmovsd  \S+24(%rsp), %xmm3
        vmovsd  \S+32(%rsp), %xmm4
        vmulsd  %xmm1, %xmm1, %xmm5
        vmulsd  %xmm2, %xmm2, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  HALF(%rip), %xmm0, %xmm6
        vmulsd  %xmm5, %xmm6, %xmm5
        vaddsd  \S+48(%rsp), %xmm5, %xmm5
        vmovsd  %xmm0, \U(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm6
        vmovsd  %xmm6, \U+8(%rsp)
        vmovsd  %xmm6, \F(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm7
        vmovsd  %xmm7, \U+16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm7
        vmovsd  %xmm7, \U+24(%rsp)
        vmovsd  %xmm5, \U+32(%rsp)
        vmulsd  %xmm1, %xmm6, %xmm7
        vaddsd  %xmm4, %xmm7, %xmm7
        vmovsd  %xmm7, \F+8(%rsp)
        vmulsd  %xmm2, %xmm6, %xmm7
        vmovsd  %xmm7, \F+16(%rsp)
        vmulsd  %xmm3, %xmm6, %xmm7
        vmovsd  %xmm7, \F+24(%rsp)
        vaddsd  %xmm4, %xmm5, %xmm7
        vmulsd  %xmm1, %xmm7, %xmm7
        vmovsd  %xmm7, \F+32(%rsp)
        vmulsd  \S+40(%rsp), %xmm4, %xmm7
        vdivsd  %xmm0, %xmm7, %xmm7
        vsqrtsd %xmm7, %xmm7, %xmm7
        .endm

        .macro TCHK off
        vmovsd  \off(%rsp), %xmm0
        vucomisd %xmm8, %xmm0
        jbe     1f
        vucomisd %xmm7, %xmm0
        jb      .Lzero
1:
        .endm

        .macro CONS X, D
        vmovsd  \X(%r10), %xmm1
        vmovsd  \X+8(%r10), %xmm2
        vmovsd  \X+16(%r10), %xmm3
        vmovsd  \X+24(%r10), %xmm4
        vmovsd  %xmm1, \D(%rsp)
        vmulsd  %xmm2, %xmm1, %xmm5
        vmovsd  %xmm5, \D+8(%rsp)
        vmulsd  %xmm3, %xmm1, %xmm5
        vmovsd  %xmm5, \D+16(%rsp)
        vmulsd  %xmm4, %xmm1, %xmm5
        vmovsd  %xmm5, \D+24(%rsp)
        vmulsd  %xmm2, %xmm2, %xmm5
        vmulsd  %xmm3, %xmm3, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm4, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmulsd  HALF(%rip), %xmm5, %xmm5
        vaddsd  \X+48(%r10), %xmm5, %xmm5
        vmovsd  %xmm5, \D+32(%rsp)
        .endm

spark_faceflux:
        pushq   %rbp
        movq    %rsp, %rbp
        andq    $-32, %rsp
        subq    $896, %rsp

        vmovsd  %xmm0, 808(%rsp)
        vmovsd  %xmm1, 816(%rsp)
        vmovsd  %xmm2, 824(%rsp)
        vmovsd  %xmm3, 832(%rsp)
        vmovsd  C13(%rip), %xmm4
        vdivsd  C12(%rip), %xmm4, %xmm4
        vbroadcastsd %xmm4, %ymm4
        vmovupd %ymm4, 768(%rsp)
        vmovsd  C085(%rip), %xmm4
        vsubsd  C075(%rip), %xmm4, %xmm4
        vmovsd  %xmm4, 800(%rsp)

        movq    $-1, %r9
        leaq    168(%rsi), %r10

.Lcell:
        # ---------- flattening ----------
        vmovsd  ONE4(%rip), %xmm6
        leaq    -56(%r10), %r11
        movl    $3, %eax
.Lflat:
        vmovsd  88(%r11), %xmm0
        vsubsd  -24(%r11), %xmm0, %xmm0
        vandpd  ABSM(%rip), %xmm0, %xmm0
        vmovsd  144(%r11), %xmm1
        vsubsd  -80(%r11), %xmm1, %xmm1
        vandpd  ABSM(%rip), %xmm1, %xmm1
        vmaxsd  SMALL99(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm1
        vmovsd  40(%r11), %xmm2
        vmulsd  32(%r11), %xmm2, %xmm2
        vdivsd  %xmm2, %xmm0, %xmm2
        vmovsd  64(%r11), %xmm5
        vucomisd -48(%r11), %xmm5
        jae     .Lflat_one
        vmovsd  C085(%rip), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vdivsd  800(%rsp), %xmm3, %xmm3
        vmaxsd  ZERO(%rip), %xmm3, %xmm3
        vminsd  ONE4(%rip), %xmm3, %xmm3
        vmovsd  C075(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vdivsd  C05(%rip), %xmm4, %xmm4
        vminsd  ONE4(%rip), %xmm4, %xmm4
        vmaxsd  %xmm4, %xmm3, %xmm3
        vminsd  %xmm3, %xmm6, %xmm6
.Lflat_one:
        addq    $56, %r11
        decl    %eax
        jnz     .Lflat

        vbroadcastsd %xmm6, %ymm6
        vmovupd %ymm6, 0(%rsp)
        vmovupd ONE4(%rip), %ymm7
        vsubpd  %ymm6, %ymm7, %ymm7
        vmovupd %ymm7, 32(%rsp)

        # ---------- reconstruction ----------
        xorl    %eax, %eax
.Lgrp:
        leaq    MASK(%rip), %r11
        vmovupd (%r11,%rax), %ymm15
        leaq    (%r10,%rax), %r11
        vmaskmovpd -112(%r11), %ymm15, %ymm0
        vmaskmovpd -56(%r11), %ymm15, %ymm1
        vmaskmovpd 0(%r11), %ymm15, %ymm2
        vmaskmovpd 56(%r11), %ymm15, %ymm3
        vmaskmovpd 112(%r11), %ymm15, %ymm4

        # b1
        vaddpd  %ymm1, %ymm1, %ymm8
        vsubpd  %ymm8, %ymm0, %ymm8
        vaddpd  %ymm2, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  768(%rsp), %ymm8, %ymm8
        vmulpd  C4(%rip), %ymm1, %ymm9
        vsubpd  %ymm9, %ymm0, %ymm9
        vmulpd  C3(%rip), %ymm2, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  CQ(%rip), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm5
        # b2
        vaddpd  %ymm2, %ymm2, %ymm8
        vsubpd  %ymm8, %ymm1, %ymm8
        vaddpd  %ymm3, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  768(%rsp), %ymm8, %ymm8
        vsubpd  %ymm3, %ymm1, %ymm9
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  CQ(%rip), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm6
        # b3
        vaddpd  %ymm3, %ymm3, %ymm8
        vsubpd  %ymm8, %ymm2, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  768(%rsp), %ymm8, %ymm8
        vmulpd  C3(%rip), %ymm2, %ymm9
        vmulpd  C4(%rip), %ymm3, %ymm10
        vsubpd  %ymm10, %ymm9, %ymm9
        vaddpd  %ymm4, %ymm9, %ymm9
        vmulpd  %ymm9, %ymm9, %ymm9
        vmulpd  CQ(%rip), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm7
        # tau, c_k
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  ABSM(%rip), %ymm8, %ymm8
        vaddpd  EPS(%rip), %ymm5, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm9
        vaddpd  ONE4(%rip), %ymm9, %ymm5
        vaddpd  EPS(%rip), %ymm6, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm9
        vaddpd  ONE4(%rip), %ymm9, %ymm6
        vaddpd  EPS(%rip), %ymm7, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm9
        vaddpd  ONE4(%rip), %ymm9, %ymm7

        # right-face value
        vaddpd  %ymm0, %ymm0, %ymm8
        vmulpd  C7(%rip), %ymm1, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vmulpd  C11(%rip), %ymm2, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm8
        vdivpd  C6(%rip), %ymm8, %ymm8
        vmulpd  C5(%rip), %ymm2, %ymm9
        vsubpd  %ymm1, %ymm9, %ymm9
        vaddpd  %ymm3, %ymm3, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        vdivpd  C6(%rip), %ymm9, %ymm9
        vaddpd  %ymm2, %ymm2, %ymm10
        vmulpd  C5(%rip), %ymm3, %ymm11
        vaddpd  %ymm11, %ymm10, %ymm10
        vsubpd  %ymm4, %ymm10, %ymm10
        vdivpd  C6(%rip), %ymm10, %ymm10
        vmulpd  C01(%rip), %ymm5, %ymm11
        vmulpd  C06(%rip), %ymm6, %ymm12
        vmulpd  C03(%rip), %ymm7, %ymm13
        vaddpd  %ymm12, %ymm11, %ymm14
        vaddpd  %ymm13, %ymm14, %ymm14
        vdivpd  %ymm14, %ymm11, %ymm11
        vdivpd  %ymm14, %ymm12, %ymm12
        vdivpd  %ymm14, %ymm13, %ymm13
        vmulpd  %ymm11, %ymm8, %ymm8
        vmulpd  %ymm12, %ymm9, %ymm9
        vaddpd  %ymm9, %ymm8, %ymm8
        vmulpd  %ymm13, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8

        # left-face value
        vmulpd  C5(%rip), %ymm1, %ymm9
        vsubpd  %ymm0, %ymm9, %ymm9
        vaddpd  %ymm2, %ymm2, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        vdivpd  C6(%rip), %ymm9, %ymm9
        vaddpd  %ymm1, %ymm1, %ymm10
        vmulpd  C5(%rip), %ymm2, %ymm11
        vaddpd  %ymm11, %ymm10, %ymm10
        vsubpd  %ymm3, %ymm10, %ymm10
        vdivpd  C6(%rip), %ymm10, %ymm10
        vmulpd  C11(%rip), %ymm2, %ymm11
        vmulpd  C7(%rip), %ymm3, %ymm12
        vsubpd  %ymm12, %ymm11, %ymm11
        vaddpd  %ymm4, %ymm4, %ymm12
        vaddpd  %ymm12, %ymm11, %ymm11
        vdivpd  C6(%rip), %ymm11, %ymm11
        vmulpd  C03(%rip), %ymm5, %ymm12
        vmulpd  C06(%rip), %ymm6, %ymm13
        vmulpd  C01(%rip), %ymm7, %ymm14
        vaddpd  %ymm13, %ymm12, %ymm5
        vaddpd  %ymm14, %ymm5, %ymm5
        vdivpd  %ymm5, %ymm12, %ymm12
        vdivpd  %ymm5, %ymm13, %ymm13
        vdivpd  %ymm5, %ymm14, %ymm14
        vmulpd  %ymm12, %ymm9, %ymm9
        vmulpd  %ymm13, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm9, %ymm9
        vmulpd  %ymm14, %ymm11, %ymm11
        vaddpd  %ymm11, %ymm9, %ymm9

        # flattening mix
        vmulpd  0(%rsp), %ymm8, %ymm8
        vmulpd  32(%rsp), %ymm2, %ymm10
        vaddpd  %ymm10, %ymm8, %ymm8
        vmulpd  0(%rsp), %ymm9, %ymm9
        vaddpd  %ymm10, %ymm9, %ymm9
        # monotonicity
        vsubpd  %ymm2, %ymm8, %ymm10
        vsubpd  %ymm9, %ymm2, %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vcmppd  $2, %ymm11, %ymm10, %ymm12
        vblendvpd %ymm12, %ymm2, %ymm8, %ymm8
        vblendvpd %ymm12, %ymm2, %ymm9, %ymm9

        vmovupd %ymm8, 128(%rsp,%rax)
        vmovupd %ymm9, 64(%rsp,%rax)
        addq    $32, %rax
        cmpq    $64, %rax
        jne     .Lgrp

        # floors
        vmovsd  816(%rsp), %xmm1
        vmovsd  824(%rsp), %xmm2
        vmovsd  64(%rsp), %xmm0
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 64(%rsp)
        vmovsd  128(%rsp), %xmm0
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 128(%rsp)
        vmovsd  96(%rsp), %xmm0
        vmaxsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, 96(%rsp)
        vmovsd  160(%rsp), %xmm0
        vmaxsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, 160(%rsp)

        testq   %r9, %r9
        js      .Lnoface

        # ---------- Riemann solver at face f = r9 ----------
        vmovsd  808(%rsp), %xmm7
        vxorpd  %xmm8, %xmm8, %xmm8
        TCHK    192
        TCHK    224
        TCHK    64
        TCHK    96

        SIDE    192, 256, 320
        vsubsd  %xmm7, %xmm1, %xmm10
        vaddsd  %xmm7, %xmm1, %xmm11
        SIDE    64, 384, 448
        vsubsd  %xmm7, %xmm1, %xmm12
        vaddsd  %xmm7, %xmm1, %xmm13
        vminsd  %xmm12, %xmm10, %xmm10
        vmaxsd  %xmm13, %xmm11, %xmm11
        vxorpd  %xmm9, %xmm9, %xmm9

        testq   %rcx, %rcx
        jz      .Lhllc
        movq    (%rdx,%r9,8), %rax
        orq     8(%rdx,%r9,8), %rax
        jz      .Lhllc

        # HLL
        vucomisd %xmm9, %xmm10
        ja      .LuseFL
        vucomisd %xmm9, %xmm11
        jb      .LuseFR
        vbroadcastsd %xmm10, %ymm10
        vbroadcastsd %xmm11, %ymm11
        vmulpd  %ymm10, %ymm11, %ymm14
        vsubpd  %ymm10, %ymm11, %ymm15
        vmulpd  320(%rsp), %ymm11, %ymm0
        vmulpd  448(%rsp), %ymm10, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 384(%rsp), %ymm1
        vsubpd  256(%rsp), %ymm1, %ymm1
        vmulpd  %ymm1, %ymm14, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 576(%rsp)
        vmulpd  352(%rsp), %ymm11, %ymm0
        vmulpd  480(%rsp), %ymm10, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 416(%rsp), %ymm1
        vsubpd  288(%rsp), %ymm1, %ymm1
        vmulpd  %ymm1, %ymm14, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 608(%rsp)
        jmp     .Lvisc

.LuseFL:
        vmovupd 320(%rsp), %ymm0
        vmovupd 352(%rsp), %ymm1
        vmovupd %ymm0, 576(%rsp)
        vmovupd %ymm1, 608(%rsp)
        jmp     .Lvisc
.LuseFR:
        vmovupd 448(%rsp), %ymm0
        vmovupd 480(%rsp), %ymm1
        vmovupd %ymm0, 576(%rsp)
        vmovupd %ymm1, 608(%rsp)
        jmp     .Lvisc
.Lzero:
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, 576(%rsp)
        vmovupd %ymm0, 608(%rsp)
        jmp     .Lvisc

.Lhllc:
        vucomisd %xmm9, %xmm10
        jae     .LuseFL
        vsubsd  72(%rsp), %xmm11, %xmm0       # SR - uR
        vsubsd  200(%rsp), %xmm10, %xmm1      # SL - uL
        vmovsd  64(%rsp), %xmm2
        vmulsd  72(%rsp), %xmm2, %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovsd  192(%rsp), %xmm3
        vmulsd  200(%rsp), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vaddsd  224(%rsp), %xmm2, %xmm2
        vsubsd  96(%rsp), %xmm2, %xmm2
        vmulsd  64(%rsp), %xmm0, %xmm4
        vmulsd  192(%rsp), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm4, %xmm2, %xmm12          # qs
        vsubsd  200(%rsp), %xmm12, %xmm6
        vmulsd  %xmm6, %xmm5, %xmm6
        vaddsd  224(%rsp), %xmm6, %xmm13      # ps
        vucomisd %xmm9, %xmm12
        jae     .LstarL
        vucomisd %xmm9, %xmm11
        jb      .LuseFR
        leaq    64(%rsp), %r11
        leaq    384(%rsp), %rax
        vmovapd %xmm11, %xmm14
        jmp     .Lstar
.LstarL:
        leaq    192(%rsp), %r11
        leaq    256(%rsp), %rax
        vmovapd %xmm10, %xmm14
.Lstar:
        vsubsd  %xmm12, %xmm14, %xmm0         # S - qs
        vsubsd  8(%r11), %xmm14, %xmm1        # S - u
        vdivsd  %xmm0, %xmm1, %xmm1           # r
        vmulsd  (%r11), %xmm1, %xmm2
        vmovsd  %xmm2, 512(%rsp)
        vmulsd  %xmm12, %xmm2, %xmm3
        vmovsd  %xmm3, 520(%rsp)
        vmovsd  (%r11), %xmm3
        vmulsd  16(%r11), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, 528(%rsp)
        vmovsd  (%r11), %xmm3
        vmulsd  24(%r11), %xmm3, %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, 536(%rsp)
        vmulsd  32(%rax), %xmm1, %xmm3
        vmulsd  %xmm12, %xmm13, %xmm4
        vmovsd  32(%r11), %xmm5
        vmulsd  8(%r11), %xmm5, %xmm5
        vsubsd  %xmm5, %xmm4, %xmm4
        vdivsd  %xmm0, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, 544(%rsp)
        vbroadcastsd %xmm14, %ymm14
        vmovupd 512(%rsp), %ymm0
        vsubpd  0(%rax), %ymm0, %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vaddpd  64(%rax), %ymm0, %ymm0
        vmovupd %ymm0, 576(%rsp)
        vmovupd 544(%rsp), %ymm0
        vsubpd  32(%rax), %ymm0, %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        vaddpd  96(%rax), %ymm0, %ymm0
        vmovupd %ymm0, 608(%rsp)

.Lvisc:
        vmovsd  -48(%r10), %xmm0
        vsubsd  8(%r10), %xmm0, %xmm0
        vmaxsd  ZERO(%rip), %xmm0, %xmm0
        vmulsd  832(%rsp), %xmm0, %xmm0
        CONS    -56, 640
        CONS    0, 704
        vbroadcastsd %xmm0, %ymm0
        vmovupd 640(%rsp), %ymm1
        vsubpd  704(%rsp), %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  576(%rsp), %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        vmovsd  672(%rsp), %xmm1
        vsubsd  736(%rsp), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  608(%rsp), %xmm1, %xmm1
        vmovsd  %xmm1, 32(%r8)
        addq    $40, %r8

.Lnoface:
        vmovupd 128(%rsp), %ymm0
        vmovupd 160(%rsp), %ymm1
        vmovupd %ymm0, 192(%rsp)
        vmovupd %ymm1, 224(%rsp)
        addq    $56, %r10
        incq    %r9
        cmpq    %rdi, %r9
        jle     .Lcell

        vzeroupper
        leave
        ret
        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .align  32
ABSM:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
CQ:     .double 0.25, 0.25, 0.25, 0.25
C3:     .double 3.0, 3.0, 3.0, 3.0
C4:     .double 4.0, 4.0, 4.0, 4.0
C5:     .double 5.0, 5.0, 5.0, 5.0
C6:     .double 6.0, 6.0, 6.0, 6.0
C7:     .double 7.0, 7.0, 7.0, 7.0
C11:    .double 11.0, 11.0, 11.0, 11.0
EPS:    .double 1e-36, 1e-36, 1e-36, 1e-36
ONE4:   .double 1.0, 1.0, 1.0, 1.0
C01:    .double 0.1, 0.1, 0.1, 0.1
C06:    .double 0.6, 0.6, 0.6, 0.6
C03:    .double 0.3, 0.3, 0.3, 0.3
MASK:   .quad   -1, -1, -1, -1, -1, -1, -1, 0
SMALL99: .double 1e-99
C085:   .double 0.85
C075:   .double 0.75
C05:    .double 0.5
ZERO:   .double 0.0
HALF:   .double 0.5
C13:    .double 13.0
C12:    .double 12.0

        .section .note.GNU-stack,"",@progbits
