# ---------------------------------------------------------------------------
# spark_faceflux : WENO5 + HLLC face fluxes for a compressible-flow solver.
# GNU assembler, AT&T syntax, x86-64 System V.  Uses SSE2 (+ a few AVX ops).
# No external calls; all sizes are runtime arguments.
# ---------------------------------------------------------------------------
    .section .rodata
    .align 16
ABSMASK:    .quad 0x7fffffffffffffff        # absolute-value mask (16B)
            .quad 0x7fffffffffffffff
ETA:        .double 1e-99                   # flattening eta
KH05:       .double 0.5
KONE:       .double 1.0
K085:       .double 0.85
K075:       .double 0.75
K13:        .double 0.3333333333333333      # 1/3
K14:        .double 0.25                    # 1/4
K16:        .double 0.16666666666666666     # 1/6
K36:        .double 1e-36
K3:         .double 3.0
K4:         .double 4.0
K56:        .double 0.8333333333333334      # 5/6
K01:        .double 0.1
K03:        .double 0.3
K06:        .double 0.6
K76:        .double 1.1666666666666667      # 7/6
K116:       .double 1.8333333333333333      # 11/6
K1312:      .double 1.0833333333333333      # 13/12

    .text
    .globl spark_faceflux
    .type  spark_faceflux,@function

# ---------------------------------------------------------------------------
# rsp frame offsets (workspace)
# ---------------------------------------------------------------------------
    .equ O_AP,   0          # Q+ of cell A = V_L (8 dbl slots)
    .equ O_AM,   64         # Q- of cell A (scratch / later W_A: rho, rho*u, E)
    .equ O_BP,   128        # Q+ of cell B (scratch / later W_B)
    .equ O_BM,   192        # Q- of cell B = V_R
    .equ O_FL,   256        # F_L   (5 dbl)
    .equ O_FR,   320        # F_R   (5 dbl)
    .equ O_UL,   384        # U_L   (5 dbl)
    .equ O_UR,   448        # U_R   (5 dbl)
    .equ O_USL,  512        # U*_L  (5 dbl)
    .equ O_USR,  576        # U*_R  (5 dbl)
    .equ O_SL,   640
    .equ O_SR,   648
    .equ O_QS,   656        # q*
    .equ O_PS,   664        # p*
    .equ O_HYB,  672
    .equ O_TINY, 680
    .equ O_SD,   688        # smalldens
    .equ O_SP,   696        # smallpres
    .equ O_CV,   704        # cvisc
    .equ O_FCA,  712        # f_C for cell A
    .equ O_FCB,  720        # f_C for cell B
    .equ WS,     736

# ---------------------------------------------------------------------------
# FLATJ OFF : compute f~_j for j = (face-2 + OFF/56), result in %xmm8
#   %r10 : &p_{face-2}   (pressure slot of cell face-2)
#   clobbers %xmm0..xmm8, %xmm11..xmm14  (%xmm9/%xmm10 untouched)
# ---------------------------------------------------------------------------
.macro FLATJ OFF
    movsd     56+\OFF(%r10), %xmm0         # p_{j+1}
    movsd    -56+\OFF(%r10), %xmm1         # p_{j-1}
    movsd     %xmm0, %xmm2
    subsd     %xmm1, %xmm2                 # p_{j+1} - p_{j-1}
    vandpd    ABSMASK(%rip), %xmm2, %xmm2  # dp = |...|
    movsd     %xmm2, %xmm5                 # save dp for Z
    movsd    112+\OFF(%r10), %xmm3         # p_{j+2}
    movsd   -112+\OFF(%r10), %xmm4         # p_{j-2}
    subsd     %xmm4, %xmm3
    vandpd    ABSMASK(%rip), %xmm3, %xmm3
    maxsd     ETA(%rip), %xmm3             # den = max(eta, |p_{j+2}-p_{j-2}|)
    divsd     %xmm3, %xmm2                 # b_j
    movsd     K085(%rip), %xmm6
    movsd     %xmm6, %xmm7
    subsd     K075(%rip), %xmm6            # 0.85 - 0.75
    subsd     %xmm2, %xmm7                 # 0.85 - b
    divsd     %xmm6, %xmm7                 # (0.85-b)/(0.85-0.75)
    minsd     KONE(%rip), %xmm7
    xorpd     %xmm11, %xmm11
    maxsd     %xmm11, %xmm7                # a_j in [0,1]
    movsd       8+\OFF(%r10), %xmm12       # gamma_j
    movsd       \OFF(%r10),   %xmm13       # p_j
    mulsd      %xmm13, %xmm12              # gamma_j * p_j
    divsd      %xmm12, %xmm5               # Z_j
    movsd     K075(%rip), %xmm13
    subsd     %xmm5, %xmm13                # 0.75 - Z
    addsd     %xmm13, %xmm13               # /(0.75-0.25) = *2
    minsd     KONE(%rip), %xmm13
    movsd      32+\OFF(%r10), %xmm14       # u_{j+1}
    comisd   -80+\OFF(%r10), %xmm14        # u_{j+1} < u_{j-1} ?
    jb 1f
    movsd     KONE(%rip), %xmm8            # f~_j = 1
    jmp 2f
1:  maxsd     %xmm13, %xmm7                # f~_j = max(a_j, min(1, 2*(0.75-Z)))
    movsd     %xmm7, %xmm8
2:
.endm

# ---------------------------------------------------------------------------
# RECONSTR FCO, OP, OM : WENO reconstruction of both Q+ and Q- for one cell.
#   %r11 : &var0 of the cell
#   FCO  : rsp offset holding f_C for this cell
#   OP   : rsp offset of 8-slot Q+ output buffer
#   OM   : rsp offset of 8-slot Q- output buffer
#   clobbers %r9, %r10, %rcx, all %xmm
# ---------------------------------------------------------------------------
.macro RECONSTR FCO, OP, OM
    leaq      \OP(%rsp), %r9
    leaq      \OM(%rsp), %r10
    xorl      %ecx, %ecx
.Lrv\@:
    movsd   -112(%r11,%rcx,8), %xmm0       # a = q_{-2}
    movsd    -56(%r11,%rcx,8), %xmm1       # b = q_{-1}
    movsd      0(%r11,%rcx,8), %xmm2       # c = q_0
    movsd     56(%r11,%rcx,8), %xmm3       # d = q_1
    movsd    112(%r11,%rcx,8), %xmm4       # e = q_2

    # ---------------- smoothness indicators ----------------
    movsd     %xmm0, %xmm5                 # t1 = a - 2b + c
    subsd     %xmm1, %xmm5
    subsd     %xmm1, %xmm5
    addsd     %xmm2, %xmm5
    movsd     %xmm0, %xmm6                 # s1 = a - 4b + 3c
    subsd     %xmm1, %xmm6
    subsd     %xmm1, %xmm6
    subsd     %xmm1, %xmm6
    subsd     %xmm1, %xmm6
    movsd     %xmm2, %xmm7
    mulsd     K3(%rip), %xmm7
    addsd     %xmm7, %xmm6
    mulsd     %xmm5, %xmm5
    mulsd     %xmm6, %xmm6
    mulsd     K1312(%rip), %xmm5
    mulsd     K14(%rip), %xmm6
    addsd     %xmm6, %xmm5                 # beta1
    movsd     %xmm1, %xmm6                 # t2 = b - 2c + d
    subsd     %xmm2, %xmm6
    subsd     %xmm2, %xmm6
    addsd     %xmm3, %xmm6
    movsd     %xmm1, %xmm7                 # s2 = b - d
    subsd     %xmm3, %xmm7
    mulsd     %xmm6, %xmm6
    mulsd     %xmm7, %xmm7
    mulsd     K1312(%rip), %xmm6
    mulsd     K14(%rip), %xmm7
    addsd     %xmm7, %xmm6                 # beta2
    movsd     %xmm2, %xmm7                 # t3 = c - 2d + e
    subsd     %xmm3, %xmm7
    subsd     %xmm3, %xmm7
    addsd     %xmm4, %xmm7
    movsd     %xmm2, %xmm8                 # s3 = 3c - 4d + e
    mulsd     K3(%rip), %xmm8
    movsd     %xmm3, %xmm9
    mulsd     K4(%rip), %xmm9
    subsd     %xmm9, %xmm8
    addsd     %xmm4, %xmm8
    mulsd     %xmm7, %xmm7
    mulsd     %xmm8, %xmm8
    mulsd     K1312(%rip), %xmm7
    mulsd     K14(%rip), %xmm8
    addsd     %xmm8, %xmm7                 # beta3
    movsd     %xmm7, %xmm8                 # beta3 -> %xmm8
    movsd     %xmm5, %xmm9
    subsd     %xmm8, %xmm9
    vandpd    ABSMASK(%rip), %xmm9, %xmm9  # tau5 = |beta1 - beta3|
    # %xmm5=beta1 %xmm6=beta2 %xmm8=beta3 %xmm9=tau5  (c=q_0 in %xmm2)

    # ---------------- polynomial candidates ----------------
    movsd     %xmm0, %xmm7                 # P1 = a/3 - 7b/6 + 11c/6
    mulsd     K13(%rip), %xmm7
    movsd     %xmm1, %xmm10
    mulsd     K76(%rip), %xmm10
    subsd     %xmm10, %xmm7
    movsd     %xmm2, %xmm10
    mulsd     K116(%rip), %xmm10
    addsd     %xmm10, %xmm7
    movsd     %xmm1, %xmm11                # P2 = -b/6 + 5c/6 + d/3
    mulsd     K16(%rip), %xmm11
    movsd     %xmm2, %xmm10
    mulsd     K56(%rip), %xmm10
    subsd     %xmm11, %xmm10
    movsd     %xmm3, %xmm11
    mulsd     K13(%rip), %xmm11
    addsd     %xmm11, %xmm10
    movsd     %xmm10, %xmm11
    movsd     %xmm2, %xmm12                # P3 = c/3 + 5d/6 - e/6
    mulsd     K13(%rip), %xmm12
    movsd     %xmm3, %xmm10
    mulsd     K56(%rip), %xmm10
    addsd     %xmm10, %xmm12
    movsd     %xmm4, %xmm10
    mulsd     K16(%rip), %xmm10
    subsd     %xmm10, %xmm12
    movsd     %xmm0, %xmm10                # M1 = -a/6 + 5b/6 + c/3
    mulsd     K16(%rip), %xmm10
    movsd     %xmm1, %xmm13
    mulsd     K56(%rip), %xmm13
    subsd     %xmm10, %xmm13
    movsd     %xmm2, %xmm10
    mulsd     K13(%rip), %xmm10
    addsd     %xmm10, %xmm13
    movsd     %xmm13, %xmm10
    movsd     %xmm1, %xmm14                # M2 = b/3 + 5c/6 - d/6
    mulsd     K13(%rip), %xmm14
    movsd     %xmm2, %xmm13
    mulsd     K56(%rip), %xmm13
    addsd     %xmm13, %xmm14
    movsd     %xmm3, %xmm13
    mulsd     K16(%rip), %xmm13
    subsd     %xmm13, %xmm14
    movsd     %xmm2, %xmm15                # M3 = 11c/6 - 7d/6 + e/3
    mulsd     K116(%rip), %xmm15
    movsd     %xmm3, %xmm13
    mulsd     K76(%rip), %xmm13
    subsd     %xmm13, %xmm15
    movsd     %xmm4, %xmm13
    mulsd     K13(%rip), %xmm13
    addsd     %xmm13, %xmm15
    # %xmm7=P1 %xmm11=P2 %xmm12=P3 ; %xmm10=M1 %xmm14=M2 %xmm15=M3

    # ---------------- "+" side (g+ = .1,.6,.3) ----------------
    pxor      %xmm0, %xmm0                 # acc+ (weighted P sum)
    pxor      %xmm1, %xmm1                 # sx+ (alpha sum)
    movsd     %xmm5, %xmm3
    addsd     K36(%rip), %xmm3
    movsd     %xmm9, %xmm4
    divsd     %xmm3, %xmm4
    addsd     KONE(%rip), %xmm4
    movsd     %xmm4, %xmm13
    mulsd     K01(%rip), %xmm13
    addsd     %xmm13, %xmm1
    mulsd     %xmm7, %xmm13
    addsd     %xmm13, %xmm0
    movsd     %xmm6, %xmm3
    addsd     K36(%rip), %xmm3
    movsd     %xmm9, %xmm4
    divsd     %xmm3, %xmm4
    addsd     KONE(%rip), %xmm4
    movsd     %xmm4, %xmm13
    mulsd     K06(%rip), %xmm13
    addsd     %xmm13, %xmm1
    mulsd     %xmm11, %xmm13
    addsd     %xmm13, %xmm0
    movsd     %xmm8, %xmm3
    addsd     K36(%rip), %xmm3
    movsd     %xmm9, %xmm4
    divsd     %xmm3, %xmm4
    addsd     KONE(%rip), %xmm4
    movsd     %xmm4, %xmm13
    mulsd     K03(%rip), %xmm13
    addsd     %xmm13, %xmm1
    mulsd     %xmm12, %xmm13
    addsd     %xmm13, %xmm0
    divsd     %xmm1, %xmm0                 # q+ raw
    movsd     \FCO(%rsp), %xmm13
    mulsd     %xmm13, %xmm0                # f_C * raw
    movsd     %xmm13, %xmm3
    mulsd     %xmm2, %xmm3                 # f_C * q0
    addsd     %xmm2, %xmm0
    subsd     %xmm3, %xmm0                 # q+ = f*raw + (1-f)*q0
    movsd     %xmm0, (%r9,%rcx,8)

    # ---------------- "-" side (g- = .3,.6,.1) ----------------
    pxor      %xmm0, %xmm0
    pxor      %xmm1, %xmm1
    movsd     %xmm5, %xmm3
    addsd     K36(%rip), %xmm3
    movsd     %xmm9, %xmm4
    divsd     %xmm3, %xmm4
    addsd     KONE(%rip), %xmm4
    movsd     %xmm4, %xmm13
    mulsd     K03(%rip), %xmm13
    addsd     %xmm13, %xmm1
    mulsd     %xmm10, %xmm13
    addsd     %xmm13, %xmm0
    movsd     %xmm6, %xmm3
    addsd     K36(%rip), %xmm3
    movsd     %xmm9, %xmm4
    divsd     %xmm3, %xmm4
    addsd     KONE(%rip), %xmm4
    movsd     %xmm4, %xmm13
    mulsd     K06(%rip), %xmm13
    addsd     %xmm13, %xmm1
    mulsd     %xmm14, %xmm13
    addsd     %xmm13, %xmm0
    movsd     %xmm8, %xmm3
    addsd     K36(%rip), %xmm3
    movsd     %xmm9, %xmm4
    divsd     %xmm3, %xmm4
    addsd     KONE(%rip), %xmm4
    movsd     %xmm4, %xmm13
    mulsd     K01(%rip), %xmm13
    addsd     %xmm13, %xmm1
    mulsd     %xmm15, %xmm13
    addsd     %xmm13, %xmm0
    divsd     %xmm1, %xmm0                 # q- raw
    movsd     \FCO(%rsp), %xmm13
    mulsd     %xmm13, %xmm0
    movsd     %xmm13, %xmm3
    mulsd     %xmm2, %xmm3
    addsd     %xmm2, %xmm0
    subsd     %xmm3, %xmm0                 # q-
    movsd     %xmm0, (%r10,%rcx,8)

    # ---------------- limiter ----------------
    movsd     (%r9,%rcx,8), %xmm0          # q+
    movsd     %xmm2, %xmm3
    subsd     %xmm0, %xmm3                 # q0 - q+
    subsd     %xmm2, %xmm0                 # q+ - q0
    movsd     (%r10,%rcx,8), %xmm1         # q-
    movsd     %xmm2, %xmm4
    subsd     %xmm1, %xmm4                 # q0 - q-
    mulsd     %xmm4, %xmm0                 # (q+-q0)*(q0-q-)
    pxor      %xmm5, %xmm5
    comisd    %xmm5, %xmm0
    ja 3f                                  # product > 0 -> keep
    movsd     %xmm2, (%r9,%rcx,8)          # -> both = q0
    movsd     %xmm2, (%r10,%rcx,8)
3:
    incq      %rcx
    cmpq      $7, %rcx
    jl .Lrv\@
.endm

# ---------------------------------------------------------------------------
spark_faceflux:
    pushq     %rbx
    pushq     %rbp
    pushq     %r12
    pushq     %r13
    pushq     %r14
    pushq     %r15
    subq      $WS, %rsp

    movq      %rsi, %r13                   # q
    movq      %r8,  %rbx                   # flux
    movq      %rdx, %r14                   # shock
    leaq      1(%rdi), %r15                # face count = n+1
    xorl      %r12d, %r12d                 # f = 0
    movq      %rcx, O_HYB(%rsp)
    movsd     %xmm0, O_TINY(%rsp)          # tiny
    movsd     %xmm1, O_SD(%rsp)            # smalldens
    movsd     %xmm2, O_SP(%rsp)            # smallpres
    movsd     %xmm3, O_CV(%rsp)            # cvisc

.Lface:
    # %rbp = &var0 of cell A (= f-1) in q
    movq      %r12, %rax
    imulq     $56, %rax, %rax
    leaq      168(%r13,%rax,1), %rbp
    leaq      -24(%rbp), %r10              # -> &p_{f-2}

    # ---------------- flattening ----------------
    FLATJ 0
    movsd     %xmm8, %xmm9                 # min over {f-2}
    FLATJ 56
    minsd     %xmm8, %xmm9                 # min over {f-2,f-1}
    movsd     %xmm8, %xmm10                # start min for {f-1}
    FLATJ 112
    minsd     %xmm8, %xmm9                 # f_C(cell A) done
    movsd     %xmm9, O_FCA(%rsp)
    minsd     %xmm8, %xmm10                # min over {f-1,f}
    FLATJ 168
    minsd     %xmm8, %xmm10                # f_C(cell B) done
    movsd     %xmm10, O_FCB(%rsp)

    # ---------------- WENO reconstruction ----------------
    movq      %rbp, %r11                   # cell A
    RECONSTR  O_FCA, O_AP, O_AM
    leaq      56(%rbp), %r11               # cell B
    RECONSTR  O_FCB, O_BP, O_BM

    # ---------------- clamp face states ----------------
    movsd     O_AP(%rsp), %xmm0
    maxsd     O_SD(%rsp), %xmm0
    movsd     %xmm0, O_AP(%rsp)
    movsd     O_AP+32(%rsp), %xmm0
    maxsd     O_SP(%rsp), %xmm0
    movsd     %xmm0, O_AP+32(%rsp)
    movsd     O_BM(%rsp), %xmm0
    maxsd     O_SD(%rsp), %xmm0
    movsd     %xmm0, O_BM(%rsp)
    movsd     O_BM+32(%rsp), %xmm0
    maxsd     O_SP(%rsp), %xmm0
    movsd     %xmm0, O_BM+32(%rsp)

    # ---------------- degenerate state check ----------------
    movsd     O_TINY(%rsp), %xmm15
    movsd     O_AP(%rsp), %xmm0
    comisd    %xmm15, %xmm0
    jb .Lzero
    movsd     O_AP+32(%rsp), %xmm0
    comisd    %xmm15, %xmm0
    jb .Lzero
    movsd     O_BM(%rsp), %xmm0
    comisd    %xmm15, %xmm0
    jb .Lzero
    movsd     O_BM+32(%rsp), %xmm0
    comisd    %xmm15, %xmm0
    jb .Lzero

    # ---------------- conserved state & flux, left ----------------
    movsd     O_AP+8(%rsp), %xmm0          # uL
    mulsd     %xmm0, %xmm0
    movsd     O_AP+16(%rsp), %xmm1
    mulsd     %xmm1, %xmm1
    addsd     %xmm1, %xmm0
    movsd     O_AP+24(%rsp), %xmm1
    mulsd     %xmm1, %xmm1
    addsd     %xmm1, %xmm0                 # |u_L|^2
    movsd     O_AP(%rsp), %xmm2            # rhoL
    mulsd     %xmm2, %xmm0
    mulsd     KH05(%rip), %xmm0
    addsd     O_AP+48(%rsp), %xmm0         # E_L
    movsd     %xmm2, O_UL(%rsp)
    movsd     O_AP+8(%rsp), %xmm1
    mulsd     %xmm2, %xmm1
    movsd     %xmm1, O_UL+8(%rsp)          # rhoL uL
    movsd     O_AP+16(%rsp), %xmm1
    mulsd     %xmm2, %xmm1
    movsd     %xmm1, O_UL+16(%rsp)
    movsd     O_AP+24(%rsp), %xmm1
    mulsd     %xmm2, %xmm1
    movsd     %xmm1, O_UL+24(%rsp)
    movsd     %xmm0, O_UL+32(%rsp)         # E_L
    movsd     O_UL+8(%rsp), %xmm3
    movsd     %xmm3, O_FL(%rsp)            # F_L0
    movsd     O_AP+8(%rsp), %xmm4
    mulsd     %xmm4, %xmm3
    addsd     O_AP+32(%rsp), %xmm3
    movsd     %xmm3, O_FL+8(%rsp)          # F_L1
    movsd     O_UL+8(%rsp), %xmm3
    mulsd     O_AP+16(%rsp), %xmm3
    movsd     %xmm3, O_FL+16(%rsp)         # F_L2
    movsd     O_UL+8(%rsp), %xmm3
    mulsd     O_AP+24(%rsp), %xmm3
    movsd     %xmm3, O_FL+24(%rsp)         # F_L3
    movsd     O_UL+32(%rsp), %xmm3
    addsd     O_AP+32(%rsp), %xmm3
    mulsd     O_AP+8(%rsp), %xmm3
    movsd     %xmm3, O_FL+32(%rsp)         # F_L4

    # ---------------- conserved state & flux, right ----------------
    movsd     O_BM+8(%rsp), %xmm0
    mulsd     %xmm0, %xmm0
    movsd     O_BM+16(%rsp), %xmm1
    mulsd     %xmm1, %xmm1
    addsd     %xmm1, %xmm0
    movsd     O_BM+24(%rsp), %xmm1
    mulsd     %xmm1, %xmm1
    addsd     %xmm1, %xmm0
    movsd     O_BM(%rsp), %xmm2
    mulsd     %xmm2, %xmm0
    mulsd     KH05(%rip), %xmm0
    addsd     O_BM+48(%rsp), %xmm0         # E_R
    movsd     %xmm2, O_UR(%rsp)
    movsd     O_BM+8(%rsp), %xmm1
    mulsd     %xmm2, %xmm1
    movsd     %xmm1, O_UR+8(%rsp)
    movsd     O_BM+16(%rsp), %xmm1
    mulsd     %xmm2, %xmm1
    movsd     %xmm1, O_UR+16(%rsp)
    movsd     O_BM+24(%rsp), %xmm1
    mulsd     %xmm2, %xmm1
    movsd     %xmm1, O_UR+24(%rsp)
    movsd     %xmm0, O_UR+32(%rsp)
    movsd     O_UR+8(%rsp), %xmm3
    movsd     %xmm3, O_FR(%rsp)
    movsd     O_BM+8(%rsp), %xmm4
    mulsd     %xmm4, %xmm3
    addsd     O_BM+32(%rsp), %xmm3
    movsd     %xmm3, O_FR+8(%rsp)
    movsd     O_UR+8(%rsp), %xmm3
    mulsd     O_BM+16(%rsp), %xmm3
    movsd     %xmm3, O_FR+16(%rsp)
    movsd     O_UR+8(%rsp), %xmm3
    mulsd     O_BM+24(%rsp), %xmm3
    movsd     %xmm3, O_FR+24(%rsp)
    movsd     O_UR+32(%rsp), %xmm3
    addsd     O_BM+32(%rsp), %xmm3
    mulsd     O_BM+8(%rsp), %xmm3
    movsd     %xmm3, O_FR+32(%rsp)

    # ---------------- wave speeds ----------------
    movsd     O_AP+40(%rsp), %xmm0         # gammaL
    mulsd     O_AP+32(%rsp), %xmm0
    divsd     O_AP(%rsp), %xmm0            # a_L^2
    sqrtsd    %xmm0, %xmm0                 # c_L
    movsd     O_BM+40(%rsp), %xmm1
    mulsd     O_BM+32(%rsp), %xmm1
    divsd     O_BM(%rsp), %xmm1
    sqrtsd    %xmm1, %xmm1                 # c_R
    movsd     O_AP+8(%rsp), %xmm2          # uL
    movsd     %xmm2, %xmm3
    subsd     %xmm0, %xmm3                 # uL - cL
    movsd     O_BM+8(%rsp), %xmm4          # uR
    movsd     %xmm4, %xmm5
    subsd     %xmm1, %xmm5                 # uR - cR
    minsd     %xmm5, %xmm3
    movsd     %xmm3, O_SL(%rsp)            # S_L
    addsd     %xmm0, %xmm2                 # uL + cL
    addsd     %xmm1, %xmm4                 # uR + cR
    maxsd     %xmm4, %xmm2
    movsd     %xmm2, O_SR(%rsp)            # S_R

    # ---------------- hybrid or HLLC ----------------
    cmpq      $0, O_HYB(%rsp)
    jne .Lhybchk
.Ldohllc:
    # q* = (rhoR uR NR - rhoL uL NL + pL - pR) / (rhoR NR - rhoL NL)
    movsd     O_UR+8(%rsp), %xmm5
    movsd     O_SR(%rsp), %xmm0
    subsd     O_BM+8(%rsp), %xmm0          # NR
    mulsd     %xmm0, %xmm5
    movsd     O_UL+8(%rsp), %xmm4
    movsd     O_SL(%rsp), %xmm1
    subsd     O_AP+8(%rsp), %xmm1          # NL
    mulsd     %xmm1, %xmm4
    subsd     %xmm4, %xmm5
    addsd     O_AP+32(%rsp), %xmm5
    subsd     O_BM+32(%rsp), %xmm5         # numerator
    movsd     O_BM(%rsp), %xmm6
    mulsd     %xmm0, %xmm6                 # rhoR NR
    movsd     O_AP(%rsp), %xmm7
    movsd     O_SL(%rsp), %xmm1
    subsd     O_AP+8(%rsp), %xmm1
    mulsd     %xmm1, %xmm7                 # rhoL NL
    subsd     %xmm7, %xmm6                 # denominator
    divsd     %xmm6, %xmm5
    movsd     %xmm5, O_QS(%rsp)            # q*
    # p* = rhoL NL (q* - uL) + pL
    movsd     O_AP(%rsp), %xmm0
    movsd     O_SL(%rsp), %xmm1
    subsd     O_AP+8(%rsp), %xmm1
    mulsd     %xmm0, %xmm1
    movsd     O_QS(%rsp), %xmm2
    subsd     O_AP+8(%rsp), %xmm2
    mulsd     %xmm2, %xmm1
    addsd     O_AP+32(%rsp), %xmm1
    movsd     %xmm1, O_PS(%rsp)            # p*
    # U*_L   (D_L = S_L - q*)
    movsd     O_AP(%rsp), %xmm0
    movsd     O_SL(%rsp), %xmm1
    subsd     O_AP+8(%rsp), %xmm1          # NL
    mulsd     %xmm0, %xmm1                 # rhoL NL
    movsd     O_SL(%rsp), %xmm2
    subsd     O_QS(%rsp), %xmm2            # D_L = S_L - q*
    divsd     %xmm2, %xmm1                 # fL
    movsd     %xmm1, O_USL(%rsp)
    mulsd     O_QS(%rsp), %xmm1
    movsd     %xmm1, O_USL+8(%rsp)
    movsd     O_USL(%rsp), %xmm1
    mulsd     O_AP+16(%rsp), %xmm1
    movsd     %xmm1, O_USL+16(%rsp)
    movsd     O_USL(%rsp), %xmm1
    mulsd     O_AP+24(%rsp), %xmm1
    movsd     %xmm1, O_USL+24(%rsp)
    movsd     O_UL+32(%rsp), %xmm4         # E_L
    movsd     O_SL(%rsp), %xmm5
    subsd     O_AP+8(%rsp), %xmm5          # NL
    mulsd     %xmm5, %xmm4
    movsd     O_PS(%rsp), %xmm6
    mulsd     O_QS(%rsp), %xmm6
    addsd     %xmm6, %xmm4
    movsd     O_AP+32(%rsp), %xmm7
    mulsd     O_AP+8(%rsp), %xmm7
    subsd     %xmm7, %xmm4
    divsd     %xmm2, %xmm4
    movsd     %xmm4, O_USL+32(%rsp)
    # U*_R   (D_R = S_R - q*)
    movsd     O_BM(%rsp), %xmm0
    movsd     O_SR(%rsp), %xmm1
    subsd     O_BM+8(%rsp), %xmm1          # NR
    mulsd     %xmm0, %xmm1                 # rhoR NR
    movsd     O_SR(%rsp), %xmm2
    subsd     O_QS(%rsp), %xmm2            # D_R = S_R - q*
    divsd     %xmm2, %xmm1                 # fR
    movsd     %xmm1, O_USR(%rsp)
    mulsd     O_QS(%rsp), %xmm1
    movsd     %xmm1, O_USR+8(%rsp)
    movsd     O_USR(%rsp), %xmm1
    mulsd     O_BM+16(%rsp), %xmm1
    movsd     %xmm1, O_USR+16(%rsp)
    movsd     O_USR(%rsp), %xmm1
    mulsd     O_BM+24(%rsp), %xmm1
    movsd     %xmm1, O_USR+24(%rsp)
    movsd     O_UR+32(%rsp), %xmm4         # E_R
    movsd     O_SR(%rsp), %xmm5
    subsd     O_BM+8(%rsp), %xmm5          # NR
    mulsd     %xmm5, %xmm4
    movsd     O_PS(%rsp), %xmm6
    mulsd     O_QS(%rsp), %xmm6
    addsd     %xmm6, %xmm4
    movsd     O_BM+32(%rsp), %xmm7
    mulsd     O_BM+8(%rsp), %xmm7
    subsd     %xmm7, %xmm4
    divsd     %xmm2, %xmm4
    movsd     %xmm4, O_USR+32(%rsp)
    # branch on S_L / q* / S_R
    movsd     O_SL(%rsp), %xmm0
    pxor      %xmm1, %xmm1
    comisd    %xmm1, %xmm0
    jae .Lc1                               # S_L >= 0 -> F_L
    movsd     O_QS(%rsp), %xmm0
    comisd    %xmm1, %xmm0
    jae .Lc2                               # q* >= 0 -> F_L + SL(U*L-U_L)
    movsd     O_SR(%rsp), %xmm0
    comisd    %xmm1, %xmm0
    jae .Lc3                               # S_R >= 0 -> F_R + SR(U*R-U_R)
.Lc4:                                      # otherwise -> F_R
    movups    O_FR(%rsp), %xmm0
    movups    %xmm0, (%rbx)
    movups    O_FR+16(%rsp), %xmm0
    movups    %xmm0, 16(%rbx)
    movsd     O_FR+32(%rsp), %xmm0
    movsd     %xmm0, 32(%rbx)
    jmp .Lfluxdone
.Lc1:
    movups    O_FL(%rsp), %xmm0
    movups    %xmm0, (%rbx)
    movups    O_FL+16(%rsp), %xmm0
    movups    %xmm0, 16(%rbx)
    movsd     O_FL+32(%rsp), %xmm0
    movsd     %xmm0, 32(%rbx)
    jmp .Lfluxdone
.Lc2:
    xorl      %ecx, %ecx
1:  movsd     O_FL(%rsp,%rcx,8), %xmm0
    movsd     O_USL(%rsp,%rcx,8), %xmm1
    subsd     O_UL(%rsp,%rcx,8), %xmm1
    mulsd     O_SL(%rsp), %xmm1
    addsd     %xmm1, %xmm0
    movsd     %xmm0, (%rbx,%rcx,8)
    incq      %rcx
    cmpq      $5, %rcx
    jl 1b
    jmp .Lfluxdone
.Lc3:
    xorl      %ecx, %ecx
1:  movsd     O_FR(%rsp,%rcx,8), %xmm0
    movsd     O_USR(%rsp,%rcx,8), %xmm1
    subsd     O_UR(%rsp,%rcx,8), %xmm1
    mulsd     O_SR(%rsp), %xmm1
    addsd     %xmm1, %xmm0
    movsd     %xmm0, (%rbx,%rcx,8)
    incq      %rcx
    cmpq      $5, %rcx
    jl 1b
    jmp .Lfluxdone

.Lhybchk:
    movq      (%r14), %rax                 # shock flag cell A
    orq       8(%r14), %rax                # shock flag cell B
    je .Ldohllc                              # no shock -> plain HLLC
    movsd     O_SL(%rsp), %xmm0
    pxor      %xmm1, %xmm1
    comisd    %xmm1, %xmm0
    ja .Lh1                                # S_L > 0 -> F_L
    movsd     O_SR(%rsp), %xmm0
    comisd    %xmm1, %xmm0
    jb .Lh2                                # S_R < 0 -> F_R
    # HLL average
    xorl      %ecx, %ecx
1:  movsd     O_FL(%rsp,%rcx,8), %xmm0
    mulsd     O_SR(%rsp), %xmm0
    movsd     O_FR(%rsp,%rcx,8), %xmm2
    mulsd     O_SL(%rsp), %xmm2
    subsd     %xmm2, %xmm0
    movsd     O_UR(%rsp,%rcx,8), %xmm3
    subsd     O_UL(%rsp,%rcx,8), %xmm3
    mulsd     O_SL(%rsp), %xmm3
    mulsd     O_SR(%rsp), %xmm3
    addsd     %xmm3, %xmm0
    movsd     O_SR(%rsp), %xmm4
    subsd     O_SL(%rsp), %xmm4
    divsd     %xmm4, %xmm0
    movsd     %xmm0, (%rbx,%rcx,8)
    incq      %rcx
    cmpq      $5, %rcx
    jl 1b
    jmp .Lfluxdone
.Lh1:
    movups    O_FL(%rsp), %xmm0
    movups    %xmm0, (%rbx)
    movups    O_FL+16(%rsp), %xmm0
    movups    %xmm0, 16(%rbx)
    movsd     O_FL+32(%rsp), %xmm0
    movsd     %xmm0, 32(%rbx)
    jmp .Lfluxdone
.Lh2:
    movups    O_FR(%rsp), %xmm0
    movups    %xmm0, (%rbx)
    movups    O_FR+16(%rsp), %xmm0
    movups    %xmm0, 16(%rbx)
    movsd     O_FR+32(%rsp), %xmm0
    movsd     %xmm0, 32(%rbx)
    jmp .Lfluxdone

.Lzero:                                    # degenerate face: F^R = 0
    pxor      %xmm0, %xmm0
    movups    %xmm0, (%rbx)
    movups    %xmm0, 16(%rbx)
    movsd     %xmm0, 32(%rbx)

.Lfluxdone:
    # ---------------- artificial viscosity ----------------
    # nu = cvisc * max(u_A - u_B, 0); only mass, x-momentum, energy
    # flux components receive nu * (W_A - W_B).
    movsd     8(%rbp), %xmm0               # u_A
    subsd     64(%rbp), %xmm0              # u_A - u_B
    pxor      %xmm4, %xmm4
    maxsd     %xmm4, %xmm0                 # max(...,0)
    mulsd     O_CV(%rsp), %xmm0            # nu
    # W_A -> O_AM : (rho, rho*u, E)
    movsd     (%rbp), %xmm1                # rho_A
    movsd     %xmm1, O_AM(%rsp)
    movsd     8(%rbp), %xmm2
    mulsd     %xmm1, %xmm2
    movsd     %xmm2, O_AM+8(%rsp)          # rho_A u_A
    movsd     8(%rbp), %xmm2
    mulsd     %xmm2, %xmm2
    movsd     16(%rbp), %xmm3
    mulsd     %xmm3, %xmm3
    addsd     %xmm3, %xmm2
    movsd     24(%rbp), %xmm3
    mulsd     %xmm3, %xmm3
    addsd     %xmm3, %xmm2
    mulsd     KH05(%rip), %xmm2
    mulsd     (%rbp), %xmm2
    addsd     48(%rbp), %xmm2              # E^v_A
    movsd     %xmm2, O_AM+16(%rsp)
    # W_B -> O_BP : (rho, rho*u, E)
    movsd     56(%rbp), %xmm1              # rho_B
    movsd     %xmm1, O_BP(%rsp)
    movsd     64(%rbp), %xmm2
    mulsd     %xmm1, %xmm2
    movsd     %xmm2, O_BP+8(%rsp)          # rho_B u_B
    movsd     64(%rbp), %xmm2
    mulsd     %xmm2, %xmm2
    movsd     72(%rbp), %xmm3
    mulsd     %xmm3, %xmm3
    addsd     %xmm3, %xmm2
    movsd     80(%rbp), %xmm3
    mulsd     %xmm3, %xmm3
    addsd     %xmm3, %xmm2
    mulsd     KH05(%rip), %xmm2
    mulsd     56(%rbp), %xmm2
    addsd     104(%rbp), %xmm2             # E^v_B
    movsd     %xmm2, O_BP+16(%rsp)
    # flux[mass]   += nu * (rho_A - rho_B)
    movsd     O_AM(%rsp), %xmm6
    subsd     O_BP(%rsp), %xmm6
    mulsd     %xmm0, %xmm6
    movsd     (%rbx), %xmm5
    addsd     %xmm6, %xmm5
    movsd     %xmm5, (%rbx)
    # flux[x-mom]  += nu * (rho_A u_A - rho_B u_B)
    movsd     O_AM+8(%rsp), %xmm6
    subsd     O_BP+8(%rsp), %xmm6
    mulsd     %xmm0, %xmm6
    movsd     8(%rbx), %xmm5
    addsd     %xmm6, %xmm5
    movsd     %xmm5, 8(%rbx)
    # flux[energy] += nu * (E_A - E_B)
    movsd     O_AM+16(%rsp), %xmm6
    subsd     O_BP+16(%rsp), %xmm6
    mulsd     %xmm0, %xmm6
    movsd     32(%rbx), %xmm5
    addsd     %xmm6, %xmm5
    movsd     %xmm5, 32(%rbx)

    # ---------------- next face ----------------
    addq      $40, %rbx
    addq      $8, %r14
    incq      %r12
    cmpq      %r15, %r12
    jb .Lface

    addq      $WS, %rsp
    popq      %r15
    popq      %r14
    popq      %r13
    popq      %r12
    popq      %rbp
    popq      %rbx
    ret

    .size spark_faceflux, .-spark_faceflux
    .section .note.GNU-stack,"",@progbits
