#
#  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                   double tiny, double smalldens, double smallpres,
#                   double cvisc, double *flux)
#
#  GNU assembler, AT&T syntax, x86-64 System V ABI.
#
        .text

        .section .rodata
        .balign 16
K_ZERO:
        .quad   0x0000000000000000
        .quad   0x0000000000000000
        .balign 16
K_ONE:
        .quad   0x3FF0000000000000
        .quad   0x3FF0000000000000
        .balign 16
K_HALF:
        .quad   0x3FE0000000000000
        .quad   0x3FE0000000000000
        .balign 16
K_4:
        .quad   0x4010000000000000
        .quad   0x4010000000000000
        .balign 16
K_ABS:
        .quad   0x7FFFFFFFFFFFFFFF
        .quad   0x7FFFFFFFFFFFFFFF
        .balign 16
K_1_3:
        .quad   0x3FD5555555555555
        .quad   0x3FD5555555555555
        .balign 16
K_5_6:
        .quad   0x3FEAAAAAAAAAAAAB
        .quad   0x3FEAAAAAAAAAAAAB
        .balign 16
K_7_6:
        .quad   0x3FF2AAAAAAAAAAAB
        .quad   0x3FF2AAAAAAAAAAAB
        .balign 16
K_11_6:
        .quad   0x3FFD555555555555
        .quad   0x3FFD555555555555
        .balign 16
K_13_12:
        .quad   0x3FF1555555555555
        .quad   0x3FF1555555555555
        .balign 16
K_1_4:
        .quad   0x3FD0000000000000
        .quad   0x3FD0000000000000
        .balign 16
K_1_6:
        .quad   0x3FC5555555555555
        .quad   0x3FC5555555555555
        .balign 16
K_G01:
        .quad   0x3FB999999999999A      # 0.1
        .quad   0x3FB999999999999A
        .balign 16
K_G03:
        .quad   0x3FD3333333333333      # 0.3
        .quad   0x3FD3333333333333
        .balign 16
K_G06:
        .quad   0x3FE3333333333333      # 0.6
        .quad   0x3FE3333333333333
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
        .quad   0x3FEB333333333333      # 0.85
        .quad   0x3FEB333333333333
        .balign 16
K_075:
        .quad   0x3FE8000000000000      # 0.75
        .quad   0x3FE8000000000000
        .balign 16
K_025:
        .quad   0x3FD0000000000000      # 0.25
        .quad   0x3FD0000000000000

#
#  Stack frame (byte offsets from %rsp)
#
        .equ    T_TINY,   0x00
        .equ    T_SMALLD, 0x08
        .equ    T_SMALLP, 0x10
        .equ    T_CVISC,  0x18
        .equ    T_FA,     0x20
        .equ    T_FB,     0x28
        .equ    T_ZFLAG,  0x30

        .equ    PM_P1,    0x40
        .equ    PM_P2,    0x50
        .equ    PM_P3,    0x60
        .equ    PM_M1,    0x70
        .equ    PM_M2,    0x80
        .equ    PM_M3,    0x90
        .equ    PM_Q0,    0xa0
        .equ    PM_OMF,   0xb0
        .equ    PM_VP,    0xc0
        .equ    PM_VM,    0xd0

        .equ    T_CL,     0xe0
        .equ    T_CR,     0xe8
        .equ    T_SL,     0xf0
        .equ    T_SR,     0xf8
        .equ    T_QSTAR,  0x100
        .equ    T_PSTAR,  0x108
        .equ    T_NL,     0x110
        .equ    T_NR,     0x118
        .equ    T_DL,     0x120
        .equ    T_DR,     0x128
        .equ    T_NU,     0x130

        .equ    T_VL,     0x140
        .equ    T_VR,     0x180
        .equ    T_S1,     0x1c0
        .equ    T_S2,     0x200
        .equ    T_UL,     0x240
        .equ    T_UR,     0x270
        .equ    T_FL,     0x2a0
        .equ    T_FR,     0x2d0
        .equ    T_ULS,    0x300
        .equ    T_URS,    0x330
        .equ    T_FRES,   0x3c0

#
#  flatten reg, dst
#
#   reg  = pointer to the 7 doubles of cell C
#   dst  = symbol of the slot where f_C is stored
#
        .macro  flatten reg, dst
        movsd   -24(\reg), %xmm0                # p(C-1)
        movsd   88(\reg), %xmm1                 # p(C+1)
        subsd   %xmm0, %xmm1
        andpd   K_ABS(%rip), %xmm1              # dpC = |p(C+1)-p(C-1)|
        movsd   144(\reg), %xmm2                # p(C+2)
        movsd   -80(\reg), %xmm3                # p(C-2)
        subsd   %xmm3, %xmm2
        andpd   K_ABS(%rip), %xmm2
        movsd   K_ETA(%rip), %xmm3
        maxsd   %xmm2, %xmm3                    # max(eta, |p(C+2)-p(C-2)|)
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0                    # b
        movsd   40(\reg), %xmm2                 # gamma
        mulsd   32(\reg), %xmm2                 # gamma*p
        movapd  %xmm1, %xmm4
        divsd   %xmm2, %xmm4                    # Z

        # a = max(0, min(1, (0.85-b)/(0.85-0.75)))
        movsd   K_085(%rip), %xmm5
        subsd   %xmm0, %xmm5
        movsd   K_085(%rip), %xmm6
        subsd   K_075(%rip), %xmm6
        divsd   %xmm6, %xmm5
        movsd   K_ONE(%rip), %xmm6
        minsd   %xmm5, %xmm6
        xorpd   %xmm7, %xmm7
        maxsd   %xmm6, %xmm7                    # a

        movsd   64(\reg), %xmm5                 # u(C+1)
        movsd   8(\reg), %xmm6                  # u(C)
        ucomisd %xmm6, %xmm5
        jae     1f                              # u(C+1) >= u(C)  ->  f = 1
        movsd   K_075(%rip), %xmm5
        subsd   %xmm4, %xmm5                    # 0.75 - Z
        movsd   K_075(%rip), %xmm6
        subsd   K_025(%rip), %xmm6              # 0.75 - 0.25
        divsd   %xmm6, %xmm5
        movsd   K_ONE(%rip), %xmm6
        minsd   %xmm5, %xmm6
        maxsd   %xmm7, %xmm6
        movsd   %xmm6, \dst(%rsp)
        jmp     2f
1:
        movsd   K_ONE(%rip), %xmm6
        movsd   %xmm6, \dst(%rsp)
2:
        .endm

#
#  recon reg, dstp, dstm, off
#
#   reg  = pointer to the 7 doubles of cell C
#   dstp = symbol of the buffer receiving Q+_C  (7 doubles)
#   dstm = symbol of the buffer receiving Q-_C  (7 doubles)
#   off  = byte offset of the first of the two variables worked on
#   %xmm14 must hold the flattening factor f_C in both lanes
#
        .macro  recon reg, dstp, dstm, off
        movupd  \off-112(\reg), %xmm0           # q(-2)
        movupd  \off-56(\reg), %xmm1            # q(-1)
        movupd  \off(\reg), %xmm2               # q(0)
        movupd  \off+56(\reg), %xmm3            # q(+1)
        movupd  \off+112(\reg), %xmm4           # q(+2)
        movupd  %xmm2, PM_Q0(%rsp)

        # ---- P1 = (1/3)a - (7/6)b + (11/6)c
        movapd  %xmm0, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulpd   K_7_6(%rip), %xmm6
        subpd   %xmm6, %xmm5
        movapd  %xmm2, %xmm6
        mulpd   K_11_6(%rip), %xmm6
        addpd   %xmm6, %xmm5
        movupd  %xmm5, PM_P1(%rsp)

        # ---- P2 = -(1/6)b + (5/6)c + (1/3)d
        movapd  %xmm1, %xmm5
        mulpd   K_1_6(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        subpd   %xmm5, %xmm6
        movapd  %xmm3, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        addpd   %xmm5, %xmm6
        movupd  %xmm6, PM_P2(%rsp)

        # ---- P3 = (1/3)c + (5/6)d - (1/6)e
        movapd  %xmm2, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        addpd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulpd   K_1_6(%rip), %xmm6
        subpd   %xmm6, %xmm5
        movupd  %xmm5, PM_P3(%rsp)

        # ---- M1 = -(1/6)a + (5/6)b + (1/3)c
        movapd  %xmm0, %xmm5
        mulpd   K_1_6(%rip), %xmm5
        movapd  %xmm1, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        subpd   %xmm5, %xmm6
        movapd  %xmm2, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        addpd   %xmm5, %xmm6
        movupd  %xmm6, PM_M1(%rsp)

        # ---- M2 = (1/3)b + (5/6)c - (1/6)d
        movapd  %xmm1, %xmm5
        mulpd   K_1_3(%rip), %xmm5
        movapd  %xmm2, %xmm6
        mulpd   K_5_6(%rip), %xmm6
        addpd   %xmm5, %xmm6
        movapd  %xmm3, %xmm5
        mulpd   K_1_6(%rip), %xmm5
        subpd   %xmm5, %xmm6
        movupd  %xmm6, PM_M2(%rsp)

        # ---- M3 = (11/6)c - (7/6)d + (1/3)e
        movapd  %xmm2, %xmm5
        mulpd   K_11_6(%rip), %xmm5
        movapd  %xmm3, %xmm6
        mulpd   K_7_6(%rip), %xmm6
        subpd   %xmm6, %xmm5
        movapd  %xmm4, %xmm6
        mulpd   K_1_3(%rip), %xmm6
        addpd   %xmm6, %xmm5
        movupd  %xmm5, PM_M3(%rsp)

        # ---- beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2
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

        # ---- beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2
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

        # ---- beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2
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

        # ---- tau5 = |beta1 - beta3|
        movapd  %xmm8, %xmm11
        subpd   %xmm10, %xmm11
        andpd   K_ABS(%rip), %xmm11

        # ---- t_k = tau5/(beta_k + 1e-36)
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
        movapd  %xmm11, %xmm15
        divpd   %xmm5, %xmm15

        # ---- r_k = 1 + t_k
        addpd   K_ONE(%rip), %xmm12
        addpd   K_ONE(%rip), %xmm13
        addpd   K_ONE(%rip), %xmm15

        # ---- omega^+
        movapd  %xmm12, %xmm5
        mulpd   K_G01(%rip), %xmm5
        movapd  %xmm13, %xmm6
        mulpd   K_G06(%rip), %xmm6
        movapd  %xmm15, %xmm7
        mulpd   K_G03(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addpd   %xmm6, %xmm8
        addpd   %xmm7, %xmm8
        divpd   %xmm8, %xmm5
        divpd   %xmm8, %xmm6
        divpd   %xmm8, %xmm7

        movupd  PM_P1(%rsp), %xmm1
        mulpd   %xmm5, %xmm1
        movupd  PM_P2(%rsp), %xmm2
        mulpd   %xmm6, %xmm2
        addpd   %xmm2, %xmm1
        movupd  PM_P3(%rsp), %xmm2
        mulpd   %xmm7, %xmm2
        addpd   %xmm2, %xmm1                   # sum_k omega^+_k P_k

        # ---- (1-f)*q0
        movapd  K_ONE(%rip), %xmm0
        subpd   %xmm14, %xmm0
        movupd  PM_Q0(%rsp), %xmm2
        mulpd   %xmm0, %xmm2
        movupd  %xmm2, PM_OMF(%rsp)

        # ---- V+
        mulpd   %xmm14, %xmm1
        addpd   %xmm2, %xmm1
        movupd  %xmm1, PM_VP(%rsp)

        # ---- omega^-
        movapd  %xmm12, %xmm5
        mulpd   K_G03(%rip), %xmm5
        movapd  %xmm13, %xmm6
        mulpd   K_G06(%rip), %xmm6
        movapd  %xmm15, %xmm7
        mulpd   K_G01(%rip), %xmm7
        movapd  %xmm5, %xmm8
        addpd   %xmm6, %xmm8
        addpd   %xmm7, %xmm8
        divpd   %xmm8, %xmm5
        divpd   %xmm8, %xmm6
        divpd   %xmm8, %xmm7

        movupd  PM_M1(%rsp), %xmm1
        mulpd   %xmm5, %xmm1
        movupd  PM_M2(%rsp), %xmm2
        mulpd   %xmm6, %xmm2
        addpd   %xmm2, %xmm1
        movupd  PM_M3(%rsp), %xmm2
        mulpd   %xmm7, %xmm2
        addpd   %xmm2, %xmm1                   # sum_k omega^-_k M_k

        # ---- V-
        mulpd   %xmm14, %xmm1
        movupd  PM_OMF(%rsp), %xmm2
        addpd   %xmm2, %xmm1
        movupd  %xmm1, PM_VM(%rsp)

        # ---- limiter: (V+ - q0)(q0 - V-) <= 0  ->  both = q0
        movupd  PM_VP(%rsp), %xmm5
        movupd  PM_VM(%rsp), %xmm7
        movupd  PM_Q0(%rsp), %xmm2
        movapd  %xmm5, %xmm6
        subpd   %xmm2, %xmm6
        movapd  %xmm2, %xmm8
        subpd   %xmm7, %xmm8
        mulpd   %xmm8, %xmm6
        cmppd   $2, K_ZERO(%rip), %xmm6
        movapd  %xmm6, %xmm4                   # mask
        movapd  %xmm6, %xmm0
        andpd   %xmm2, %xmm0                   # mask & q0
        andnpd  %xmm5, %xmm6                   # ~mask & V+
        orpd    %xmm0, %xmm6
        movupd  %xmm6, \off+\dstp(%rsp)
        movapd  %xmm4, %xmm6
        andnpd  %xmm7, %xmm6                   # ~mask & V-
        orpd    %xmm0, %xmm6
        movupd  %xmm6, \off+\dstm(%rsp)
        .endm

#
#  makeuf streg, ubuf, fbuf
#
#  U = (rho, rho u, rho v, rho w, E) ,
#  F = (rho u, rho u u + p, rho u v, rho u w, (E+p) u)
#
        .macro  makeuf streg, ubuf, fbuf
        movsd   0(\streg), %xmm0
        movsd   %xmm0, \ubuf+0(%rsp)
        mulsd   8(\streg), %xmm0
        movsd   %xmm0, \ubuf+8(%rsp)
        movsd   0(\streg), %xmm0
        mulsd   16(\streg), %xmm0
        movsd   %xmm0, \ubuf+16(%rsp)
        movsd   0(\streg), %xmm0
        mulsd   24(\streg), %xmm0
        movsd   %xmm0, \ubuf+24(%rsp)

        movsd   8(\streg), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(\streg), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(\streg), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   0(\streg), %xmm1
        mulsd   %xmm0, %xmm1
        mulsd   K_HALF(%rip), %xmm1
        addsd   48(\streg), %xmm1
        movsd   %xmm1, \ubuf+32(%rsp)

        movsd   \ubuf+8(%rsp), %xmm0
        movsd   %xmm0, \fbuf+0(%rsp)
        mulsd   8(\streg), %xmm0
        addsd   32(\streg), %xmm0
        movsd   %xmm0, \fbuf+8(%rsp)
        movsd   \ubuf+8(%rsp), %xmm0
        mulsd   16(\streg), %xmm0
        movsd   %xmm0, \fbuf+16(%rsp)
        movsd   \ubuf+8(%rsp), %xmm0
        mulsd   24(\streg), %xmm0
        movsd   %xmm0, \fbuf+24(%rsp)
        movsd   \ubuf+32(%rsp), %xmm0
        addsd   32(\streg), %xmm0
        mulsd   8(\streg), %xmm0
        movsd   %xmm0, \fbuf+32(%rsp)
        .endm

#
#  makeustar streg, nsym, dsym, usym, sbuf
#
        .macro  makeustar streg, nsym, dsym, usym, sbuf
        movsd   0(\streg), %xmm0
        mulsd   \nsym(%rsp), %xmm0
        divsd   \dsym(%rsp), %xmm0
        movsd   %xmm0, \sbuf+0(%rsp)
        mulsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, \sbuf+8(%rsp)
        movsd   0(\streg), %xmm0
        mulsd   16(\streg), %xmm0
        mulsd   \nsym(%rsp), %xmm0
        divsd   \dsym(%rsp), %xmm0
        movsd   %xmm0, \sbuf+16(%rsp)
        movsd   0(\streg), %xmm0
        mulsd   24(\streg), %xmm0
        mulsd   \nsym(%rsp), %xmm0
        divsd   \dsym(%rsp), %xmm0
        movsd   %xmm0, \sbuf+24(%rsp)
        movsd   \usym+32(%rsp), %xmm0
        mulsd   \nsym(%rsp), %xmm0
        movsd   T_PSTAR(%rsp), %xmm1
        mulsd   T_QSTAR(%rsp), %xmm1
        addsd   %xmm1, %xmm0
        movsd   32(\streg), %xmm1
        mulsd   8(\streg), %xmm1
        subsd   %xmm1, %xmm0
        divsd   \dsym(%rsp), %xmm0
        movsd   %xmm0, \sbuf+32(%rsp)
        .endm

#
#  zchk val   : flag set if (0 < val < tiny)
#
        .macro  zchk val
        movsd   \val(%rsp), %xmm0
        movsd   T_TINY(%rsp), %xmm1
        ucomisd %xmm1, %xmm0
        jae     1f
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jbe     1f
        movb    $1, T_ZFLAG(%rsp)
1:
        .endm

#
#  flux selection helpers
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

        .macro  fcopyL5
        fcopyL  0
        fcopyL  8
        fcopyL  16
        fcopyL  24
        fcopyL  32
        .endm

        .macro  fcopyR5
        fcopyR  0
        fcopyR  8
        fcopyR  16
        fcopyR  24
        fcopyR  32
        .endm

        .macro  hflux o
        movsd   T_FL+\o(%rsp), %xmm0
        mulsd   T_SR(%rsp), %xmm0
        movsd   T_FR+\o(%rsp), %xmm1
        mulsd   T_SL(%rsp), %xmm1
        subsd   %xmm1, %xmm0
        movsd   T_UR+\o(%rsp), %xmm1
        subsd   T_UL+\o(%rsp), %xmm1
        movsd   T_SR(%rsp), %xmm2
        mulsd   T_SL(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   %xmm2, %xmm0
        movsd   T_SR(%rsp), %xmm2
        subsd   T_SL(%rsp), %xmm2
        divsd   %xmm2, %xmm0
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
        subq    $0x3F0, %rsp

        movsd   %xmm0, T_TINY(%rsp)
        movsd   %xmm1, T_SMALLD(%rsp)
        movsd   %xmm2, T_SMALLP(%rsp)
        movsd   %xmm3, T_CVISC(%rsp)
        movq    %rdi, %r12              # n
        movq    %rsi, %r13              # q
        movq    %rdx, %r14              # shock
        movq    %rcx, %rbx              # hybrid
        movq    %r8, %r15               # flux

        xorq    %rbp, %rbp              # f = 0
        leaq    112(%r13), %r10         # base of cell f-1   (q+7*8*2)
        leaq    168(%r13), %r11         # base of cell f     (q+7*8*3)
        movq    %r14, %r8               # &shock[f]   (for cell f-1)
        movq    %r15, %r9               # &flux[5f]

.Lface_top:
        leaq    T_VL(%rsp), %rsi        # V_L
        leaq    T_VR(%rsp), %rdi        # V_R

        flatten %r10, T_FA
        flatten %r11, T_FB

        # ------- Q+_A (V_L)  and  Q-_A (discarded)
        movsd   T_FA(%rsp), %xmm14
        shufpd  $0, %xmm14, %xmm14
        recon   %r10, T_VL, T_S1, 0
        recon   %r10, T_VL, T_S1, 16
        recon   %r10, T_VL, T_S1, 32
        recon   %r10, T_VL, T_S1, 40

        # ------- Q+_B (discarded)  and  Q-_B (V_R)
        movsd   T_FB(%rsp), %xmm14
        shufpd  $0, %xmm14, %xmm14
        recon   %r11, T_S2, T_VR, 0
        recon   %r11, T_S2, T_VR, 16
        recon   %r11, T_S2, T_VR, 32
        recon   %r11, T_S2, T_VR, 40

        # ---- density / pressure floors
        movsd   T_VL(%rsp), %xmm0
        movsd   T_SMALLD(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, T_VL(%rsp)
        movsd   T_VL+32(%rsp), %xmm0
        movsd   T_SMALLP(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, T_VL+32(%rsp)
        movsd   T_VR(%rsp), %xmm0
        movsd   T_SMALLD(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, T_VR(%rsp)
        movsd   T_VR+32(%rsp), %xmm0
        movsd   T_SMALLP(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, T_VR+32(%rsp)

        # ---- near zero test
        movb    $0, T_ZFLAG(%rsp)
        zchk    T_VL
        zchk    T_VL+32
        zchk    T_VR
        zchk    T_VR+32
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

        # ---- conserved states and fluxes
        makeuf  %rsi, T_UL, T_FL
        makeuf  %rdi, T_UR, T_FR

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

        # ---- solver choice
        testq   %rbx, %rbx
        je      .Lriemann
        cmpq    $0, (%r8)               # shock[f]   : cell f-1
        jne     .Lhybrid
        cmpq    $0, 8(%r8)              # shock[f+1] : cell f
        jne     .Lhybrid

.Lriemann:
        # N_L = S_L - u_L, N_R = S_R - u_R
        movsd   T_SL(%rsp), %xmm0
        subsd   8(%rsi), %xmm0
        movsd   %xmm0, T_NL(%rsp)
        movsd   T_SR(%rsp), %xmm0
        subsd   8(%rdi), %xmm0
        movsd   %xmm0, T_NR(%rsp)

        # q* = (rhoR uR NR - rhoL uL NL + pL - pR)/(rhoR NR - rhoL NL)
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

        # p* = rhoL NL (q* - uL) + pL
        movsd   0(%rsi), %xmm0
        mulsd   T_NL(%rsp), %xmm0
        movsd   T_QSTAR(%rsp), %xmm1
        subsd   8(%rsi), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   32(%rsi), %xmm0
        movsd   %xmm0, T_PSTAR(%rsp)

        # D_s = S_s - q*
        movsd   T_SL(%rsp), %xmm0
        subsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, T_DL(%rsp)
        movsd   T_SR(%rsp), %xmm0
        subsd   T_QSTAR(%rsp), %xmm0
        movsd   %xmm0, T_DR(%rsp)

        makeustar %rsi, T_NL, T_DL, T_UL, T_ULS
        makeustar %rdi, T_NR, T_DR, T_UR, T_URS

        # ---- Riemann flux selection
        xorpd   %xmm0, %xmm0
        movsd   T_SL(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lsl_neg
        fcopyL5
        jmp     .Lvisc

.Lsl_neg:
        xorpd   %xmm0, %xmm0
        movsd   T_QSTAR(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lq_neg
        faddL   0
        faddL   8
        faddL   16
        faddL   24
        faddL   32
        jmp     .Lvisc

.Lq_neg:
        xorpd   %xmm0, %xmm0
        movsd   T_SR(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        jb      .Lsr_neg
        faddR   0
        faddR   8
        faddR   16
        faddR   24
        faddR   32
        jmp     .Lvisc

.Lsr_neg:
        fcopyR5
        jmp     .Lvisc

.Lhybrid:
        xorpd   %xmm0, %xmm0
        movsd   T_SL(%rsp), %xmm1
        ucomisd %xmm0, %xmm1
        ja      .Lh_left                # S_L > 0  ->  F_L
        movsd   T_SR(%rsp), %xmm2
        ucomisd %xmm0, %xmm2
        jb      .Lh_right               # S_L <= 0 and S_R < 0  ->  F_R
        hflux   0
        hflux   8
        hflux   16
        hflux   24
        hflux   32
        jmp     .Lvisc

.Lh_left:
        fcopyL5
        jmp     .Lvisc

.Lh_right:
        fcopyR5
        jmp     .Lvisc

.Lflux_zero:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, T_FRES(%rsp)
        movupd  %xmm0, T_FRES+16(%rsp)
        movsd   %xmm0, T_FRES+32(%rsp)

.Lvisc:
        # nu = cvisc * max(u_A - u_B, 0)
        movsd   8(%r10), %xmm0
        subsd   8(%r11), %xmm0
        xorpd   %xmm1, %xmm1
        maxsd   %xmm1, %xmm0
        mulsd   T_CVISC(%rsp), %xmm0
        movsd   %xmm0, T_NU(%rsp)

        # mass
        movsd   0(%r10), %xmm1
        subsd   0(%r11), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   T_FRES(%rsp), %xmm1
        movsd   %xmm1, 0(%r9)

        # x momentum
        movsd   0(%r10), %xmm1
        mulsd   8(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   8(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   T_FRES+8(%rsp), %xmm1
        movsd   %xmm1, 8(%r9)

        # y momentum
        movsd   0(%r10), %xmm1
        mulsd   16(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   16(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   T_FRES+16(%rsp), %xmm1
        movsd   %xmm1, 16(%r9)

        # z momentum
        movsd   0(%r10), %xmm1
        mulsd   24(%r10), %xmm1
        movsd   0(%r11), %xmm2
        mulsd   24(%r11), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   T_FRES+24(%rsp), %xmm1
        movsd   %xmm1, 24(%r9)

        # energy
        movsd   8(%r10), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   16(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   24(%r10), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   0(%r10), %xmm2
        mulsd   %xmm1, %xmm2
        mulsd   K_HALF(%rip), %xmm2
        addsd   48(%r10), %xmm2

        movsd   8(%r11), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%r11), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%r11), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   0(%r11), %xmm4
        mulsd   %xmm3, %xmm4
        mulsd   K_HALF(%rip), %xmm4
        addsd   48(%r11), %xmm4

        subsd   %xmm4, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   T_FRES+32(%rsp), %xmm2
        movsd   %xmm2, 32(%r9)

        # ---- next face
        addq    $1, %rbp
        addq    $56, %r10
        addq    $56, %r11
        addq    $8, %r8
        addq    $40, %r9
        cmpq    %r12, %rbp
        jle     .Lface_top

        addq    $0x3F0, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   ni_faceflux, .-ni_faceflux
