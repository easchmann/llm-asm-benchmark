# ni_faceflux: x-direction face fluxes (flattened WENO5 reconstruction,
# HLLC or HLL Riemann solver, artificial viscosity).
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny,
#            xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
#
# Stack frame layout (offsets from %rsp):
#   0   .. 223 : reconstruction buffer, 2 cells x (plus[7], minus[7])
#                QL = plus of cell A at 0, QR = minus of cell B at 168
#   224 UL[5]   264 FL[5]   304 UR[5]   344 FR[5]   464 Fres[5]
#   504 f (flattening)      512 1-f
#   520 tiny    528 smalldens   536 smallpres   544 cvisc
#   552 1/3     560 7/6     568 11/6    576 1/6     584 5/6
#   592 13/12   600 0.85-0.75
#   640 cL      648 cR
#   656 WA[5]   696 WB[5]

        .section .rodata
        .align 16
.LABSMASK:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:      .double 1.0
.LTHREE:    .double 3.0
.LFOUR:     .double 4.0
.LFIVE:     .double 5.0
.LSIX:      .double 6.0
.LSEVEN:    .double 7.0
.LELEVEN:   .double 11.0
.LTWELVE:   .double 12.0
.LTHIRTEEN: .double 13.0
.LQUARTER:  .double 0.25
.LHALF:     .double 0.5
.LP85:      .double 0.85
.LP75:      .double 0.75
.LG1:       .double 0.1
.LG6:       .double 0.6
.LG3:       .double 0.3
.LEPS36:    .double 1e-36
.LETA:      .double 1e-99
.LZERO:     .double 0.0

        .text

# SIDE: compute sound speed, conserved state U and physical flux F
# for the face state stored at qo(%rsp).
.macro SIDE qo, uo, fo, co
        vmovsd  \qo(%rsp), %xmm0
        vmovsd  \qo+8(%rsp), %xmm1
        vmovsd  \qo+16(%rsp), %xmm2
        vmovsd  \qo+24(%rsp), %xmm3
        vmovsd  \qo+32(%rsp), %xmm4
        vmovsd  \qo+40(%rsp), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vdivsd  %xmm0, %xmm5, %xmm5
        vsqrtsd %xmm5, %xmm5, %xmm5
        vmovsd  %xmm5, \co(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm6
        vmulsd  %xmm2, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm3, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .LHALF(%rip), %xmm0, %xmm7
        vmulsd  %xmm6, %xmm7, %xmm7
        vaddsd  \qo+48(%rsp), %xmm7, %xmm7
        vmovsd  %xmm0, \uo(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm8
        vmovsd  %xmm8, \uo+8(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm9
        vmovsd  %xmm9, \uo+16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm9
        vmovsd  %xmm9, \uo+24(%rsp)
        vmovsd  %xmm7, \uo+32(%rsp)
        vmovsd  %xmm8, \fo(%rsp)
        vmulsd  %xmm1, %xmm8, %xmm9
        vaddsd  %xmm4, %xmm9, %xmm9
        vmovsd  %xmm9, \fo+8(%rsp)
        vmulsd  %xmm2, %xmm8, %xmm9
        vmovsd  %xmm9, \fo+16(%rsp)
        vmulsd  %xmm3, %xmm8, %xmm9
        vmovsd  %xmm9, \fo+24(%rsp)
        vaddsd  %xmm4, %xmm7, %xmm9
        vmulsd  %xmm1, %xmm9, %xmm9
        vmovsd  %xmm9, \fo+32(%rsp)
.endm

# STAR: Fres = F + S (U* - U).  xmm8 = S, xmm9 = q*, xmm10 = p*
.macro STAR qo, uo, fo
        vmovsd  \qo+8(%rsp), %xmm1
        vsubsd  %xmm1, %xmm8, %xmm2
        vsubsd  %xmm9, %xmm8, %xmm3
        vmulsd  \qo(%rsp), %xmm2, %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4
        vsubsd  \uo(%rsp), %xmm4, %xmm5
        vmulsd  %xmm5, %xmm8, %xmm5
        vaddsd  \fo(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 464(%rsp)
        vmulsd  %xmm9, %xmm4, %xmm5
        vsubsd  \uo+8(%rsp), %xmm5, %xmm5
        vmulsd  %xmm5, %xmm8, %xmm5
        vaddsd  \fo+8(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 472(%rsp)
        vmovsd  \uo+16(%rsp), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vdivsd  %xmm3, %xmm5, %xmm5
        vsubsd  \uo+16(%rsp), %xmm5, %xmm5
        vmulsd  %xmm5, %xmm8, %xmm5
        vaddsd  \fo+16(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 480(%rsp)
        vmovsd  \uo+24(%rsp), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vdivsd  %xmm3, %xmm5, %xmm5
        vsubsd  \uo+24(%rsp), %xmm5, %xmm5
        vmulsd  %xmm5, %xmm8, %xmm5
        vaddsd  \fo+24(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 488(%rsp)
        vmovsd  \uo+32(%rsp), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm9, %xmm10, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  \qo+32(%rsp), %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6
        vsubsd  %xmm6, %xmm5, %xmm5
        vdivsd  %xmm3, %xmm5, %xmm5
        vsubsd  \uo+32(%rsp), %xmm5, %xmm5
        vmulsd  %xmm5, %xmm8, %xmm5
        vaddsd  \fo+32(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 496(%rsp)
.endm

# WCELL: W = (rho, rho u, rho v, rho w, E) of raw cell at (p)
.macro WCELL p, off
        vmovsd  (\p), %xmm0
        vmovsd  8(\p), %xmm1
        vmovsd  16(\p), %xmm2
        vmovsd  24(\p), %xmm3
        vmovsd  %xmm0, \off(%rsp)
        vmulsd  %xmm1, %xmm0, %xmm4
        vmovsd  %xmm4, \off+8(%rsp)
        vmulsd  %xmm2, %xmm0, %xmm4
        vmovsd  %xmm4, \off+16(%rsp)
        vmulsd  %xmm3, %xmm0, %xmm4
        vmovsd  %xmm4, \off+24(%rsp)
        vmulsd  %xmm1, %xmm1, %xmm4
        vmulsd  %xmm2, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  .LHALF(%rip), %xmm0, %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  48(\p), %xmm5, %xmm5
        vmovsd  %xmm5, \off+32(%rsp)
.endm

# TINYCHK: jump to .Lzero if 0 < x < tiny (xmm14 = 0, xmm15 = tiny)
.macro TINYCHK off
        vmovsd  \off(%rsp), %xmm0
        vucomisd %xmm14, %xmm0
        jbe     1f
        vucomisd %xmm15, %xmm0
        jb      .Lzero
1:
.endm

        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $744, %rsp

        vmovsd  %xmm0, 520(%rsp)
        vmovsd  %xmm1, 528(%rsp)
        vmovsd  %xmm2, 536(%rsp)
        vmovsd  %xmm3, 544(%rsp)

        vmovsd  .LONE(%rip), %xmm4
        vdivsd  .LTHREE(%rip), %xmm4, %xmm5
        vmovsd  %xmm5, 552(%rsp)
        vmovsd  .LSEVEN(%rip), %xmm5
        vdivsd  .LSIX(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 560(%rsp)
        vmovsd  .LELEVEN(%rip), %xmm5
        vdivsd  .LSIX(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 568(%rsp)
        vdivsd  .LSIX(%rip), %xmm4, %xmm5
        vmovsd  %xmm5, 576(%rsp)
        vmovsd  .LFIVE(%rip), %xmm5
        vdivsd  .LSIX(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 584(%rsp)
        vmovsd  .LTHIRTEEN(%rip), %xmm5
        vdivsd  .LTWELVE(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 592(%rsp)
        vmovsd  .LP85(%rip), %xmm5
        vsubsd  .LP75(%rip), %xmm5, %xmm5
        vmovsd  %xmm5, 600(%rsp)

        movq    %r8, %r13
        xorq    %r12, %r12

.Lface:
        xorq    %r14, %r14
.Lcell:
        leaq    2(%r12,%r14), %rax
        imulq   $56, %rax, %rax
        leaq    (%rsi,%rax), %r11

        # ---- flattening ----
        vmovsd  88(%r11), %xmm0
        vsubsd  -24(%r11), %xmm0, %xmm0
        vandpd  .LABSMASK(%rip), %xmm0, %xmm0
        vmovsd  144(%r11), %xmm1
        vsubsd  -80(%r11), %xmm1, %xmm1
        vandpd  .LABSMASK(%rip), %xmm1, %xmm1
        vmaxsd  .LETA(%rip), %xmm1, %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  40(%r11), %xmm3
        vmulsd  32(%r11), %xmm3, %xmm3
        vdivsd  %xmm3, %xmm0, %xmm3
        vmovsd  .LP85(%rip), %xmm4
        vsubsd  %xmm2, %xmm4, %xmm4
        vdivsd  600(%rsp), %xmm4, %xmm4
        vminsd  .LONE(%rip), %xmm4, %xmm4
        vmaxsd  .LZERO(%rip), %xmm4, %xmm4
        vmovsd  .LONE(%rip), %xmm5
        vmovsd  64(%r11), %xmm6
        vucomisd 8(%r11), %xmm6
        jae     .Lnoflat
        vmovsd  .LP75(%rip), %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vdivsd  .LHALF(%rip), %xmm6, %xmm6
        vminsd  .LONE(%rip), %xmm6, %xmm6
        vmaxsd  %xmm4, %xmm6, %xmm5
.Lnoflat:
        vmovsd  %xmm5, 504(%rsp)
        vmovsd  .LONE(%rip), %xmm6
        vsubsd  %xmm5, %xmm6, %xmm6
        vmovsd  %xmm6, 512(%rsp)

        imulq   $112, %r14, %rax
        leaq    (%rsp,%rax), %r10

        xorq    %r15, %r15
.Lvar:
        leaq    (%r11,%r15,8), %r9
        vmovsd  -112(%r9), %xmm0
        vmovsd  -56(%r9), %xmm1
        vmovsd  (%r9), %xmm2
        vmovsd  56(%r9), %xmm3
        vmovsd  112(%r9), %xmm4

        # beta1
        vaddsd  %xmm1, %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  592(%rsp), %xmm5, %xmm5
        vmulsd  .LFOUR(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .LTHREE(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUARTER(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm8
        # beta2
        vaddsd  %xmm2, %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  592(%rsp), %xmm5, %xmm5
        vsubsd  %xmm3, %xmm1, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUARTER(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9
        # beta3
        vaddsd  %xmm3, %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  592(%rsp), %xmm5, %xmm5
        vmulsd  .LTHREE(%rip), %xmm2, %xmm6
        vmulsd  .LFOUR(%rip), %xmm3, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUARTER(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10
        # tau5
        vsubsd  %xmm10, %xmm8, %xmm11
        vandpd  .LABSMASK(%rip), %xmm11, %xmm11
        # r_k = 1 + tau/(beta_k+eps)
        vaddsd  .LEPS36(%rip), %xmm8, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm5
        vaddsd  .LEPS36(%rip), %xmm9, %xmm6
        vdivsd  %xmm6, %xmm11, %xmm6
        vaddsd  .LONE(%rip), %xmm6, %xmm6
        vaddsd  .LEPS36(%rip), %xmm10, %xmm7
        vdivsd  %xmm7, %xmm11, %xmm7
        vaddsd  .LONE(%rip), %xmm7, %xmm7

        # plus weights
        vmulsd  .LG1(%rip), %xmm5, %xmm8
        vmulsd  .LG6(%rip), %xmm6, %xmm9
        vmulsd  .LG3(%rip), %xmm7, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12
        vdivsd  %xmm12, %xmm8, %xmm8
        vdivsd  %xmm12, %xmm9, %xmm9
        vdivsd  %xmm12, %xmm10, %xmm10
        # P1
        vmulsd  552(%rsp), %xmm0, %xmm13
        vmulsd  560(%rsp), %xmm1, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  568(%rsp), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm13, %xmm8, %xmm15
        # P2
        vmulsd  584(%rsp), %xmm2, %xmm13
        vmulsd  576(%rsp), %xmm1, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  552(%rsp), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm13, %xmm9, %xmm13
        vaddsd  %xmm13, %xmm15, %xmm15
        # P3
        vmulsd  552(%rsp), %xmm2, %xmm13
        vmulsd  584(%rsp), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  576(%rsp), %xmm4, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm13, %xmm10, %xmm13
        vaddsd  %xmm13, %xmm15, %xmm15
        vmulsd  504(%rsp), %xmm15, %xmm15
        vmulsd  512(%rsp), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm15, %xmm15

        # minus weights
        vmulsd  .LG3(%rip), %xmm5, %xmm8
        vmulsd  .LG6(%rip), %xmm6, %xmm9
        vmulsd  .LG1(%rip), %xmm7, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm12
        vaddsd  %xmm10, %xmm12, %xmm12
        vdivsd  %xmm12, %xmm8, %xmm8
        vdivsd  %xmm12, %xmm9, %xmm9
        vdivsd  %xmm12, %xmm10, %xmm10
        # M1
        vmulsd  584(%rsp), %xmm1, %xmm13
        vmulsd  576(%rsp), %xmm0, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  552(%rsp), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm13, %xmm8, %xmm11
        # M2
        vmulsd  552(%rsp), %xmm1, %xmm13
        vmulsd  584(%rsp), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  576(%rsp), %xmm3, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm13, %xmm9, %xmm13
        vaddsd  %xmm13, %xmm11, %xmm11
        # M3
        vmulsd  568(%rsp), %xmm2, %xmm13
        vmulsd  560(%rsp), %xmm3, %xmm14
        vsubsd  %xmm14, %xmm13, %xmm13
        vmulsd  552(%rsp), %xmm4, %xmm14
        vaddsd  %xmm14, %xmm13, %xmm13
        vmulsd  %xmm13, %xmm10, %xmm13
        vaddsd  %xmm13, %xmm11, %xmm11
        vmulsd  504(%rsp), %xmm11, %xmm11
        vmulsd  512(%rsp), %xmm2, %xmm14
        vaddsd  %xmm14, %xmm11, %xmm11

        # limiter
        vsubsd  %xmm2, %xmm15, %xmm13
        vsubsd  %xmm11, %xmm2, %xmm14
        vmulsd  %xmm14, %xmm13, %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14
        vucomisd %xmm14, %xmm13
        ja      .Lkeep
        vmovapd %xmm2, %xmm15
        vmovapd %xmm2, %xmm11
.Lkeep:
        vmovsd  %xmm15, (%r10,%r15,8)
        vmovsd  %xmm11, 56(%r10,%r15,8)

        incq    %r15
        cmpq    $7, %r15
        jl      .Lvar

        incq    %r14
        cmpq    $2, %r14
        jl      .Lcell

        # ---- floors ----
        vmovsd  0(%rsp), %xmm0
        vmaxsd  528(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rsp)
        vmovsd  32(%rsp), %xmm0
        vmaxsd  536(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 32(%rsp)
        vmovsd  168(%rsp), %xmm0
        vmaxsd  528(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 168(%rsp)
        vmovsd  200(%rsp), %xmm0
        vmaxsd  536(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, 200(%rsp)

        # ---- tiny check ----
        vmovsd  520(%rsp), %xmm15
        vxorpd  %xmm14, %xmm14, %xmm14
        TINYCHK 0
        TINYCHK 32
        TINYCHK 168
        TINYCHK 200

        SIDE    0, 224, 264, 640
        SIDE    168, 304, 344, 648

        vmovsd  8(%rsp), %xmm0
        vmovsd  176(%rsp), %xmm1
        vsubsd  640(%rsp), %xmm0, %xmm2
        vsubsd  648(%rsp), %xmm1, %xmm3
        vminsd  %xmm3, %xmm2, %xmm12
        vaddsd  640(%rsp), %xmm0, %xmm4
        vaddsd  648(%rsp), %xmm1, %xmm5
        vmaxsd  %xmm5, %xmm4, %xmm13
        vxorpd  %xmm14, %xmm14, %xmm14

        testq   %rcx, %rcx
        jz      .Lhllc
        movq    (%rdx,%r12,8), %rax
        orq     8(%rdx,%r12,8), %rax
        jz      .Lhllc

        # ---- HLL ----
        vucomisd %xmm14, %xmm12
        ja      .LuseFL
        vucomisd %xmm14, %xmm13
        jb      .LuseFR
        vmulsd  %xmm12, %xmm13, %xmm7
        vsubsd  %xmm12, %xmm13, %xmm6
        xorl    %eax, %eax
.Lhll:
        vmulsd  264(%rsp,%rax,8), %xmm13, %xmm0
        vmulsd  344(%rsp,%rax,8), %xmm12, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  304(%rsp,%rax,8), %xmm1
        vsubsd  224(%rsp,%rax,8), %xmm1, %xmm1
        vmulsd  %xmm1, %xmm7, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, 464(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lhll
        jmp     .Lvisc

        # ---- HLLC ----
.Lhllc:
        vucomisd %xmm14, %xmm12
        jae     .LuseFL
        vmovsd  168(%rsp), %xmm0
        vmovsd  176(%rsp), %xmm1
        vmovsd  0(%rsp), %xmm2
        vmovsd  8(%rsp), %xmm3
        vsubsd  %xmm1, %xmm13, %xmm4
        vsubsd  %xmm3, %xmm12, %xmm5
        vmulsd  %xmm1, %xmm0, %xmm6
        vmulsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm3, %xmm2, %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm6
        vaddsd  32(%rsp), %xmm6, %xmm6
        vsubsd  200(%rsp), %xmm6, %xmm6
        vmulsd  %xmm4, %xmm0, %xmm7
        vmulsd  %xmm5, %xmm2, %xmm9
        vsubsd  %xmm9, %xmm7, %xmm7
        vdivsd  %xmm7, %xmm6, %xmm6
        vsubsd  %xmm3, %xmm6, %xmm10
        vmulsd  %xmm10, %xmm9, %xmm10
        vaddsd  32(%rsp), %xmm10, %xmm10
        vmovapd %xmm6, %xmm9
        vucomisd %xmm14, %xmm9
        jb      .Lqneg
        vmovapd %xmm12, %xmm8
        STAR    0, 224, 264
        jmp     .Lvisc
.Lqneg:
        vucomisd %xmm14, %xmm13
        jb      .LuseFR
        vmovapd %xmm13, %xmm8
        STAR    168, 304, 344
        jmp     .Lvisc

.LuseFL:
        xorl    %eax, %eax
2:
        vmovsd  264(%rsp,%rax,8), %xmm0
        vmovsd  %xmm0, 464(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      2b
        jmp     .Lvisc

.LuseFR:
        xorl    %eax, %eax
3:
        vmovsd  344(%rsp,%rax,8), %xmm0
        vmovsd  %xmm0, 464(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      3b
        jmp     .Lvisc

.Lzero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 464(%rsp)
        vmovsd  %xmm0, 472(%rsp)
        vmovsd  %xmm0, 480(%rsp)
        vmovsd  %xmm0, 488(%rsp)
        vmovsd  %xmm0, 496(%rsp)

        # ---- artificial viscosity ----
.Lvisc:
        leaq    2(%r12), %rax
        imulq   $56, %rax, %rax
        leaq    (%rsi,%rax), %r9
        leaq    56(%r9), %r10
        vmovsd  8(%r9), %xmm0
        vsubsd  8(%r10), %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vmaxsd  %xmm1, %xmm0, %xmm0
        vmulsd  544(%rsp), %xmm0, %xmm15
        WCELL   %r9, 656
        WCELL   %r10, 696

        xorl    %eax, %eax
.Lout:
        vmovsd  656(%rsp,%rax,8), %xmm0
        vsubsd  696(%rsp,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm0, %xmm15, %xmm0
        vaddsd  464(%rsp,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r13,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lout

        addq    $40, %r13
        incq    %r12
        cmpq    %rdi, %r12
        jle     .Lface

        vzeroupper
        addq    $744, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   ni_faceflux, .-ni_faceflux

        .section .note.GNU-stack,"",@progbits
