#
#  void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                      double tiny, double smalldens, double smallpres,
#                      double cvisc, double *flux);
#
#  System V AMD64 :  rdi = n, rsi = q, rdx = shock, rcx = hybrid,
#                    xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres,
#                    xmm3 = cvisc, r8 = flux
#
#  q[i] : 7 doubles per cell, cell i starts at q + 56*(i+4)
#          0 rho | 1 u | 2 v | 3 w | 4 p | 5 gamma | 6 eps
#  shock[i] : flag of cell i-1
#  flux[f] : 5 doubles for face f, face f sits between cells f-1 and f
#

# ---- local stack frame layout --------------------------------------------
        .equ SLOT_N,      0            # n
        .equ SLOT_Q,      8            # q
        .equ SLOT_SH,     16           # shock
        .equ SLOT_HY,     24           # hybrid
        .equ SLOT_TINY,   32
        .equ SLOT_SD,     40           # smalldens
        .equ SLOT_SP,     48           # smallpres
        .equ SLOT_CV,     56           # cvisc
        .equ SLOT_FT0,    64           # ft for j = f-2
        .equ SLOT_FT1,    72           # ft for j = f-1
        .equ SLOT_FT2,    80           # ft for j = f
        .equ SLOT_FT3,    88           # ft for j = f+1
        .equ SLOT_FA,     96           # f_C for cell (f-1)
        .equ SLOT_FB,     104          # f_C for cell f
        .equ SLOT_L,      112          # V_L (7)  -> 112..167
        .equ SLOT_R,      168          # V_R (7)  -> 168..223
        .equ SLOT_S,      224          # scratch (7) -> 224..279
        .equ SLOT_ULL,    280          # U_L (5)  -> 280..319
        .equ SLOT_URR,    320          # U_R (5)  -> 320..359
        .equ SLOT_UFL,    360          # F_L (5)  -> 360..399
        .equ SLOT_UFR,    400          # F_R (5)  -> 400..439
        .equ SLOT_USL,    440          # U*_L (5) -> 440..479
        .equ SLOT_USR,    480          # U*_R (5) -> 480..519
        .equ SLOT_RES,    520          # flux atom (5) -> 520..559
        .equ SLOT_SL,     560
        .equ SLOT_SR,     568
        .equ SLOT_QS,     576          # q*
        .equ SLOT_PS,     584          # p*
        .equ SLOT_NL,     592          # N_L
        .equ SLOT_NR,     600          # N_R
        .equ SLOT_DL,     608          # D_L
        .equ SLOT_DR,     616          # D_R
        .equ SLOT_C1312,  624          # 13/12
        .equ SLOT_C13,    632          # 1/3
        .equ SLOT_C76,    640          # 7/6
        .equ SLOT_C116,   648          # 11/6
        .equ SLOT_C56,    656          # 5/6
        .equ SLOT_C16,    664          # 1/6
        .equ SLOT_CBDEN,  672          # (0.85 - 0.75)

# ---------------------------------------------------------------------------
#  flattening factor ft_j   (addressing: %rbp points to cell f, joff = 56*(j-f))
# ---------------------------------------------------------------------------
        .macro  FT_J joff, dest
        movsd   \joff+88(%rbp), %xmm0          # p_{j+1}
        subsd   \joff-24(%rbp), %xmm0          # p_{j+1} - p_{j-1}
        andpd   .LC_abs(%rip), %xmm0           # Delta p
        movsd   \joff+144(%rbp), %xmm1         # p_{j+2}
        subsd   \joff-80(%rbp), %xmm1          # p_{j+2} - p_{j-2}
        andpd   .LC_abs(%rip), %xmm1
        maxsd   .LC_eta(%rip), %xmm1           # max(eta, |..|)
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2                   # b
        movsd   \joff+40(%rbp), %xmm3          # gamma_j
        mulsd   \joff+32(%rbp), %xmm3          # gamma_j*p_j
        divsd   %xmm3, %xmm0                   # Z
        movsd   .LC_085(%rip), %xmm3
        subsd   %xmm2, %xmm3                   # 0.85 - b
        divsd   SLOT_CBDEN(%rsp), %xmm3        # /(0.85-0.75)
        minsd   .LC_one(%rip), %xmm3
        maxsd   .LC_zero(%rip), %xmm3          # a
        movsd   \joff+64(%rbp), %xmm4          # u_{j+1}
        movsd   \joff-48(%rbp), %xmm5          # u_{j-1}
        ucomisd %xmm5, %xmm4                   # u_{j+1} ? u_{j-1}
        jb      0f
        movsd   .LC_one(%rip), %xmm3           # ft = 1
        jmp     1f
0:
        movsd   .LC_075(%rip), %xmm4
        subsd   %xmm0, %xmm4                   # 0.75 - Z
        addsd   %xmm4, %xmm4                   # /(0.75-0.25)
        minsd   .LC_one(%rip), %xmm4
        maxsd   %xmm4, %xmm3                   # max(a, min(1,t))
1:
        movsd   %xmm3, \dest(%rsp)
        .endm

# ---------------------------------------------------------------------------
#  WENO5 reconstruction of one cell for all 7 variables:
#   %basep : pointer to the cell, advanced by 8 per variable
#   %destp : q+ output,      advanced by 8
#   %destm : q- output,      advanced by 8
#   flslot : stack slot holding f_C
# ---------------------------------------------------------------------------
        .macro  RECON_CELL basep, destp, destm, flslot
        xorl    %r11d, %r11d
.Lrc\@:
        movsd   -112(\basep), %xmm0            # q_{-2}
        movsd   -56(\basep), %xmm1             # q_{-1}
        movsd   0(\basep), %xmm2               # q_0
        movsd   56(\basep), %xmm3              # q_1
        movsd   112(\basep), %xmm4             # q_2

        # beta1 = 13/12 (x0-2x1+x2)^2 + 1/4 (x0-4x1+3x2)^2
        movsd   %xmm1, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm0, %xmm6
        subsd   %xmm5, %xmm6
        addsd   %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   SLOT_C1312(%rsp), %xmm6
        movsd   %xmm1, %xmm5
        mulsd   .LC_four(%rip), %xmm5
        movsd   %xmm0, %xmm7
        subsd   %xmm5, %xmm7
        movsd   %xmm2, %xmm5
        mulsd   .LC_three(%rip), %xmm5
        addsd   %xmm5, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC_quarter(%rip), %xmm7
        addsd   %xmm7, %xmm6                   # beta1

        # beta2 = 13/12 (x1-2x2+x3)^2 + 1/4 (x1-x3)^2
        movsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm1, %xmm7
        subsd   %xmm5, %xmm7
        addsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   SLOT_C1312(%rsp), %xmm7
        movsd   %xmm1, %xmm5
        subsd   %xmm3, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_quarter(%rip), %xmm5
        addsd   %xmm5, %xmm7                   # beta2

        # beta3 = 13/12 (x2-2x3+x4)^2 + 1/4 (3x2-4x3+x4)^2
        movsd   %xmm3, %xmm5
        addsd   %xmm5, %xmm5
        movsd   %xmm2, %xmm8
        subsd   %xmm5, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   SLOT_C1312(%rsp), %xmm8
        movsd   %xmm2, %xmm5
        mulsd   .LC_three(%rip), %xmm5
        movsd   %xmm3, %xmm9
        mulsd   .LC_four(%rip), %xmm9
        subsd   %xmm9, %xmm5
        addsd   %xmm4, %xmm5
        mulsd   %xmm5, %xmm5
        mulsd   .LC_quarter(%rip), %xmm5
        addsd   %xmm5, %xmm8                   # beta3

        # tau5 = |beta1 - beta3|
        movsd   %xmm6, %xmm9
        subsd   %xmm8, %xmm9
        andpd   .LC_abs(%rip), %xmm9

        # d_k = 1 + tau5/(beta_k + 1e-36)
        movsd   %xmm6, %xmm10
        addsd   .LC_eps36(%rip), %xmm10
        movsd   %xmm9, %xmm11
        divsd   %xmm10, %xmm11
        addsd   .LC_one(%rip), %xmm11          # d1
        movsd   %xmm7, %xmm10
        addsd   .LC_eps36(%rip), %xmm10
        movsd   %xmm9, %xmm12
        divsd   %xmm10, %xmm12
        addsd   .LC_one(%rip), %xmm12          # d2
        movsd   %xmm8, %xmm10
        addsd   .LC_eps36(%rip), %xmm10
        movsd   %xmm9, %xmm13
        divsd   %xmm10, %xmm13
        addsd   .LC_one(%rip), %xmm13          # d3

        xorpd   %xmm5, %xmm5                   # den+
        xorpd   %xmm8, %xmm8                   # den-
        xorpd   %xmm14, %xmm14                 # num+
        xorpd   %xmm15, %xmm15                 # num-

        # P1 = 1/3 x0 - 7/6 x1 + 11/6 x2
        movsd   %xmm0, %xmm6
        mulsd   SLOT_C13(%rsp), %xmm6
        movsd   %xmm1, %xmm7
        mulsd   SLOT_C76(%rsp), %xmm7
        subsd   %xmm7, %xmm6
        movsd   %xmm2, %xmm7
        mulsd   SLOT_C116(%rsp), %xmm7
        addsd   %xmm7, %xmm6                   # P1
        movsd   %xmm11, %xmm7
        mulsd   .LC_g01(%rip), %xmm7           # 0.1*d1
        addsd   %xmm7, %xmm5
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm14

        # M1 = -1/6 x0 + 5/6 x1 + 1/3 x2
        movsd   %xmm0, %xmm6
        mulsd   SLOT_C16(%rsp), %xmm6
        xorpd   %xmm9, %xmm9
        subsd   %xmm6, %xmm9
        movsd   %xmm1, %xmm7
        mulsd   SLOT_C56(%rsp), %xmm7
        addsd   %xmm7, %xmm9
        movsd   %xmm2, %xmm7
        mulsd   SLOT_C13(%rsp), %xmm7
        addsd   %xmm7, %xmm9                   # M1
        movsd   %xmm11, %xmm7
        mulsd   .LC_g03(%rip), %xmm7           # 0.3*d1
        addsd   %xmm7, %xmm8
        mulsd   %xmm9, %xmm7
        addsd   %xmm7, %xmm15

        # P2 = -1/6 x1 + 5/6 x2 + 1/3 x3
        movsd   %xmm1, %xmm6
        mulsd   SLOT_C16(%rsp), %xmm6
        xorpd   %xmm9, %xmm9
        subsd   %xmm6, %xmm9
        movsd   %xmm2, %xmm7
        mulsd   SLOT_C56(%rsp), %xmm7
        addsd   %xmm7, %xmm9
        movsd   %xmm3, %xmm7
        mulsd   SLOT_C13(%rsp), %xmm7
        addsd   %xmm7, %xmm9                   # P2
        movsd   %xmm12, %xmm7
        mulsd   .LC_g06(%rip), %xmm7           # 0.6*d2
        addsd   %xmm7, %xmm5
        mulsd   %xmm9, %xmm7
        addsd   %xmm7, %xmm14

        # M2 = 1/3 x1 + 5/6 x2 - 1/6 x3
        movsd   %xmm1, %xmm6
        mulsd   SLOT_C13(%rsp), %xmm6
        movsd   %xmm2, %xmm7
        mulsd   SLOT_C56(%rsp), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm3, %xmm7
        mulsd   SLOT_C16(%rsp), %xmm7
        subsd   %xmm7, %xmm6                   # M2
        movsd   %xmm12, %xmm7
        mulsd   .LC_g06(%rip), %xmm7           # 0.6*d2
        addsd   %xmm7, %xmm8
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm15

        # P3 = 1/3 x2 + 5/6 x3 - 1/6 x4
        movsd   %xmm2, %xmm6
        mulsd   SLOT_C13(%rsp), %xmm6
        movsd   %xmm3, %xmm7
        mulsd   SLOT_C56(%rsp), %xmm7
        addsd   %xmm7, %xmm6
        movsd   %xmm4, %xmm7
        mulsd   SLOT_C16(%rsp), %xmm7
        subsd   %xmm7, %xmm6                   # P3
        movsd   %xmm13, %xmm7
        mulsd   .LC_g03(%rip), %xmm7           # 0.3*d3
        addsd   %xmm7, %xmm5
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm14

        # M3 = 11/6 x2 - 7/6 x3 + 1/3 x4
        movsd   %xmm2, %xmm6
        mulsd   SLOT_C116(%rsp), %xmm6
        movsd   %xmm3, %xmm7
        mulsd   SLOT_C76(%rsp), %xmm7
        subsd   %xmm7, %xmm6
        movsd   %xmm4, %xmm7
        mulsd   SLOT_C13(%rsp), %xmm7
        addsd   %xmm7, %xmm6                   # M3
        movsd   %xmm13, %xmm7
        mulsd   .LC_g01(%rip), %xmm7           # 0.1*d3
        addsd   %xmm7, %xmm8
        mulsd   %xmm6, %xmm7
        addsd   %xmm7, %xmm15

        # q+ = f*(num+/den+) + (1-f)*q0
        movsd   \flslot(%rsp), %xmm9           # f_C
        movsd   %xmm14, %xmm10
        divsd   %xmm5, %xmm10
        mulsd   %xmm9, %xmm10
        movsd   .LC_one(%rip), %xmm11
        subsd   %xmm9, %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm10                 # q+

        # q- = f*(num-/den-) + (1-f)*q0
        movsd   %xmm15, %xmm11
        divsd   %xmm8, %xmm11
        mulsd   %xmm9, %xmm11
        movsd   .LC_one(%rip), %xmm12
        subsd   %xmm9, %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11                 # q-

        # if (q+ - q0)*(q0 - q-) <= 0 both equal q0
        movsd   %xmm10, %xmm12
        subsd   %xmm2, %xmm12
        movsd   %xmm2, %xmm13
        subsd   %xmm11, %xmm13
        mulsd   %xmm13, %xmm12
        xorpd   %xmm13, %xmm13
        ucomisd %xmm13, %xmm12
        ja      2f
        movsd   %xmm2, %xmm10
        movsd   %xmm2, %xmm11
2:
        movsd   %xmm10, (\destp)
        movsd   %xmm11, (\destm)
        addq    $8, \basep
        addq    $8, \destp
        addq    $8, \destm
        addl    $1, %r11d
        cmpl    $7, %r11d
        jl      .Lrc\@
        .endm

# ---------------------------------------------------------------------------
#  physical part:  U and F from a (clampoed) state, and the sound speed
# ---------------------------------------------------------------------------
        .macro  PHYS_SIDE sbase, ubase, fbase, creg
        movsd   \sbase+0(%rsp), %xmm0          # rho
        movsd   \sbase+8(%rsp), %xmm1          # u
        movsd   \sbase+16(%rsp), %xmm2         # v
        movsd   \sbase+24(%rsp), %xmm3         # w
        movsd   \sbase+32(%rsp), %xmm4         # p
        movsd   \sbase+40(%rsp), %xmm5         # gamma
        movsd   \sbase+48(%rsp), %xmm6         # eps
        movsd   %xmm5, %xmm7
        mulsd   %xmm4, %xmm7
        divsd   %xmm0, %xmm7
        sqrtsd  %xmm7, %xmm7
        movsd   %xmm7, \creg                   # c
        movsd   %xmm1, %xmm7
        mulsd   %xmm7, %xmm7
        movsd   %xmm2, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7
        movsd   %xmm3, %xmm8
        mulsd   %xmm8, %xmm8
        addsd   %xmm8, %xmm7                   # |u|^2
        movsd   .LC_half(%rip), %xmm8
        mulsd   %xmm0, %xmm8
        mulsd   %xmm7, %xmm8
        addsd   %xmm6, %xmm8                   # E
        # U = (rho, rho*u, rho*v, rho*w, E)
        movsd   %xmm0, \ubase+0(%rsp)
        movsd   %xmm0, %xmm7
        mulsd   %xmm1, %xmm7                   # rho*u
        movsd   %xmm7, \ubase+8(%rsp)
        movsd   %xmm0, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \ubase+16(%rsp)
        movsd   %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \ubase+24(%rsp)
        movsd   %xmm8, \ubase+32(%rsp)
        # F = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
        movsd   %xmm7, \fbase+0(%rsp)
        movsd   %xmm7, %xmm9
        mulsd   %xmm1, %xmm9
        addsd   %xmm4, %xmm9
        movsd   %xmm9, \fbase+8(%rsp)
        movsd   %xmm7, %xmm9
        mulsd   %xmm2, %xmm9
        movsd   %xmm9, \fbase+16(%rsp)
        movsd   %xmm7, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, \fbase+24(%rsp)
        movsd   %xmm8, %xmm9
        addsd   %xmm4, %xmm9
        mulsd   %xmm1, %xmm9
        movsd   %xmm9, \fbase+32(%rsp)
        .endm

# ===========================================================================
        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function
spark_faceflux:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1032, %rsp

        movq    %rdi, SLOT_N(%rsp)
        movq    %rsi, SLOT_Q(%rsp)
        movq    %rdx, SLOT_SH(%rsp)
        movq    %rcx, SLOT_HY(%rsp)
        movsd   %xmm0, SLOT_TINY(%rsp)
        movsd   %xmm1, SLOT_SD(%rsp)
        movsd   %xmm2, SLOT_SP(%rsp)
        movsd   %xmm3, SLOT_CV(%rsp)

        # ---- constants (rounded exactly like C constant folding) ----
        movsd   .LC_thirteen(%rip), %xmm0
        divsd   .LC_twelve(%rip), %xmm0
        movsd   %xmm0, SLOT_C1312(%rsp)
        movsd   .LC_one(%rip), %xmm0
        divsd   .LC_three(%rip), %xmm0
        movsd   %xmm0, SLOT_C13(%rsp)
        movsd   .LC_seven(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C76(%rsp)
        movsd   .LC_eleven(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C116(%rsp)
        movsd   .LC_five(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C56(%rsp)
        movsd   .LC_one(%rip), %xmm0
        divsd   .LC_six(%rip), %xmm0
        movsd   %xmm0, SLOT_C16(%rsp)
        movsd   .LC_085(%rip), %xmm0
        subsd   .LC_075(%rip), %xmm0
        movsd   %xmm0, SLOT_CBDEN(%rsp)

        movq    SLOT_Q(%rsp), %r12
        movq    SLOT_SH(%rsp), %r13
        movq    %r8, %r14
        movq    SLOT_N(%rsp), %rbx
        xorq    %r15, %r15

# ----------------------------- face loop ----------------------------------
.Lface:
        cmpq    %rbx, %r15
        jg      .Ldone

        leaq    4(%r15), %rax
        imulq   $56, %rax
        addq    %r12, %rbp                     # %rbp -> cell f

        # ---- flattening ----
        FT_J    -112, SLOT_FT0
        FT_J    -56,  SLOT_FT1
        FT_J    0,    SLOT_FT2
        FT_J    56,   SLOT_FT3
        movsd   SLOT_FT0(%rsp), %xmm0
        minsd   SLOT_FT1(%rsp), %xmm0
        minsd   SLOT_FT2(%rsp), %xmm0
        movsd   %xmm0, SLOT_FA(%rsp)           # f_{f-1}
        movsd   SLOT_FT1(%rsp), %xmm1
        minsd   SLOT_FT2(%rsp), %xmm1
        minsd   SLOT_FT3(%rsp), %xmm1
        movsd   %xmm1, SLOT_FB(%rsp)           # f_f

        # ---- reconstruction: cell A = f-1 gives q+ ----
        leaq    -56(%rbp), %rsi
        leaq    SLOT_L(%rsp), %rdx
        leaq    SLOT_S(%rsp), %rdi
        RECON_CELL %rsi, %rdx, %rdi, SLOT_FA

        # ---- reconstruction: cell B = f gives q- ----
        leaq    0(%rbp), %rcx
        leaq    SLOT_S(%rsp), %r8
        leaq    SLOT_R(%rsp), %r9
        RECON_CELL %rcx, %r8, %r9, SLOT_FB

        # ---- face states with floors ----
        movsd   SLOT_L+0(%rsp), %xmm0
        maxsd   SLOT_SD(%rsp), %xmm0
        movsd   %xmm0, SLOT_L+0(%rsp)
        movsd   SLOT_L+32(%rsp), %xmm1
        maxsd   SLOT_SP(%rsp), %xmm1
        movsd   %xmm1, SLOT_L+32(%rsp)
        movsd   SLOT_R+0(%rsp), %xmm2
        maxsd   SLOT_SD(%rsp), %xmm2
        movsd   %xmm2, SLOT_R+0(%rsp)
        movsd   SLOT_R+32(%rsp), %xmm3
        maxsd   SLOT_SP(%rsp), %xmm3
        movsd   %xmm3, SLOT_R+32(%rsp)

        # ---- degenerate state ? ----
        movsd   SLOT_TINY(%rsp), %xmm4
        ucomisd %xmm4, %xmm0
        jb      .Lzero
        ucomisd %xmm4, %xmm1
        jb      .Lzero
        ucomisd %xmm4, %xmm2
        jb      .Lzero
        ucomisd %xmm4, %xmm3
        jb      .Lzero

        # ---- Riemann solver ----
        PHYS_SIDE SLOT_L, SLOT_ULL, SLOT_UFL, %xmm10
        PHYS_SIDE SLOT_R, SLOT_URR, SLOT_UFR, %xmm11

        # S_L, S_R
        movsd   SLOT_L+8(%rsp), %xmm0
        subsd   %xmm10, %xmm0
        movsd   SLOT_R+8(%rsp), %xmm1
        subsd   %xmm11, %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SLOT_SL(%rsp)
        movsd   SLOT_L+8(%rsp), %xmm0
        addsd   %xmm10, %xmm0
        movsd   SLOT_R+8(%rsp), %xmm1
        addsd   %xmm11, %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SLOT_SR(%rsp)

        # N_L = S_L - u_L ,  N_R = S_R - u_R
        movsd   SLOT_SL(%rsp), %xmm0
        subsd   SLOT_L+8(%rsp), %xmm0
        movsd   %xmm0, SLOT_NL(%rsp)
        movsd   SLOT_SR(%rsp), %xmm0
        subsd   SLOT_R+8(%rsp), %xmm0
        movsd   %xmm0, SLOT_NR(%rsp)

        # q*
        movsd   SLOT_R+0(%rsp), %xmm1
        mulsd   SLOT_R+8(%rsp), %xmm1
        mulsd   SLOT_NR(%rsp), %xmm1
        movsd   SLOT_L+0(%rsp), %xmm2
        mulsd   SLOT_L+8(%rsp), %xmm2
        mulsd   SLOT_NL(%rsp), %xmm2
        subsd   %xmm2, %xmm1
        addsd   SLOT_L+32(%rsp), %xmm1
        subsd   SLOT_R+32(%rsp), %xmm1
        movsd   SLOT_R+0(%rsp), %xmm3
        mulsd   SLOT_NR(%rsp), %xmm3
        movsd   SLOT_L+0(%rsp), %xmm4
        mulsd   SLOT_NL(%rsp), %xmm4
        subsd   %xmm4, %xmm3
        divsd   %xmm3, %xmm1
        movsd   %xmm1, SLOT_QS(%rsp)

        # p* = rho_L N_L (q* - u_L) + p_L
        movsd   SLOT_L+0(%rsp), %xmm0
        mulsd   SLOT_NL(%rsp), %xmm0
        movsd   SLOT_QS(%rsp), %xmm1
        subsd   SLOT_L+8(%rsp), %xmm1
        mulsd   %xmm1, %xmm0
        addsd   SLOT_L+32(%rsp), %xmm0
        movsd   %xmm0, SLOT_PS(%rsp)

        # D_L = S_L - q* , D_R = S_R - q*
        movsd   SLOT_SL(%rsp), %xmm0
        subsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_DL(%rsp)
        movsd   SLOT_SR(%rsp), %xmm0
        subsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_DR(%rsp)

        # U*_L
        movsd   SLOT_L+0(%rsp), %xmm0
        mulsd   SLOT_NL(%rsp), %xmm0
        divsd   SLOT_DL(%rsp), %xmm0
        movsd   %xmm0, SLOT_USL+0(%rsp)
        mulsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_USL+8(%rsp)
        movsd   SLOT_L+0(%rsp), %xmm1
        mulsd   SLOT_L+16(%rsp), %xmm1
        mulsd   SLOT_NL(%rsp), %xmm1
        divsd   SLOT_DL(%rsp), %xmm1
        movsd   %xmm1, SLOT_USL+16(%rsp)
        movsd   SLOT_L+0(%rsp), %xmm1
        mulsd   SLOT_L+24(%rsp), %xmm1
        mulsd   SLOT_NL(%rsp), %xmm1
        divsd   SLOT_DL(%rsp), %xmm1
        movsd   %xmm1, SLOT_USL+24(%rsp)
        movsd   SLOT_ULL+32(%rsp), %xmm2
        mulsd   SLOT_NL(%rsp), %xmm2
        movsd   SLOT_PS(%rsp), %xmm3
        mulsd   SLOT_QS(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   SLOT_L+32(%rsp), %xmm3
        mulsd   SLOT_L+8(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        divsd   SLOT_DL(%rsp), %xmm2
        movsd   %xmm2, SLOT_USL+32(%rsp)

        # U*_R
        movsd   SLOT_R+0(%rsp), %xmm0
        mulsd   SLOT_NR(%rsp), %xmm0
        divsd   SLOT_DR(%rsp), %xmm0
        movsd   %xmm0, SLOT_USR+0(%rsp)
        mulsd   SLOT_QS(%rsp), %xmm0
        movsd   %xmm0, SLOT_USR+8(%rsp)
        movsd   SLOT_R+0(%rsp), %xmm1
        mulsd   SLOT_R+16(%rsp), %xmm1
        mulsd   SLOT_NR(%rsp), %xmm1
        divsd   SLOT_DR(%rsp), %xmm1
        movsd   %xmm1, SLOT_USR+16(%rsp)
        movsd   SLOT_R+0(%rsp), %xmm1
        mulsd   SLOT_R+24(%rsp), %xmm1
        mulsd   SLOT_NR(%rsp), %xmm1
        divsd   SLOT_DR(%rsp), %xmm1
        movsd   %xmm1, SLOT_USR+24(%rsp)
        movsd   SLOT_URR+32(%rsp), %xmm2
        mulsd   SLOT_NR(%rsp), %xmm2
        movsd   SLOT_PS(%rsp), %xmm3
        mulsd   SLOT_QS(%rsp), %xmm3
        addsd   %xmm3, %xmm2
        movsd   SLOT_R+32(%rsp), %xmm3
        mulsd   SLOT_R+8(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        divsd   SLOT_DR(%rsp), %xmm2
        movsd   %xmm2, SLOT_USR+32(%rsp)

        # ---- flux selection ----
        cmpq    $0, SLOT_HY(%rsp)
        je      .Lstandard
        movq    (%r13,%r15,8), %rax            # shock[f]    (cell f-1)
        orq     8(%r13,%r15,8), %rax           # shock[f+1]  (cell f)
        je      .Lstandard

        # hybrid + shock : Rusanov/HLL
        movsd   SLOT_SL(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        ja      .Lres_FLL                      # S_L > 0  -> F_L
        movsd   SLOT_SR(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jb      .Lres_FRR                      # S_L<=0, S_R<0 -> F_R
        jmp     .Lres_HLL

.Lstandard:
        movsd   SLOT_SL(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jae     .Lres_FLL                      # S_L >= 0
        movsd   SLOT_QS(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jae     .Lres_USL                      # q* >= 0
        movsd   SLOT_SR(%rsp), %xmm0
        ucomisd .LC_zero(%rip), %xmm0
        jae     .Lres_USR                      # S_R >= 0
        jmp     .Lres_FRR

        # ---- RES = F_L ----
.Lres_FLL:
        xorl    %eax, %eax
.Lres_FLL_lp:
        movsd   SLOT_UFL(%rsp,%rax,8), %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lres_FLL_lp
        jmp     .Lvisc

        # ---- RES = F_R ----
.Lres_FRR:
        xorl    %eax, %eax
.Lres_FRR_lp:
        movsd   SLOT_UFR(%rsp,%rax,8), %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lres_FRR_lp
        jmp     .Lvisc

        # ---- RES = F_L + S_L (U*_L - U_L) ----
.Lres_USL:
        xorl    %eax, %eax
.Lres_USL_lp:
        movsd   SLOT_USL(%rsp,%rax,8), %xmm0
        subsd   SLOT_ULL(%rsp,%rax,8), %xmm0
        mulsd   SLOT_SL(%rsp), %xmm0
        addsd   SLOT_UFL(%rsp,%rax,8), %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lres_USL_lp
        jmp     .Lvisc

        # ---- RES = F_R + S_R (U*_R - U_R) ----
.Lres_USR:
        xorl    %eax, %eax
.Lres_USR_lp:
        movsd   SLOT_USR(%rsp,%rax,8), %xmm0
        subsd   SLOT_URR(%rsp,%rax,8), %xmm0
        mulsd   SLOT_SR(%rsp), %xmm0
        addsd   SLOT_UFR(%rsp,%rax,8), %xmm0
        movsd   %xmm0, SLOT_RES(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lres_USR_lp
        jmp     .Lvisc

        # ---- RES = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L))/(S_R - S_L) ----
.Lres_HLL:
        movsd   SLOT_SR(%rsp), %xmm0
        subsd   SLOT_SL(%rsp), %xmm0
        movsd   SLOT_SR(%rsp), %xmm1
        mulsd   SLOT_SL(%rsp), %xmm1
        xorl    %eax, %eax
.Lres_HLL_lp:
        movsd   SLOT_UFL(%rsp,%rax,8), %xmm2
        mulsd   SLOT_SR(%rsp), %xmm2
        movsd   SLOT_UFR(%rsp,%rax,8), %xmm3
        mulsd   SLOT_SL(%rsp), %xmm3
        subsd   %xmm3, %xmm2
        movsd   SLOT_URR(%rsp,%rax,8), %xmm3
        subsd   SLOT_ULL(%rsp,%rax,8), %xmm3
        mulsd   %xmm1, %xmm3
        addsd   %xmm3, %xmm2
        divsd   %xmm0, %xmm2
        movsd   %xmm2, SLOT_RES(%rsp,%rax,8)
        incq    %rax
        cmpq    $5, %rax
        jl      .Lres_HLL_lp
        jmp     .Lvisc

        # ---- degenerate face: zero Riemann flux ----
.Lzero:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, SLOT_RES+0(%rsp)
        movsd   %xmm0, SLOT_RES+8(%rsp)
        movsd   %xmm0, SLOT_RES+16(%rsp)
        movsd   %xmm0, SLOT_RES+24(%rsp)
        movsd   %xmm0, SLOT_RES+32(%rsp)

        # ---- artificial viscosity from the raw cells ----
.Lvisc:
        movsd   -48(%rbp), %xmm0               # u_A
        subsd   8(%rbp), %xmm0                 # u_A - u_B
        maxsd   .LC_zero(%rip), %xmm0
        mulsd   SLOT_CV(%rsp), %xmm0           # nu

        # mass
        movsd   -56(%rbp), %xmm1
        subsd   0(%rbp), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, SLOT_RES+0(%rsp)
        # x-momentum
        movsd   -56(%rbp), %xmm1
        mulsd   -48(%rbp), %xmm1
        movsd   0(%rbp), %xmm2
        mulsd   8(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, SLOT_RES+8(%rsp)
        # y-momentum
        movsd   -56(%rbp), %xmm1
        mulsd   -40(%rbp), %xmm1
        movsd   0(%rbp), %xmm2
        mulsd   16(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, SLOT_RES+16(%rsp)
        # z-momentum
        movsd   -56(%rbp), %xmm1
        mulsd   -32(%rbp), %xmm1
        movsd   0(%rbp), %xmm2
        mulsd   24(%rbp), %xmm2
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        addsd   %xmm1, SLOT_RES+24(%rsp)
        # energy: E^A - E^B
        movsd   -48(%rbp), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%rbp), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -56(%rbp), %xmm2
        mulsd   .LC_half(%rip), %xmm2
        mulsd   %xmm1, %xmm2
        addsd   -8(%rbp), %xmm2                # E^v_A
        movsd   8(%rbp), %xmm3
        mulsd   %xmm3, %xmm3
        movsd   16(%rbp), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   24(%rbp), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm3
        movsd   0(%rbp), %xmm4
        mulsd   .LC_half(%rip), %xmm4
        mulsd   %xmm3, %xmm4
        addsd   48(%rbp), %xmm4                # E^v_B
        subsd   %xmm4, %xmm2
        mulsd   %xmm0, %xmm2
        addsd   %xmm2, SLOT_RES+32(%rsp)

        # ---- store ----
        imulq   $40, %r15, %rax
        addq    %r14, %rax
        movsd   SLOT_RES+0(%rsp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   SLOT_RES+8(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   SLOT_RES+16(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   SLOT_RES+24(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   SLOT_RES+32(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)

        incq    %r15
        jmp     .Lface

.Ldone:
        addq    $1032, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   spark_faceflux, .-spark_faceflux

# ===========================================================================
        .section .rodata
        .balign 16
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_six:        .double 6.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_twelve:     .double 12.0
.LC_thirteen:   .double 13.0
.LC_085:        .double 0.85
.LC_075:        .double 0.75
.LC_eta:        .double 1e-99
.LC_eps36:      .double 1e-36
.LC_g01:        .double 0.1
.LC_g03:        .double 0.3
.LC_g06:        .double 0.6

        .section .note.GNU-stack,"",@progbits
