# ---------------------------------------------------------------------------
#  void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
#  HLLC Riemann solver with HLLE switch.
#  x86-64 (System V AMD64 ABI), GNU assembler, AT&T syntax, SSE2.
#
#  Arguments:  rdi = n, rsi = qm, rdx = qp, rcx = shock,
#              r8 = hybrid, xmm0 = tiny, r9 = flux
#
#  Per face f = 0..n (n+1 iterations):
#      left  state  = qp[7*f   + v]   (state pointer r10)
#      right state  = qm[7*(f+1) + v] (state pointer r11)
#      shock flags  = shock[f], shock[f+1]   (pointer rax)
#      output       = flux[5*f + v]          (pointer r9)
# ---------------------------------------------------------------------------

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

# ---------------------------------------------------------------------------
# scratch frame: 320 bytes at %rsp
#    0  S_L           8  S_R          16  q*           24  p*
#   32  U_L[5]       72  F_L[5]      112  U_R[5]      152  F_R[5]
#  192  U*_L[5]     232  U*_R[5]     272  N_L         280  N_R
#  288  tiny        296  0.5         304  0.0
# ---------------------------------------------------------------------------
    .equ SL_OFF,    0
    .equ SR_OFF,    8
    .equ QS_OFF,   16
    .equ PS_OFF,   24
    .equ UL_OFF,   32
    .equ FL_OFF,   72
    .equ UR_OFF,  112
    .equ FR_OFF,  152
    .equ USL_OFF, 192
    .equ USR_OFF, 232
    .equ NL_OFF,  272
    .equ NR_OFF,  280
    .equ TINY_OFF,288
    .equ HALF_OFF,296
    .equ ZERO_OFF,304

# ---------------------------------------------------------------------------
# CALC_UF p, uoff, foff
#   From the 7-double state at 0(p) build the conserved vector U[5] at
#   uoff(%rsp) and the flux F[5] at foff(%rsp).
# ---------------------------------------------------------------------------
.macro CALC_UF p, uoff, foff
    movsd   0(\p),  %xmm8               # rho
    movsd   8(\p),  %xmm9               # u
    movsd   16(\p), %xmm10              # v
    movsd   24(\p), %xmm11              # w
    movsd   32(\p), %xmm12              # p
    movsd   48(\p), %xmm13              # eps
    # |u|^2 = u*u + v*v + w*w
    movapd  %xmm9, %xmm0
    mulsd   %xmm0, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    # E = 0.5*rho*|u|^2 + eps
    mulsd   %xmm8, %xmm0
    mulsd   HALF_OFF(%rsp), %xmm0
    addsd   %xmm13, %xmm0
    movsd   %xmm0, \uoff+32(%rsp)
    # U[0] = rho
    movsd   %xmm8, \uoff(%rsp)
    # rho*u  -> U[1] and F[0]
    movapd  %xmm8, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, \uoff+8(%rsp)
    movsd   %xmm14, \foff(%rsp)
    # U[2] = rho*v, U[3] = rho*w
    movapd  %xmm8, %xmm15
    mulsd   %xmm10, %xmm15
    movsd   %xmm15, \uoff+16(%rsp)
    movapd  %xmm8, %xmm13
    mulsd   %xmm11, %xmm13
    movsd   %xmm13, \uoff+24(%rsp)
    # F[1] = rho*u*u + p
    movapd  %xmm14, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm0, \foff+8(%rsp)
    # F[2] = rho*u*v
    movapd  %xmm14, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, \foff+16(%rsp)
    # F[3] = rho*u*w
    movapd  %xmm14, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm0, \foff+24(%rsp)
    # F[4] = (E+p)*u
    movsd   \uoff+32(%rsp), %xmm0
    addsd   %xmm12, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, \foff+32(%rsp)
.endm

# ---------------------------------------------------------------------------
# USTAR p, soff, noff, uoff, usoff
#   Build the starred conserved vector U*[5] at usoff(%rsp).
#   S is at soff(%rsp), N = S - u at noff(%rsp),
#   the unstarred U (for E) at uoff(%rsp), the state at 0(p).
# ---------------------------------------------------------------------------
.macro USTAR p, soff, noff, uoff, usoff
    movsd   \soff(%rsp), %xmm0          # S
    movsd   QS_OFF(%rsp), %xmm1         # q*
    subsd   %xmm1, %xmm0                # D = S - q*
    movsd   0(\p), %xmm2                # rho
    mulsd   \noff(%rsp), %xmm2          # rho*N
    divsd   %xmm0, %xmm2                # A = rho*N/D
    movsd   %xmm2, \usoff(%rsp)         # U*[0]
    movapd  %xmm2, %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, \usoff+8(%rsp)       # U*[1] = A*q*
    movapd  %xmm2, %xmm3
    mulsd   16(\p), %xmm3
    movsd   %xmm3, \usoff+16(%rsp)      # U*[2] = A*v
    movapd  %xmm2, %xmm3
    mulsd   24(\p), %xmm3
    movsd   %xmm3, \usoff+24(%rsp)      # U*[3] = A*w
    # U*[4] = (E*N + p*q* - p*u)/D
    movsd   \uoff+32(%rsp), %xmm3       # E
    mulsd   \noff(%rsp), %xmm3          # E*N
    movsd   PS_OFF(%rsp), %xmm4         # p*
    mulsd   %xmm1, %xmm4                # p*q*
    addsd   %xmm4, %xmm3
    movsd   32(\p), %xmm4               # p
    mulsd   8(\p), %xmm4                # p*u
    subsd   %xmm4, %xmm3
    divsd   %xmm0, %xmm3
    movsd   %xmm3, \usoff+32(%rsp)
.endm

# ===========================================================================
spark_riemann:
    subq    $320, %rsp
    movsd   %xmm0, TINY_OFF(%rsp)
    movabsq $0x3FE0000000000000, %rax       # 0.5
    movq    %rax, HALF_OFF(%rsp)
    pxor    %xmm1, %xmm1
    movsd   %xmm1, ZERO_OFF(%rsp)

    movq    %rdx, %r10                      # r10 = qp + 56*f
    leaq    56(%rsi), %r11                  # r11 = qm + 56*(f+1)
    movq    %rcx, %rax                      # rax = shock + f
    leaq    1(%rdi), %rdi                   # faces = n+1

# ---------------------------------------------------------------------------
.Lface:
    # ---- (0 < rho < tiny) or (0 < p < tiny) on either side -> zero flux ----
    xorl    %esi, %esi

    movsd   0(%r10), %xmm0                  # rho_L
    ucomisd ZERO_OFF(%rsp), %xmm0
    seta    %cl
    ucomisd TINY_OFF(%rsp), %xmm0
    setb    %dl
    andb    %cl, %dl
    orb     %dl, %sil

    movsd   32(%r10), %xmm0                 # p_L
    ucomisd ZERO_OFF(%rsp), %xmm0
    seta    %cl
    ucomisd TINY_OFF(%rsp), %xmm0
    setb    %dl
    andb    %cl, %dl
    orb     %dl, %sil

    movsd   0(%r11), %xmm0                  # rho_R
    ucomisd ZERO_OFF(%rsp), %xmm0
    seta    %cl
    ucomisd TINY_OFF(%rsp), %xmm0
    setb    %dl
    andb    %cl, %dl
    orb     %dl, %sil

    movsd   32(%r11), %xmm0                 # p_R
    ucomisd ZERO_OFF(%rsp), %xmm0
    seta    %cl
    ucomisd TINY_OFF(%rsp), %xmm0
    setb    %dl
    andb    %cl, %dl
    orb     %dl, %sil

    testb   %sil, %sil
    jnz     .LzeroFlux

    # ---- sound speeds ----
    movsd   40(%r10), %xmm0                 # gamma_L
    mulsd   32(%r10), %xmm0                 # gamma_L * p_L
    divsd   0(%r10), %xmm0
    sqrtsd  %xmm0, %xmm0                    # c_L
    movapd  %xmm0, %xmm2

    movsd   40(%r11), %xmm1                 # gamma_R
    mulsd   32(%r11), %xmm1
    divsd   0(%r11), %xmm1
    sqrtsd  %xmm1, %xmm1                    # c_R

    # ---- wave speeds ----
    movsd   8(%r10), %xmm3                  # u_L
    movsd   8(%r11), %xmm4                  # u_R
    movapd  %xmm3, %xmm5
    subsd   %xmm2, %xmm5                    # u_L - c_L
    movapd  %xmm4, %xmm6
    subsd   %xmm1, %xmm6                    # u_R - c_R
    minsd   %xmm6, %xmm5
    movsd   %xmm5, SL_OFF(%rsp)             # S_L = min(...)
    addsd   %xmm2, %xmm3                    # u_L + c_L
    addsd   %xmm1, %xmm4                    # u_R + c_R
    maxsd   %xmm4, %xmm3
    movsd   %xmm3, SR_OFF(%rsp)             # S_R = max(...)

    # ---- U and F for both sides ----
    CALC_UF %r10, UL_OFF, FL_OFF
    CALC_UF %r11, UR_OFF, FR_OFF

    # ---- N_L = S_L - u_L , N_R = S_R - u_R ----
    movsd   SL_OFF(%rsp), %xmm0
    movsd   8(%r10), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, NL_OFF(%rsp)

    movsd   SR_OFF(%rsp), %xmm2
    movsd   8(%r11), %xmm3
    subsd   %xmm3, %xmm2
    movsd   %xmm2, NR_OFF(%rsp)

    # ---- q* ----
    movsd   0(%r11), %xmm4
    mulsd   %xmm3, %xmm4                    # rho_R*u_R
    mulsd   %xmm2, %xmm4                    #   *N_R
    movsd   0(%r10), %xmm5
    mulsd   %xmm1, %xmm5                    # rho_L*u_L
    mulsd   %xmm0, %xmm5                    #   *N_L
    subsd   %xmm5, %xmm4                    # rho_R*u_R*N_R - rho_L*u_L*N_L
    addsd   32(%r10), %xmm4                 # + p_L
    subsd   32(%r11), %xmm4                 # - p_R   -> numerator

    movsd   0(%r11), %xmm5
    mulsd   %xmm2, %xmm5                    # rho_R*N_R
    movsd   0(%r10), %xmm6
    mulsd   %xmm0, %xmm6                    # rho_L*N_L
    subsd   %xmm6, %xmm5                    # denominator

    divsd   %xmm5, %xmm4
    movsd   %xmm4, QS_OFF(%rsp)             # q*

    # ---- p* = rho_L*N_L*(q* - u_L) + p_L ----
    movsd   0(%r10), %xmm0
    mulsd   NL_OFF(%rsp), %xmm0             # rho_L*N_L
    movsd   QS_OFF(%rsp), %xmm1
    subsd   8(%r10), %xmm1                  # q* - u_L
    mulsd   %xmm1, %xmm0
    addsd   32(%r10), %xmm0                 # + p_L
    movsd   %xmm0, PS_OFF(%rsp)

    # ---- choose HLLE or HLLC ----
    testq   %r8, %r8
    jz      .Lhllc
    movq    (%rax), %rcx                    # shock[f]
    orq     8(%rax), %rcx                   # shock[f] | shock[f+1]
    jnz     .Lhlle

# ---------------------------------------------------------------------------
#  HLLC
# ---------------------------------------------------------------------------
.Lhllc:
    movsd   SL_OFF(%rsp), %xmm0
    ucomisd ZERO_OFF(%rsp), %xmm0
    jae     .LstoreFL                       # S_L >= 0
    movsd   QS_OFF(%rsp), %xmm0
    ucomisd ZERO_OFF(%rsp), %xmm0
    jae     .LhllcLstar                     # q* >= 0
    movsd   SR_OFF(%rsp), %xmm0
    ucomisd ZERO_OFF(%rsp), %xmm0
    jae     .LhllcRstar                     # S_R >= 0
    jmp     .LstoreFR                       # otherwise

.LhllcLstar:
    USTAR   %r10, SL_OFF, NL_OFF, UL_OFF, USL_OFF
    movsd   SL_OFF(%rsp), %xmm7
    movsd   USL_OFF(%rsp), %xmm0
    subsd   UL_OFF(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FL_OFF(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   USL_OFF+8(%rsp), %xmm0
    subsd   UL_OFF+8(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FL_OFF+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   USL_OFF+16(%rsp), %xmm0
    subsd   UL_OFF+16(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FL_OFF+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   USL_OFF+24(%rsp), %xmm0
    subsd   UL_OFF+24(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FL_OFF+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   USL_OFF+32(%rsp), %xmm0
    subsd   UL_OFF+32(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FL_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .LnextFace

.LhllcRstar:
    USTAR   %r11, SR_OFF, NR_OFF, UR_OFF, USR_OFF
    movsd   SR_OFF(%rsp), %xmm7
    movsd   USR_OFF(%rsp), %xmm0
    subsd   UR_OFF(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FR_OFF(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   USR_OFF+8(%rsp), %xmm0
    subsd   UR_OFF+8(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FR_OFF+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   USR_OFF+16(%rsp), %xmm0
    subsd   UR_OFF+16(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FR_OFF+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   USR_OFF+24(%rsp), %xmm0
    subsd   UR_OFF+24(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FR_OFF+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   USR_OFF+32(%rsp), %xmm0
    subsd   UR_OFF+32(%rsp), %xmm0
    mulsd   %xmm7, %xmm0
    addsd   FR_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .LnextFace

# ---------------------------------------------------------------------------
#  HLLE
# ---------------------------------------------------------------------------
.Lhlle:
    movsd   SL_OFF(%rsp), %xmm0
    ucomisd ZERO_OFF(%rsp), %xmm0
    ja      .LstoreFL                       # S_L > 0
    movsd   SR_OFF(%rsp), %xmm0
    ucomisd ZERO_OFF(%rsp), %xmm0
    jb      .LstoreFR                       # S_R < 0

    # (S_R*F_L - S_L*F_R + S_R*S_L*(U_R - U_L)) / (S_R - S_L)
    movsd   SL_OFF(%rsp), %xmm0             # S_L
    movsd   SR_OFF(%rsp), %xmm1             # S_R
    movapd  %xmm1, %xmm2
    subsd   %xmm0, %xmm2                    # S_R - S_L
    movapd  %xmm1, %xmm3
    mulsd   %xmm0, %xmm3                    # S_R*S_L

    movsd   FL_OFF(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   FR_OFF(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    movsd   UR_OFF(%rsp), %xmm5
    subsd   UL_OFF(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 0(%r9)

    movsd   FL_OFF+8(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   FR_OFF+8(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    movsd   UR_OFF+8(%rsp), %xmm5
    subsd   UL_OFF+8(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 8(%r9)

    movsd   FL_OFF+16(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   FR_OFF+16(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    movsd   UR_OFF+16(%rsp), %xmm5
    subsd   UL_OFF+16(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 16(%r9)

    movsd   FL_OFF+24(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   FR_OFF+24(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    movsd   UR_OFF+24(%rsp), %xmm5
    subsd   UL_OFF+24(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 24(%r9)

    movsd   FL_OFF+32(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   FR_OFF+32(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    movsd   UR_OFF+32(%rsp), %xmm5
    subsd   UL_OFF+32(%rsp), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 32(%r9)
    jmp     .LnextFace

# ---------------------------------------------------------------------------
#  plain F_L / F_R / zero stores
# ---------------------------------------------------------------------------
.LstoreFL:
    movsd   FL_OFF(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   FL_OFF+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   FL_OFF+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   FL_OFF+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   FL_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .LnextFace

.LstoreFR:
    movsd   FR_OFF(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   FR_OFF+8(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   FR_OFF+16(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   FR_OFF+24(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   FR_OFF+32(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .LnextFace

.LzeroFlux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

# ---------------------------------------------------------------------------
.LnextFace:
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rax
    addq    $40, %r9
    decq    %rdi
    jnz     .Lface

    addq    $320, %rsp
    ret

    .size   spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
