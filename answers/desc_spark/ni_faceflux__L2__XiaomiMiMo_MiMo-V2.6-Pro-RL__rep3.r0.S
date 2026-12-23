        .text
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Constants used in the reconstruction / flattening routines.
        .section .rodata
        .balign 16
K_ZERO:
        .quad 0x0000000000000000
        .quad 0x0000000000000000
        .balign 16
K_ONE:
        .quad 0x3FF0000000000000
        .quad 0x3FF0000000000000
        .balign 16
K_HALF:
        .quad 0x3FE0000000000000
        .quad 0x3FE0000000000000
        .balign 16
K_4:
        .quad 0x4010000000000000
        .quad 0x4010000000000000
        .balign 16
K_ABS:                                  # 0x7ff..f  (absolute value mask)
        .quad 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF
        .balign 16
K_1_3:
        .quad 0x3FD5555555555555
        .quad 0x3FD5555555555555
        .balign 16
K_5_6:
        .quad 0x3FEAAAAAAAAAAAAB
        .quad 0x3FEAAAAAAAAAAAAB
        .balign 16
K_7_6:
        .quad 0x3FF2AAAAAAAAAAAB
        .quad 0x3FF2AAAAAAAAAAAB
        .balign 16
K_11_6:
        .quad 0x3FFD555555555555
        .quad 0x3FFD555555555555
        .balign 16
K_13_12:
        .quad 0x3FF1555555555555
        .quad 0x3FF1555555555555
        .balign 16
K_1_4:
        .quad 0x3FD0000000000000
        .quad 0x3FD0000000000000
        .balign 16
K_1_6:
        .quad 0x3FC5555555555555
        .quad 0x3FC5555555555555
        .balign 16
K_G01:                                  # 0.1
        .quad 0x3FB999999999999A
        .quad 0x3FB999999999999A
        .balign 16
K_G03:                                  # 0.3
        .quad 0x3FD3333333333333
        .quad 0x3FD3333333333333
        .balign 16
K_G06:                                  # 0.6
        .quad 0x3FE3333333333333
        .quad 0x3FE3333333333333
        .balign 16
K_EPS36:
        .double 1e-36
        .double 1e-36
        .balign 16
K_ETA:
        .double 1e-99
        .double 1e-99
        .balign 16
K_085:
        .quad 0x3FEB333333333333
        .quad 0x3FEB333333333333
        .balign 16
K_075:
        .quad 0x3FE8000000000000
        .quad 0x3FE8000000000000
        .balign 16
K_025:
        .quad 0x3FD0000000000000
        .quad 0x3FD0000000000000

#
#  Stack layout (all values below are byte offsets from rsp)
#
        .equ    T_TINY,   0x00
        .equ    T_SMALLD, 0x08
        .equ    T_SMALLP, 0x10
        .equ    T_CVISC,  0x18
        .equ    T_FA,     0x20
        .equ    T_FB,     0x28
        .equ    T_ZFLAG,  0x20
        .equ    T_SPARE,  0x30
        .equ    PM_P1,    0x40
        .equ    PM_P2,    0x50
        .equ    PM_P3,    0x60
        .equ    PM_M1,    0x70
        .equ    PM_M2,    0x80
        .equ    PM_M3,    0x90
        .equ    T_CL,     0x40
        .equ    T_CR,     0x48
        .equ    T_SL,     0x50
        .equ    T_SR,     0x58
        .equ    T_QSTAR,  0x60
        .equ    T_PSTAR,  0x68
        .equ    T_NL,     0x70
        .equ    T_NR,     0x78
        .equ    T_DL,     0x80
        .equ    T_DR,     0x88
        .equ    T_NU,     0x90
        .equ    T_VL,     0xa0
        .equ    T_VR,     0xe0
        .equ    T_S1,     0x120
        .equ    T_S2,     0x160
        .equ    T_UL,     0x1a0
        .equ    T_UR,     0x1c8
        .equ    T_FL,     0x1f0
        .equ    T_FR,     0x218
        .equ    T_ULS,    0x240
        .equ    T_URS,    0x268
        .equ    T_WA,     0x290
        .equ    T_WB,     0x2b8
        .equ    T_FRES,   0x2e0

#
#  flatten src, dst
#
#   src  = pointer to the 7 doubles of cell C
#   dst  = address where the factor f_C is stored
#
        .macro  flatten src, dst
        movsd   -24(\src), %xmm0
        movsd   88(\src),  %xmm1
        subsd   %xmm0, %xmm1
        andpd   K_ABS(%rip), %xmm1              # dp = |p(C+1)-p(C-1)|
        movsd   144(\src), %xmm2
        movsd   -80(\src), %xmm3
        subsd   %xmm3, %xmm2
        andpd   K_ABS(%rip), %xmm2
        movsd   K_ETA(%rip), %xmm3
        maxsd   %xmm2, %xmm3                    # max(eta, |p(C+2)-p(C-2)|)
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0                    # b
        movsd   40(\src), %xmm2
        mulsd   32(\src), %xmm2                 # gamma*p
        movapd  %xmm1, %xmm4
        divsd   %xmm2, %xmm4                    # Z
        # a = max(0,min(1,(0.85-b)/(0.85-0.75)))
        movsd   K_085(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movsd   K_085(%rip), %xmm6
        subsd   K_075(%rip), %xmm6
        divsd   %xmm6, %xmm5
        movsd   K_ONE(%rip), %xmm6
        minsd   %xmm5, %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm6, %xmm7                    # a
        # f = 1 if u(C+1) >= u(C)
        movsd   64(\src), %xmm5
        movsd   8(\src), %xmm6
        ucomisd %xmm6, %xmm5
        jae     1f
        movsd   K_075(%rip), %xmm5
        subsd   %xmm4, %xmm5
        movsd   K_075(%rip), %xmm6
        subsd   K_025(%rip), %xmm6
        divsd   %xmm6, %xmm5
        movsd   K_ONE(%rip), %xmm6
        minsd   %xmm5, %xmm6
        maxsd   %xmm7, %xmm6
        movsd   %xmm6, \dst
        jmp     2f
1:
        movsd   K_ONE(%rip), %xmm6
        movsd   %xmm6, \dst
2:
        .endm

#
#  recon src, dstp, dstm, off
#
#  src  = ptr to the 7 doubles of cell C
#  dstp = buffer where Q+_C is written (7 doubles)
#  dstm = buffer where Q-_C is written (7 doubles)
#  off  = byte offset of the first of the two variables packed in xmm0..4
#
        .macro  recon src, dstp, dstm, off
        movupd  \off-112(\src), %xmm0
        movupd  \off-56(\src),  %xmm1
        movupd  \off(\src),     %xmm2
        movupd  \off+56(\src),  %xmm3
        movupd  \off+112(\src), %xmm4

        # P1 = (1/3)a - (7/6)b + (11/6)c
        movapd  %xmm0, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulpd   K_7_6(%rip), %xmm6
        subpd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulpd   K_11_6(%rip), %xmm6
        addpd   %xmm6, %xmm5
        movupd  %xmm5, PM_P1(%rsp)

        # P2 = -(1/6)b + (5/6)c + (1/3)d
        movapd  %xmm1, %xmm5
        mulpd   K_1_6(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        subpd   %xmm5, %xmm6
        movapd  %xmm3, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        addpd   %xmm5, %xmm6
        movupd  %xmm6, PM_P2(%rsp)

        # P3 = (1/3)c + (5/6)d - (1/6)e
        movapd  %xmm2, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        addpd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulpd   K_1_6(%rip), %xmm6
        subpd   %xmm6, %xmm5
        movupd  %xmm5, PM_P3(%rsp)

        # M1 = -(1/6)a + (5/6)b + (1/3)c
        movapd  %xmm0, %xmm5
        mulpd   K_1_6(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        subpd   %xmm5, %xmm6
        movapd  %xmm2, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        addpd   %xmm5, %xmm6
        movupd  %xmm6, PM_M1(%rsp)

        # M2 = (1/3)b + (5/6)c - (1/6)d
        movapd  %xmm1, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        addpd   %xmm5, %xmm6
        movapd  %xmm3, %xmm5
        mulpd   K_1_6(%rip), %xmm5
        subpd   %xmm5, %xmm6
        movupd  %xmm6, PM_M2(%rsp)

        # M3 = (11/6)c - (7/6)d + (1/3)e
        movapd  %xmm2, %xmm5
        mulpd   K_11_6(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulpd   K_7_6(%rip), %xmm6
        subpd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulpd   K_1_3(%rip), %xmm6
        addpd   %xmm6, %xmm5
        movupd  %xmm5, PM_M3(%rsp)

        # beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2
        movapd  %xmm1, %xmm5
        addpd   %xmm5, %xmm5
        movapd  %xmm0, %xmm6
        subpd   %xmm5, %xmm6
        addpd   %xmm2, %xmm6
        mulpd   %xmm6, %xmm6
        mulpd   K_13_12(%rip), %xmm6
        movapd  %xmm1, %xmm5
        mulpd   K_4(%rip), %xmm5
        movapd  %xmm0, %xmm7
        subpd   %xmm5, %xmm7
        movapd  %xmm2, %xmm5
        addpd   %xmm5, %xmm5
        addpd   %xmm2, %xmm5
        addpd   %xmm5, %xmm7
        mulpd   %xmm7, %xmm7
        mulpd   K_1_4(%rip), %xmm7
        addpd   %xmm7, %xmm6
        movapd  %xmm6, %xmm8

        # beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2
        movapd  %xmm2, %xmm5
        addpd   %xmm5, %xmm5
        movapd  %xmm1, %xmm6
        subpd   %xmm5, %xmm6
        addpd   %xmm3, %xmm6
        mulpd   %xmm6, %xmm6
        mulpd   K_13_12(%rip), %xmm6
        movapd  %xmm1, %xmm5
        subpd   %xmm3, %xmm5
        mulpd   %xmm5, %xmm5
        mulpd   K_1_4(%rip), %xmm5
        addpd   %xmm5, %xmm6
        movapd  %xmm6, %xmm9

        # beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2
        movapd  %xmm3, %xmm5
        addpd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        subpd   %xmm5, %xmm6
        addpd   %xmm4, %xmm6
        mulpd   %xmm6, %xmm6
        mulpd   K_13_12(%rip), %xmm6
        movapd  %xmm2, %xmm5
        addpd   %xmm5, %xmm5
        addpd   %xmm2, %xmm5
        movapd  %xmm3, %xmm7
        mulpd   K_4(%rip), %xmm7
        subpd   %xmm7, %xmm5
        addpd   %xmm4, %xmm5
        mulpd   %xmm5, %xmm5
        mulpd   K_1_4(%rip), %xmm5
        addpd   %xmm5, %xmm6
        movapd  %xmm6, %xmm10

        # tau5 = |beta1 - beta3|
        movapd  %xmm8, %xmm11
        subpd   %xmm10, %xmm11
        andpd   K_ABS(%rip), %xmm11

        # t_k = tau5 / (beta_k + 1e-36)
        movapd  %xmm8, %xmm5
        addpd   K_EPS36(%rip), %xmm5
        movapd  %xmm11, %xmm12
        divpd   %xmm5, %xmm12
        movapd  %xmm9, %xmm5
        addpd   K_EPS36(%rip), %xmm5
        movapd  %xmm11, %xmm13
        divpd   %xmm5, %xmm13
        movapd  %xmm10, %xmm5
        addpd   K_EPS36(%rip), %xmm5
        movapd  %xmm11, %xmm6
        divpd   %xmm5, %xmm6

        # r_k = 1 + t_k
        movapd  %xmm12, %xmm0
        addpd   K_ONE(%rip), %xmm0
        movapd  %xmm13, %xmm1
        addpd   K_ONE(%rip), %xmm1
        addpd   K_ONE(%rip), %xmm6

        # plus weights, alpha = (0.1,0.6,0.3)*(1+t)
        movapd  %xmm0, %xmm8
        mulpd   K_G01(%rip), %xmm8
        movapd  %xmm1, %xmm9
        mulpd   K_G06(%rip), %xmm9
        movapd  %xmm6, %xmm10
        mulpd   K_G03(%rip), %xmm10
        movapd  %xmm8, %xmm7
        addpd   %xmm9, %xmm7
        addpd   %xmm10, %xmm7
        movapd  %xmm8, %xmm5
        divpd   %xmm7, %xmm5
        movapd  %xmm9, %xmm12
        divpd   %xmm7, %xmm12
        movapd  %xmm10, %xmm13
        divpd   %xmm7, %xmm13
        movupd  PM_P1(%rsp), %xmm11
        mulpd   %xmm5, %xmm11
        movupd  PM_P2(%rsp), %xmm8
        mulpd   %xmm12, %xmm8
        addpd   %xmm8, %xmm11
        movupd  PM_P3(%rsp), %xmm9
        mulpd   %xmm13, %xmm9
        addpd   %xmm9, %xmm11               # sum_k w^+_k P_k

        # q+ = f*sum + (1-f)*q0
        movapd  %xmm11, %xmm12
        mulpd   %xmm14, %xmm12
        movapd  K_ONE(%rip), %xmm10
        subpd   %xmm14, %xmm10
        mulpd   %xmm2, %xmm10
        addpd   %xmm10, %xmm12              # V+

        # minus weights, alpha = (0.3,0.6,0.1)*(1+t)
        movapd  %xmm0, %xmm8
        mulpd   K_G03(%rip), %xmm8
        movapd  %xmm1, %xmm9
        mulpd   K_G06(%rip), %xmm9
        movapd  %xmm6, %xmm10
        mulpd   K_G01(%rip), %xmm10
        movapd  %xmm8, %xmm7
        addpd   %xmm9, %xmm7
        addpd   %xmm10, %xmm7
        movapd  %xmm8, %xmm5
        divpd   %xmm7, %xmm5
        movapd  %xmm9, %xmm11
        divpd   %xmm7, %xmm11
        movapd  %xmm10, %xmm13
        divpd   %xmm7, %xmm13
        movupd  PM_M1(%rsp), %xmm8
        mulpd   %xmm5, %xmm8
        movupd  PM_M2(%rsp), %xmm9
        mulpd   %xmm11, %xmm9
        addpd   %xmm9, %xmm8
        movupd  PM_M3(%rsp), %xmm9
        mulpd   %xmm13, %xmm9
        addpd   %xmm9, %xmm8

        movapd  %xmm8, %xmm13
        mulpd   %xmm14, %xmm13
        addpd   %xmm10, %xmm13              # V-

        # limiter: if (V+ - q0)*(q0 - V-) <= 0 both become q0
        movapd  %xmm12, %xmm5
        subpd   %xmm2, %xmm5
        movapd  %xmm2, %xmm6
        subpd   %xmm13, %xmm6
        mulpd   %xmm6, %xmm5
        cmppd   $2, K_ZERO(%rip), %xmm5     # mask
        movapd  %xmm5, %xmm15

        movapd  %xmm12, %xmm7
        andnpd  %xmm7, %xmm5
        movapd  %xmm15, %xmm7
        andpd   %xmm2, %xmm7
        orpd    %xmm7, %xmm5
        movupd  %xmm5, \off(\dstp)

        movapd  %xmm15, %xmm5
        andnpd  %xmm13, %xmm5
        movapd  %xmm15, %xmm7
        andpd   %xmm2, %xmm7
        orpd    %xmm7, %xmm5
        movupd  %xmm5, \off(\dstm)
        .endm

#
#  HLL (hybrid) flux component
#
        .macro  hflux fL, fR, uL, uR, out
        movsd   \fL(%rsp), %xmm0
        mulsd   T_SR(%rsp), %xmm0
        movsd   \fR(%rsp), %xmm1
        mulsd   T_SL(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   \uR(%rsp), %xmm1
        subsd   \uL(%rsp), %xmm1
        movsd   T_SR(%rsp), %xmm2
        mulsd   T_SL(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        movsd   T_SR(%rsp), %xmm2
        subsd   T_SL(%rsp), %xmm2
        divsd   %xmm2, %xmm0
        movsd   %xmm0, \out(%rsp)
        .endm

#
#  F = F_L + S_L (U*_L - U_L)  and  F = F_R + S_R (U*_R - U_R)
#
        .macro  faddL o
        movsd   T_ULS+\o(%rsp), %xmm0
        subsd   T_UL+\o(%rsp), %xmm0
        mulsd   T_SL(%rsp), %xmm0
        addsd   T_FL+\o(%rsp), %xmm0
        movsd   %xmm0, T_FRES+\o(%rsp)
        .endm

        .macro  faddR o
        movsd   T_URS+\o(%rsp), %xmm0
        subsd   T_UR+\o(%rsp), %xmm0
        mulsd   T_SR(%rsp), %xmm0
        addsd   T_FR+\o(%rsp), %xmm0
        movsd   %xmm0, T_FRES+\o(%rsp)
        .endm

        .macro  fcopyL o
        movsd   T_FL+\o(%rsp), %xmm0
        movsd   %xmm0, T_FRES+\o(%rsp)
        .endm

        .macro  fcopyR o
        movsd   T_FR+\o(%rsp), %xmm0
        movsd   %xmm0, T_FRES+\o(%rsp)
        .endm

        .text
        .balign 16
        .globl  ni_faceflux
        .type   ni_faceflux, @function
ni_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0x310, %rsp

        movsd   %xmm0, T_TINY(%rsp)
        movsd   %xmm1, T_SMALLD(%rsp)
        movsd   %xmm2, T_SMALLP(%rsp)
        movsd   %xmm3, T_CVISC(%rsp)
        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # q
        movq    %rdx, %r14              # shock
        movq    %rcx, %rbx              # hybrid
        movq    %r8,  %r15              # flux

        leaq    T_VL(%rsp), %rsi        # V_L (16 bytes buffers, use movupd)
        leaq    T_VR(%rsp), %rdi        # V_R
        leaq    T_S1(%rsp), %rax        # scratch
        leaq    T_S2(%rsp), %rcx        # scratch

        xorq    %rbp, %rbp              # f = 0
        leaq    112(%r13), %r10         # base of cell f-1
        movq    %r10, %r11
        addq    $56, %r11               # base of cell f
        movq    %r14, %r8               # &shock[f]
        movq    %r15, %r9               # &flux[5f]

.Lface_top:
        flatten %r10, T_FA(%rsp)
        flatten %r11, T_FB(%rsp)

        # V_L = Q^+_{f-1}
        movsd   T_FA(%rsp), %xmm14
        shufpd  $0, %xmm14, %xmm14
        recon   %r10, %rsi, %rax, 0
        recon   %r10, %rsi, %rax, 16
        recon   %r10, %rsi, %rax, 40
        recon   %r10, %rsi, %rax, 32

        # V_R = Q^-_{f}
        movsd   T_FB(%rsp), %xmm14
        shufpd  $0, %xmm14, %xmm14
        recon   %r11, %rcx, %rdi, 0
        recon   %r11, %rcx, %rdi, 16
        recon   %r11, %rcx, %rdi, 40
        recon   %r11, %rcx, %rdi, 32

        # ---- clamp the face states and detect the "almost zero" case
        movb    $0, T_ZFLAG(%rsp)

        movsd   T_SMALLD(%rsp), %xmm0
        movsd   0(%rsi), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0(%rsi)
        movsd   T_SMALLP(%rsp), %xmm0
        movsd   32(%rsi), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%rsi)
        movsd   T_SMALLD(%rsp), %xmm0
        movsd   0(%rdi), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 0(%rdi)
        movsd   T_SMALLP(%rsp), %xmm0
        movsd   32(%rdi), %xmm1
        maxsd   %xmm0, %xmm1
        movsd   %xmm1, 32(%rdi)

        movsd   0(%rsi), %xmm0
        ucomisd T_TINY(%rsp), %xmm0
        setb    %al
        ucomisd K_ZERO(%rip), %xmm0
        seta    %dl
        andb    %dl, %al
        orb     %al, T_ZFLAG(%rsp)

        movsd   32(%rsi), %xmm0
        ucomisd T_TINY(%rsp), %xmm0
        setb    %al
        ucomisd K_ZERO(%rip), %xmm0
        seta    %dl
        andb    %dl, %al
        orb     %al, T_ZFLAG(%rsp)

        movsd   0(%rdi), %xmm0
        ucomisd T_TINY(%rsp), %xmm0
        setb    %al
        ucomisd K_ZERO(%rip), %xmm0
        seta    %dl
        andb    %dl, %al
        orb     %al, T_ZFLAG(%rsp)

        movsd   32(%rdi), %xmm0
        ucomisd T_TINY(%rsp), %xmm0
        setb    %al
        ucomisd K_ZERO(%rip), %xmm0
        seta    %dl
        andb    %dl, %al
        orb     %al, T_ZFLAG(%rsp)

        cmpb    $0, T_ZFLAG(%rsp)
        jne     .Lflux_zero

        # ---- sound speeds
        movsd   40(%rsi), %xmm0
        mulsd   32(%rsi), %xmm0
        divsd   0(%rsi), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, T_CL(%rsp)

        movsd   40(%rdi), %xmm0
        mulsd   32(%rdi), %xmm0
        divsd   0(%rdi), %xmm0
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, T_CR(%rsp)

        # ---- U_L, F_L
        movsd   0(%rsi), %xmm0
        movsd   %xmm0, T_UL(%rsp)
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, T_UL+8(%rsp)
        movsd   0(%rsi), %xmm0
        mulsd   16(%rsi), %xmm0
        movsd   %xmm0, T_UL+16(%rsp)
        movsd   0(%rsi), %xmm0
        mulsd   24(%rsi), %xmm0
        movsd   %xmm0, T_UL+24(%rsp)

        movsd   8(%rsi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rsi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0(%rsi), %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   K_HALF(%rip), %xmm1
        addsd   48(%rsi), %xmm1
        movsd   %xmm1, T_UL+32(%rsp)

        movsd   T_UL+8(%rsp), %xmm0
        movsd   %xmm0, T_FL(%rsp)
        mulsd   8(%rsi), %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, T_FL+8(%rsp)
        movsd   T_UL+8(%rsp), %xmm0
        mulsd   16(%rsi), %xmm0
        movsd   %xmm0, T_FL+16(%rsp)
        movsd   T_UL+8(%rsp), %xmm0
        mulsd   24(%rsi), %xmm0
        movsd   %xmm0, T_FL+24(%rsp)
        movsd   T_UL+32(%rsp), %xmm0
        addsd   32(%rsi), %xmm0
        mulsd   8(%rsi), %xmm0
        movsd   %xmm0, T_FL+32(%rsp)

        # ---- U_R, F_R
        movsd   0(%rdi), %xmm0
        movsd   %xmm0, T_UR(%rsp)
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, T_UR+8(%rsp)
        movsd   0(%rdi), %xmm0
        mulsd   16(%rdi), %xmm0
        movsd   %xmm0, T_UR+16(%rsp)
        movsd   0(%rdi), %xmm0
        mulsd   24(%rdi), %xmm0
        movsd   %xmm0, T_UR+24(%rsp)

        movsd   8(%rdi), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rdi), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0(%rdi), %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   K_HALF(%rip), %xmm1
        addsd   48(%rdi), %xmm1
        movsd   %xmm1, T_UR+32(%rsp)

        movsd   T_UR+8(%rsp), %xmm0
        movsd   %xmm0, T_FR(%rsp)
        mulsd   8(%rdi), %xmm0
        addsd   32(%rdi), %xmm0
        movsd   %xmm0, T_FR+8(%rsp)
        movsd   T_UR+8(%rsp), %xmm0
        mulsd   16(%rdi), %xmm0
        movsd   %xmm0, T_FR+16(%rsp)
        movsd   T_UR+8(%rsp), %xmm0
        mulsd   24(%rdi), %xmm0
        movsd   %xmm0, T_FR+24(%rsp)
        movsd   T_UR+32(%rsp), %xmm0
        addsd   32(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        movsd   %xmm0, T_FR+32(%rsp)

        # ---- wave speeds
        movsd   8(%rsi), %xmm0
        subsd   T_CL(%rsp), %xmm0
        movsd   8(%rdi), %xmm1
        subsd   T_CR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, T_SL(%rsp)

        movsd   8(%rsi), %xmm0
        addsd   T_CL(%rsp), %xmm0
        movsd   8(%rdi), %xmm1
        addsd   T_CR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, T_SR(%rsp)

        # ---- choose solver
        testq   %rbx, %rbx
        je      .Lriemann
        cmpq    $0, (%r8)
        jne     .Lhybrid
        cmpq    $0, 8(%r8)
        jne     .Lhybrid

.Lriemann:
        movsd   T_SL(%rsp), %xmm0
        subsd   8(%rsi), %xmm0
        movsd   %xmm0, T_NL(%rsp)
        movsd   T_SR(%rsp), %xmm0
        subsd   8(%rdi), %xmm0
        movsd   %xmm0, T_NR(%rsp)

        # q* = (rhoR*uR*NR - rhoL*uL*NL + pL - pR)/(rhoR*NR - rhoL*NL)
        movsd   0(%rdi), %xmm0
        mulsd   8(%rdi), %xmm0
        mulsd   T_NR(%rsp), %xmm0
        movsd   0(%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        mulsd   T_NL(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   32(%rsi), %xmm1
        subsd   32(%rdi), %xmm1
        addsd   %xmm1, %xmm0
        movsd   0(%rdi), %xmm1
        mulsd   T_NR(%rsp), %xmm1
        movsd   0(%rsi), %xmm2
        mulsd   T_NL(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        divsd   %xmm1, %xmm0
        movsd   %xmm0, T_QSTAR(%rsp)

        # p* = rhoL*NL*(q* - uL) + pL
        movsd   0(%rsi), %xmm0
        mulsd   T_NL(%rsp), %xmm0
        movsd   T_QSTAR(%rsp), %xmm1
        subsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, T_PSTAR(%rsp)

        # D_L = S_L - q*, D_R = S_R - q*
        movsd   T_SL(%rsp), %xmm0
        subsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, T_DL(%rsp)
        movsd   T_SR(%rsp), %xmm0
        subsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, T_DR(%rsp)

        # U*_L
        movsd   0(%rsi), %xmm0
        mulsd   T_NL(%rsp), %xmm0
        divsd   T_DL(%rsp), %xmm0
        movsd   %xmm0, T_ULS(%rsp)
        mulsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, T_ULS+8(%rsp)

        movsd   0(%rsi), %xmm0
        mulsd   16(%rsi), %xmm0
        mulsd   T_NL(%rsp), %xmm0
        divsd   T_DL(%rsp), %xmm0
        movsd   %xmm0, T_ULS+16(%rsp)

        movsd   0(%rsi), %xmm0
        mulsd   24(%rsi), %xmm0
        mulsd   T_NL(%rsp), %xmm0
        divsd   T_DL(%rsp), %xmm0
        movsd   %xmm0, T_ULS+24(%rsp)

        movsd   T_UL+32(%rsp), %xmm0
        mulsd   T_NL(%rsp), %xmm0
        movsd   T_PSTAR(%rsp), %xmm1
        mulsd   T_QSTAR(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   32(%rsi), %xmm1
        mulsd   8(%rsi), %xmm1
        subsd   %xmm1, %xmm0
        divsd   T_DL(%rsp), %xmm0
        movsd   %xmm0, T_ULS+32(%rsp)

        # U*_R
        movsd   0(%rdi), %xmm0
        mulsd   T_NR(%rsp), %xmm0
        divsd   T_DR(%rsp), %xmm0
        movsd   %xmm0, T_URS(%rsp)
        mulsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, T_URS+8(%rsp)

        movsd   0(%rdi), %xmm0
        mulsd   16(%rdi), %xmm0
        mulsd   T_NR(%rsp), %xmm0
        divsd   T_DR(%rsp), %xmm0
        movsd   %xmm0, T_URS+16(%rsp)

        movsd   0(%rdi), %xmm0
        mulsd   24(%rdi), %xmm0
        mulsd   T_NR(%rsp), %xmm0
        divsd   T_DR(%rsp), %xmm0
        movsd   %xmm0, T_URS+24(%rsp)

        movsd   T_UR+32(%rsp), %xmm0
        mulsd   T_NR(%rsp), %xmm0
        movsd   T_PSTAR(%rsp), %xmm1
        mulsd   T_QSTAR(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   32(%rdi), %xmm1
        mulsd   8(%rdi), %xmm1
        subsd   %xmm1, %xmm0
        divsd   T_DR(%rsp), %xmm0
        movsd   %xmm0, T_URS+32(%rsp)

        # ---- select the Riemann flux
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, T_SL(%rsp)
        jb      .Lsl_neg
        fcopyL  0
        fcopyL  8
        fcopyL  16
        fcopyL  24
        fcopyL  32
        jmp     .Lvisc

.Lsl_neg:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, T_QSTAR(%rsp)
        jb      .Lq_neg
        faddL   0
        faddL   8
        faddL   16
        faddL   24
        faddL   32
        jmp     .Lvisc

.Lq_neg:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, T_SR(%rsp)
        jb      .Lsr_neg
        faddR   0
        faddR   8
        faddR   16
        faddR   24
        faddR   32
        jmp     .Lvisc

.Lsr_neg:
        fcopyR  0
        fcopyR  8
        fcopyR  16
        fcopyR  24
        fcopyR  32
        jmp     .Lvisc

.Lhybrid:
        # HLL flux, used when hybrid != 0 and H holds
        hflux   T_FL,    T_FR,    T_UL,    T_UR,    T_FRES
        hflux   T_FL+8,  T_FR+8,  T_UL+8,  T_UR+8,  T_FRES+8
        hflux   T_FL+16, T_FR+16, T_UL+16, T_UR+16, T_FRES+16
        hflux   T_FL+24, T_FR+24, T_UL+24, T_UR+24, T_FRES+24
        hflux   T_FL+32, T_FR+32, T_UL+32, T_UR+32, T_FRES+32
        jmp     .Lvisc

.Lflux_zero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, T_FRES(%rsp)
        movsd   %xmm0, T_FRES+8(%rsp)
        movsd   %xmm0, T_FRES+16(%rsp)
        movsd   %xmm0, T_FRES+24(%rsp)
        movsd   %xmm0, T_FRES+32(%rsp)

.Lvisc:
        # nu = C_v * max(u_A - u_B, 0)
        movsd   8(%r10), %xmm0
        subsd   8(%r11), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   T_CVISC(%rsp), %xmm0
        movsd   %xmm0, T_NU(%rsp)
        movsd   %xmm0, %xmm7

        # mass
        movsd   0(%r10), %xmm0
        subsd   0(%r11), %xmm0
        mulsd   %xmm7, %xmm0
        addsd   T_FRES(%rsp), %xmm0
        movsd   %xmm0, 0(%r9)

        # x momentum
        movsd   0(%r10), %xmm1
        mulsd   8(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   8(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        addsd   T_FRES+8(%rsp), %xmm1
        movsd   %xmm1, 8(%r9)

        # y momentum
        movsd   0(%r10), %xmm1
        mulsd   16(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   16(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        addsd   T_FRES+16(%rsp), %xmm1
        movsd   %xmm1, 16(%r9)

        # z momentum
        movsd   0(%r10), %xmm1
        mulsd   24(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   24(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm7, %xmm1
        addsd   T_FRES+24(%rsp), %xmm1
        movsd   %xmm1, 24(%r9)

        # energy
        movsd   8(%r10), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0(%r10), %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   K_HALF(%rip), %xmm1
        addsd   48(%r10), %xmm1

        movsd   8(%r11), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%r11), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%r11), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   0(%r11), %xmm3
        mulsd   %xmm2, %xmm3
        mulsd   K_HALF(%rip), %xmm3
        addsd   48(%r11), %xmm3

        subsd   %xmm3, %xmm1
        mulsd   %xmm7, %xmm1
        addsd   T_FRES+32(%rsp), %xmm1
        movsd   %xmm1, 32(%r9)

        # ---- next face
        addq    $1, %rbp
        addq    $56, %r10
        addq    $56, %r11
        addq    $8, %r8
        addq    $40, %r9
        cmpq    %r12, %rbp
        jle     .Lface_top

        addq    $0x310, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   ni_faceflux, .-ni_faceflux
