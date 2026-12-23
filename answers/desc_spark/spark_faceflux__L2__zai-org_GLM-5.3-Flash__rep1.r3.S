# ---------------------------------------------------------------------------
# spark_faceflux
#
# x-face fluxes for a compressible-flow solver:
#   pass 1: flattening indicator f~_j for j = -2 .. n+1
#   pass 2: WENO-Z reconstruction (7 variables) for cells C = -1 .. n,
#           blended with the cell average by f_C, with TVD fall-back
#   pass 3: floored face states, degenerate-state short circuit,
#           HLLC Riemann flux (HLL average on flagged faces when hybrid),
#           artificial viscosity from the unreconstructed cells
#
# GNU assembler, AT&T syntax, System V ABI.  SSE2 only.  No calls.
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl spark_faceflux
    .type  spark_faceflux, @function

# ---- stack frame (offsets from rsp) ---------------------------------------
    .equ FR_n,    0            # 8    n
    .equ FR_hyb,  8            # 8    hybrid (also kept in %r14)
    .equ FR_tiny, 16
    .equ FR_smd,  24
    .equ FR_smp,  32
    .equ FR_Cv,   40
    .equ t_rhoL,  48
    .equ t_uL,    56
    .equ t_vL,    64
    .equ t_wL,    72
    .equ t_pL,    80
    .equ t_gL,    88
    .equ t_el,    96           # eps_L
    .equ t_rhoR,  104
    .equ t_uR,    112
    .equ t_vR,    120
    .equ t_wR,    128
    .equ t_pR,    136
    .equ t_gR,    144
    .equ t_er,    152          # eps_R
    .equ t_EL,    160          # E_L
    .equ t_ER,    168          # E_R
    .equ t_FL0,   176
    .equ t_FL1,   184
    .equ t_FL2,   192
    .equ t_FL3,   200
    .equ t_FL4,   208
    .equ t_FR0,   216
    .equ t_FR1,   224
    .equ t_FR2,   232
    .equ t_FR3,   240
    .equ t_FR4,   248
    .equ t_SL,    256
    .equ t_SR,    264
    .equ t_NL,    272
    .equ t_NR,    280
    .equ t_Dl,    288
    .equ t_Dr,    296
    .equ t_qst,   304          # q*
    .equ t_pst,   312          # p*
    .equ t_EsL,   320          # E*_L
    .equ t_EsR,   328          # E*_R
    .equ t_R0,    336          # F^R[0]
    .equ t_R1,    344
    .equ t_R2,    352
    .equ t_R3,    360
    .equ t_R4,    368
    .equ t_nu,    376          # viscous coefficient (holds 0.85-0.75 in pass 1)
    .equ t_fC,    384
    .equ t_onem,  392          # 1 - f_C
    .equ t_min4,  400          # scratch (E_A in visc block)
    .equ t_Cl,    408          # c_L (E_B in visc block)
    .equ t_Cr,    416          # c_R
    .equ v_P1,    424
    .equ v_P2,    432
    .equ v_P3,    440
    .equ v_M1,    448
    .equ v_M2,    456
    .equ v_M3,    464
    .equ v_B1,    472
    .equ v_B2,    480
    .equ v_B3,    488
    .equ v_T5,    496
    .equ v_E1,    504
    .equ v_E2,    512
    .equ v_E3,    520
    .equ v_SP,    528          # sum of alpha^+
    .equ v_SM,    536          # sum of alpha^-
    .equ FQB,     544          # fq[0] ; fq[j+2] at FQB + 8*(j+2), j = -2..n+1
    # slot area: FQB + 8*(n+4) + 112*(C+1); 112 bytes per cell C = -1..n
    #   [+0..48]  q+ vars 0..6      [+56..104] q- vars 0..6
    # total allocation = 544 + 8*(n+4) + 112*(n+2) = 120n + 800

spark_faceflux:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rdi, %rax
    imul    $120, %rax, %rax
    add     $800, %rax
    sub     %rax, %rsp

    # save arguments
    mov     %rdi, %r15             # n
    mov     %rsi, %rbx             # q
    mov     %rdx, %r12             # shock
    mov     %r8,  %r13             # flux
    mov     %rcx, %r14             # hybrid
    movsd   %xmm0, FR_tiny(%rsp)
    movsd   %xmm1, FR_smd(%rsp)
    movsd   %xmm2, FR_smp(%rsp)
    movsd   %xmm3, FR_Cv(%rsp)
    # dd = 0.85 - 0.75
    movsd   c_085(%rip), %xmm0
    subsd   c_075(%rip), %xmm0
    movsd   %xmm0, t_nu(%rsp)

# ===========================================================================
# Pass 1: flattening indicator f~_j for j = -2 .. n+1
#   r10 = q + 56*(j+4)   (cell j base), r11 = &fq[j+2]
# ===========================================================================
    mov     %r15, %rcx
    add     $4, %rcx               # n+4 iterations
    lea     112(%rbx), %r10        # cell j=-2
    lea     FQB(%rsp), %r11
.Lfqt:
    movsd   88(%r10), %xmm0        # p_{j+1}
    movsd   -24(%r10), %xmm1       # p_{j-1}
    subsd   %xmm1, %xmm0
    andpd   c_abs(%rip), %xmm0     # Delta p_j
    movsd   144(%r10), %xmm1       # p_{j+2}
    movsd   -80(%r10), %xmm2       # p_{j-2}
    subsd   %xmm2, %xmm1
    andpd   c_abs(%rip), %xmm1
    maxsd   c_eta(%rip), %xmm1     # max(eta, |p_{j+2}-p_{j-2}|)
    movsd   32(%r10), %xmm2        # p_j
    movsd   40(%r10), %xmm3        # gamma_j
    mulsd   %xmm2, %xmm3           # gamma_j * p_j
    movsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm0           # b_j
    divsd   %xmm3, %xmm4           # Z_j
    movsd   c_085(%rip), %xmm5
    subsd   %xmm0, %xmm5           # 0.85 - b_j
    divsd   t_nu(%rsp), %xmm5      # /(0.85-0.75)
    maxsd   c_zero(%rip), %xmm5
    minsd   c_one(%rip), %xmm5     # a_j
    movsd   64(%r10), %xmm6        # u_{j+1}
    comisd  -48(%r10), %xmm6       # u_{j+1} vs u_{j-1}
    movsd   c_one(%rip), %xmm7
    jae     .Lfqt_st               # u_{j+1} >= u_{j-1}  ->  f~ = 1
    movsd   c_075(%rip), %xmm7
    subsd   %xmm4, %xmm7           # 0.75 - Z_j
    mulsd   c_2(%rip), %xmm7       # /(0.75-0.25)  (= *2, exact)
    minsd   c_one(%rip), %xmm7
    maxsd   %xmm5, %xmm7
.Lfqt_st:
    movsd   %xmm7, (%r11)
    add     $56, %r10
    add     $8, %r11
    dec     %rcx
    jnz     .Lfqt

# ===========================================================================
# Pass 2: reconstruction for cells C = -1 .. n, 7 variables each
#   r8  = cell C base,  r9 = slot(C),  r11 = &fq[C]
# ===========================================================================
    lea     168(%rbx), %r8         # cell C = -1
    lea     FQB+8(%rsp), %r11      # &fq[C]
    mov     %r15, %rax
    add     $4, %rax
    shl     $3, %rax
    lea     FQB(%rsp), %r9
    add     %rax, %r9              # slot base
    mov     %r15, %rcx
    add     $2, %rcx
.Lcell:
    # f_C = min(f~_{C-1}, f~_C, f~_{C+1})
    movsd   -8(%r11), %xmm0
    minsd   (%r11), %xmm0
    minsd   8(%r11), %xmm0
    movsd   %xmm0, t_fC(%rsp)
    movsd   c_one(%rip), %xmm0
    movsd   t_fC(%rsp), %xmm1
    subsd   %xmm1, %xmm0           # 1 - f_C
    movsd   %xmm0, t_onem(%rsp)
    xor     %edi, %edi             # variable byte offset
.Lvar:
    lea     (%r8,%rdi), %rax       # variable base in cell C
    movsd   -112(%rax), %xmm0      # q_{-2}
    movsd   -56(%rax), %xmm1       # q_{-1}
    movsd   (%rax), %xmm2          # q_0
    movsd   56(%rax), %xmm3        # q_1
    movsd   112(%rax), %xmm4       # q_2
    # ---- P1..P3, M1..M3 ----
    movsd   %xmm0, %xmm5
    mulsd   c_1_3(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   c_7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   c_11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, v_P1(%rsp)
    movsd   %xmm2, %xmm5
    mulsd   c_5_6(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   c_1_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, v_P2(%rsp)
    movsd   %xmm3, %xmm5
    mulsd   c_5_6(%rip), %xmm5
    movsd   %xmm4, %xmm6
    mulsd   c_1_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   c_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, v_P3(%rsp)
    movsd   %xmm1, %xmm5
    mulsd   c_5_6(%rip), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   c_1_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   c_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, v_M1(%rsp)
    movsd   %xmm2, %xmm5
    mulsd   c_5_6(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_1_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   c_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, v_M2(%rsp)
    movsd   %xmm2, %xmm5
    mulsd   c_11_6(%rip), %xmm5
    movsd   %xmm3, %xmm6
    mulsd   c_7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm4, %xmm6
    mulsd   c_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, v_M3(%rsp)
    # ---- beta1 = 13/12*(q_{-2}-2q_{-1}+q_0)^2 + 1/4*(q_{-2}-4q_{-1}+3q_0)^2 ----
    movsd   %xmm1, %xmm5
    mulsd   c_2(%rip), %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6           # t1
    movsd   %xmm1, %xmm5
    mulsd   c_4(%rip), %xmm5
    movsd   %xmm0, %xmm7
    subsd   %xmm5, %xmm7
    movsd   %xmm2, %xmm5
    mulsd   c_3(%rip), %xmm5
    addsd   %xmm5, %xmm7           # t2
    mulsd   %xmm6, %xmm6
    mulsd   c_13_12(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c_qtr(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, v_B1(%rsp)
    # ---- beta2 = 13/12*(q_{-1}-2q_0+q_1)^2 + 1/4*(q_{-1}-q_1)^2 ----
    movsd   %xmm2, %xmm5
    mulsd   c_2(%rip), %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6           # t1
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7           # t2
    mulsd   %xmm6, %xmm6
    mulsd   c_13_12(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   c_qtr(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, v_B2(%rsp)
    # ---- beta3 = 13/12*(q_0-2q_1+q_2)^2 + 1/4*(3q_0-4q_1+q_2)^2 ----
    movsd   %xmm3, %xmm5
    mulsd   c_2(%rip), %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6           # t1
    movsd   %xmm2, %xmm5
    mulsd   c_3(%rip), %xmm5
    movsd   %xmm3, %xmm7
    mulsd   c_4(%rip), %xmm7
    subsd   %xmm7, %xmm5
    addsd   %xmm4, %xmm5           # t2
    mulsd   %xmm6, %xmm6
    mulsd   c_13_12(%rip), %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   c_qtr(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, v_B3(%rsp)
    # ---- tau5 = |beta1 - beta3| ----
    movsd   v_B1(%rsp), %xmm8
    movsd   v_B3(%rsp), %xmm9
    subsd   %xmm8, %xmm9
    andpd   c_abs(%rip), %xmm9
    movsd   %xmm9, v_T5(%rsp)
    # ---- e_k = 1 + tau5/(beta_k + 1e-36) ----
    movsd   v_B1(%rsp), %xmm5
    addsd   c_e36(%rip), %xmm5
    movsd   %xmm9, %xmm6
    divsd   %xmm5, %xmm6
    addsd   c_one(%rip), %xmm6
    movsd   %xmm6, v_E1(%rsp)
    movsd   v_B3(%rsp), %xmm5
    addsd   c_e36(%rip), %xmm5
    movsd   %xmm9, %xmm6
    divsd   %xmm5, %xmm6
    addsd   c_one(%rip), %xmm6
    movsd   %xmm6, v_E3(%rsp)
    movsd   v_B2(%rsp), %xmm5
    addsd   c_e36(%rip), %xmm5
    movsd   %xmm9, %xmm6
    divsd   %xmm5, %xmm6
    addsd   c_one(%rip), %xmm6
    movsd   %xmm6, v_E2(%rsp)
    # ---- weight sums ----
    movsd   v_E1(%rsp), %xmm10
    mulsd   c_gp1(%rip), %xmm10
    movsd   v_E2(%rsp), %xmm5
    mulsd   c_gp2(%rip), %xmm5
    addsd   %xmm5, %xmm10
    movsd   v_E3(%rsp), %xmm5
    mulsd   c_gp3(%rip), %xmm5
    addsd   %xmm5, %xmm10
    movsd   %xmm10, v_SP(%rsp)
    movsd   v_E1(%rsp), %xmm11
    mulsd   c_gm1(%rip), %xmm11
    movsd   v_E2(%rsp), %xmm5
    mulsd   c_gm2(%rip), %xmm5
    addsd   %xmm5, %xmm11
    movsd   v_E3(%rsp), %xmm5
    mulsd   c_gm3(%rip), %xmm5
    addsd   %xmm5, %xmm11
    movsd   %xmm11, v_SM(%rsp)
    # ---- accumulation: acc = sum_k omega_k * poly_k ----
    xorps   %xmm12, %xmm12
    movsd   v_E1(%rsp), %xmm5
    mulsd   c_gp1(%rip), %xmm5
    divsd   v_SP(%rsp), %xmm5
    mulsd   v_P1(%rsp), %xmm5
    addsd   %xmm5, %xmm12
    movsd   v_E2(%rsp), %xmm5
    mulsd   c_gp2(%rip), %xmm5
    divsd   v_SP(%rsp), %xmm5
    mulsd   v_P2(%rsp), %xmm5
    addsd   %xmm5, %xmm12
    movsd   v_E3(%rsp), %xmm5
    mulsd   c_gp3(%rip), %xmm5
    divsd   v_SP(%rsp), %xmm5
    mulsd   v_P3(%rsp), %xmm5
    addsd   %xmm5, %xmm12
    xorps   %xmm13, %xmm13
    movsd   v_E1(%rsp), %xmm5
    mulsd   c_gm1(%rip), %xmm5
    divsd   v_SM(%rsp), %xmm5
    mulsd   v_M1(%rsp), %xmm5
    addsd   %xmm5, %xmm13
    movsd   v_E2(%rsp), %xmm5
    mulsd   c_gm2(%rip), %xmm5
    divsd   v_SM(%rsp), %xmm5
    mulsd   v_M2(%rsp), %xmm5
    addsd   %xmm5, %xmm13
    movsd   v_E3(%rsp), %xmm5
    mulsd   c_gm3(%rip), %xmm5
    divsd   v_SM(%rsp), %xmm5
    mulsd   v_M3(%rsp), %xmm5
    addsd   %xmm5, %xmm13
    # ---- blend with cell average ----
    movsd   t_fC(%rsp), %xmm14
    mulsd   %xmm14, %xmm12
    movsd   %xmm2, %xmm14
    mulsd   t_onem(%rsp), %xmm14
    addsd   %xmm14, %xmm12         # q+
    movsd   t_fC(%rsp), %xmm14
    mulsd   %xmm14, %xmm13
    movsd   %xmm2, %xmm14
    mulsd   t_onem(%rsp), %xmm14
    addsd   %xmm14, %xmm13         # q-
    # ---- monotonicity: if (q+-q0)(q0-q-) <= 0 both = q0 ----
    movsd   %xmm12, %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm13, %xmm6
    mulsd   %xmm6, %xmm5
    xorps   %xmm7, %xmm7
    comisd  %xmm7, %xmm5
    jbe     .Lvlim
    jmp     .Lvsto
.Lvlim:
    movsd   %xmm2, %xmm12
    movsd   %xmm2, %xmm13
.Lvsto:
    movsd   %xmm12, (%r9,%rdi)
    movsd   %xmm13, 56(%r9,%rdi)
    add     $8, %rdi
    cmp     $56, %rdi
    jb      .Lvar
    add     $56, %r8
    add     $112, %r9
    add     $8, %r11
    dec     %rcx
    jnz     .Lcell

# ===========================================================================
# Pass 3: faces f = n .. 0
#   r9  = slot(f-1)       [Q+_{f-1} at +0..48, Q-_f at +168..216]
#   rdi = flux[f]
#   r10 = q cell A = f-1 base
#   rsi = &shock[f]       (%rsi = flag of cell f-1, 8(%rsi) = flag of cell f)
#   rcx = f
# ===========================================================================
    mov     %r15, %rcx
    mov     %r15, %rax
    add     $4, %rax
    shl     $3, %rax
    lea     FQB(%rsp), %r9
    add     %rax, %r9              # slot base
    mov     %r15, %rax
    imul    $112, %rax, %rax
    add     %rax, %r9              # slot(f=n)
    mov     %r15, %rax
    imul    $40, %rax, %rax
    lea     (%r13,%rax), %rdi      # flux + 40*n
    lea     168(%rbx), %r10
    mov     %r15, %rax
    imul    $56, %rax, %rax
    add     %rax, %r10             # q cell A for f=n
    mov     %r15, %rax
    shl     $3, %rax
    lea     (%r12,%rax), %rsi      # shock + n
.Lface:
    # ---- load face states ----
    movsd   0(%r9), %xmm0
    movsd   %xmm0, t_rhoL(%rsp)
    movsd   8(%r9), %xmm0
    movsd   %xmm0, t_uL(%rsp)
    movsd   16(%r9), %xmm0
    movsd   %xmm0, t_vL(%rsp)
    movsd   24(%r9), %xmm0
    movsd   %xmm0, t_wL(%rsp)
    movsd   32(%r9), %xmm0
    movsd   %xmm0, t_pL(%rsp)
    movsd   40(%r9), %xmm0
    movsd   %xmm0, t_gL(%rsp)
    movsd   48(%r9), %xmm0
    movsd   %xmm0, t_el(%rsp)
    movsd   168(%r9), %xmm0
    movsd   %xmm0, t_rhoR(%rsp)
    movsd   176(%r9), %xmm0
    movsd   %xmm0, t_uR(%rsp)
    movsd   184(%r9), %xmm0
    movsd   %xmm0, t_vR(%rsp)
    movsd   192(%r9), %xmm0
    movsd   %xmm0, t_wR(%rsp)
    movsd   200(%r9), %xmm0
    movsd   %xmm0, t_pR(%rsp)
    movsd   208(%r9), %xmm0
    movsd   %xmm0, t_gR(%rsp)
    movsd   216(%r9), %xmm0
    movsd   %xmm0, t_er(%rsp)
    # ---- floors ----
    movsd   t_rhoL(%rsp), %xmm0
    maxsd   FR_smd(%rsp), %xmm0
    movsd   %xmm0, t_rhoL(%rsp)
    movsd   t_pL(%rsp), %xmm0
    maxsd   FR_smp(%rsp), %xmm0
    movsd   %xmm0, t_pL(%rsp)
    movsd   t_rhoR(%rsp), %xmm0
    maxsd   FR_smd(%rsp), %xmm0
    movsd   %xmm0, t_rhoR(%rsp)
    movsd   t_pR(%rsp), %xmm0
    maxsd   FR_smp(%rsp), %xmm0
    movsd   %xmm0, t_pR(%rsp)
    # ---- degenerate-state check ----
    movsd   t_rhoL(%rsp), %xmm0
    minsd   t_pL(%rsp), %xmm0
    minsd   t_rhoR(%rsp), %xmm0
    minsd   t_pR(%rsp), %xmm0
    comisd  FR_tiny(%rsp), %xmm0
    jb      .Lzero
    # ---- E_L, E_R ----
    movsd   t_uL(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   t_vL(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   t_wL(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   t_rhoL(%rsp), %xmm0
    mulsd   c_half(%rip), %xmm0
    addsd   t_el(%rsp), %xmm0
    movsd   %xmm0, t_EL(%rsp)
    movsd   t_uR(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   t_vR(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   t_wR(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   t_rhoR(%rsp), %xmm0
    mulsd   c_half(%rip), %xmm0
    addsd   t_er(%rsp), %xmm0
    movsd   %xmm0, t_ER(%rsp)
    # ---- F_L ----
    movsd   t_rhoL(%rsp), %xmm0
    mulsd   t_uL(%rsp), %xmm0
    movsd   %xmm0, t_FL0(%rsp)
    mulsd   t_uL(%rsp), %xmm0
    addsd   t_pL(%rsp), %xmm0
    movsd   %xmm0, t_FL1(%rsp)
    movsd   t_rhoL(%rsp), %xmm0
    mulsd   t_uL(%rsp), %xmm0
    mulsd   t_vL(%rsp), %xmm0
    movsd   %xmm0, t_FL2(%rsp)
    movsd   t_rhoL(%rsp), %xmm0
    mulsd   t_uL(%rsp), %xmm0
    mulsd   t_wL(%rsp), %xmm0
    movsd   %xmm0, t_FL3(%rsp)
    movsd   t_EL(%rsp), %xmm0
    addsd   t_pL(%rsp), %xmm0
    mulsd   t_uL(%rsp), %xmm0
    movsd   %xmm0, t_FL4(%rsp)
    # ---- F_R ----
    movsd   t_rhoR(%rsp), %xmm0
    mulsd   t_uR(%rsp), %xmm0
    movsd   %xmm0, t_FR0(%rsp)
    mulsd   t_uR(%rsp), %xmm0
    addsd   t_pR(%rsp), %xmm0
    movsd   %xmm0, t_FR1(%rsp)
    movsd   t_rhoR(%rsp), %xmm0
    mulsd   t_uR(%rsp), %xmm0
    mulsd   t_vR(%rsp), %xmm0
    movsd   %xmm0, t_FR2(%rsp)
    movsd   t_rhoR(%rsp), %xmm0
    mulsd   t_uR(%rsp), %xmm0
    mulsd   t_wR(%rsp), %xmm0
    movsd   %xmm0, t_FR3(%rsp)
    movsd   t_ER(%rsp), %xmm0
    addsd   t_pR(%rsp), %xmm0
    mulsd   t_uR(%rsp), %xmm0
    movsd   %xmm0, t_FR4(%rsp)
    # ---- speeds ----
    movsd   t_gL(%rsp), %xmm0
    mulsd   t_pL(%rsp), %xmm0
    divsd   t_rhoL(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, t_Cl(%rsp)
    movsd   t_gR(%rsp), %xmm0
    mulsd   t_pR(%rsp), %xmm0
    divsd   t_rhoR(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, t_Cr(%rsp)
    movsd   t_uL(%rsp), %xmm0
    subsd   t_Cl(%rsp), %xmm0
    movsd   t_uR(%rsp), %xmm1
    subsd   t_Cr(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, t_SL(%rsp)
    movsd   t_uL(%rsp), %xmm0
    addsd   t_Cl(%rsp), %xmm0
    movsd   t_uR(%rsp), %xmm1
    addsd   t_Cr(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, t_SR(%rsp)
    movsd   t_SL(%rsp), %xmm0
    subsd   t_uL(%rsp), %xmm0
    movsd   %xmm0, t_NL(%rsp)
    movsd   t_SR(%rsp), %xmm0
    subsd   t_uR(%rsp), %xmm0
    movsd   %xmm0, t_NR(%rsp)
    # ---- q* ----
    movsd   t_rhoR(%rsp), %xmm0
    mulsd   t_uR(%rsp), %xmm0
    mulsd   t_NR(%rsp), %xmm0
    movsd   t_rhoL(%rsp), %xmm1
    mulsd   t_uL(%rsp), %xmm1
    mulsd   t_NL(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   t_pL(%rsp), %xmm0
    subsd   t_pR(%rsp), %xmm0
    movsd   t_rhoR(%rsp), %xmm1
    mulsd   t_NR(%rsp), %xmm1
    movsd   t_rhoL(%rsp), %xmm2
    mulsd   t_NL(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, t_qst(%rsp)
    # ---- D_L, D_R ----
    movsd   t_SL(%rsp), %xmm0
    subsd   t_qst(%rsp), %xmm0
    movsd   %xmm0, t_Dl(%rsp)
    movsd   t_SR(%rsp), %xmm0
    subsd   t_qst(%rsp), %xmm0
    movsd   %xmm0, t_Dr(%rsp)
    # ---- p* = rho_L*N_L*(q*-u_L) + p_L ----
    movsd   t_rhoL(%rsp), %xmm0
    mulsd   t_NL(%rsp), %xmm0
    movsd   t_qst(%rsp), %xmm1
    subsd   t_uL(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   t_pL(%rsp), %xmm0
    movsd   %xmm0, t_pst(%rsp)
    # ---- flux selection ----
    mov     (%rsi), %rax           # flag(cell f-1)
    or      8(%rsi), %rax          # flag(cell f)
    test    %r14, %r14             # hybrid?
    jz      .Lhllc_sel
    test    %rax, %rax             # H?
    jz      .Lhllc_sel
    xorps   %xmm0, %xmm0
    movsd   t_SL(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    ja      .LuseFL                # S_L > 0
    movsd   t_SR(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .LuseFR                # S_R < 0
    jmp     .Lhllcalc
.Lhllc_sel:
    xorps   %xmm0, %xmm0
    movsd   t_SL(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .LuseFL                # S_L >= 0
    movsd   t_qst(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lleftstar             # q* >= 0
    movsd   t_SR(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lrightstar            # S_R >= 0
.LuseFR:
    movsd   t_FR0(%rsp), %xmm1
    movsd   %xmm1, t_R0(%rsp)
    movsd   t_FR1(%rsp), %xmm1
    movsd   %xmm1, t_R1(%rsp)
    movsd   t_FR2(%rsp), %xmm1
    movsd   %xmm1, t_R2(%rsp)
    movsd   t_FR3(%rsp), %xmm1
    movsd   %xmm1, t_R3(%rsp)
    movsd   t_FR4(%rsp), %xmm1
    movsd   %xmm1, t_R4(%rsp)
    jmp     .Lface_visc
.Lhllcalc:
    # F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    movsd   t_SR(%rsp), %xmm15
    subsd   t_SL(%rsp), %xmm15     # S_R - S_L
    # comp 0
    movsd   t_SR(%rsp), %xmm1
    mulsd   t_FL0(%rsp), %xmm1
    movsd   t_SL(%rsp), %xmm2
    mulsd   t_FR0(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   t_SR(%rsp), %xmm2
    mulsd   t_SL(%rsp), %xmm2
    movsd   t_rhoR(%rsp), %xmm3
    subsd   t_rhoL(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, t_R0(%rsp)
    # comp 1
    movsd   t_SR(%rsp), %xmm1
    mulsd   t_FL1(%rsp), %xmm1
    movsd   t_SL(%rsp), %xmm2
    mulsd   t_FR1(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   t_SR(%rsp), %xmm2
    mulsd   t_SL(%rsp), %xmm2
    movsd   t_uR(%rsp), %xmm3
    mulsd   t_rhoR(%rsp), %xmm3
    movsd   t_uL(%rsp), %xmm4
    mulsd   t_rhoL(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, t_R1(%rsp)
    # comp 2
    movsd   t_SR(%rsp), %xmm1
    mulsd   t_FL2(%rsp), %xmm1
    movsd   t_SL(%rsp), %xmm2
    mulsd   t_FR2(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   t_SR(%rsp), %xmm2
    mulsd   t_SL(%rsp), %xmm2
    movsd   t_vR(%rsp), %xmm3
    mulsd   t_rhoR(%rsp), %xmm3
    movsd   t_vL(%rsp), %xmm4
    mulsd   t_rhoL(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, t_R2(%rsp)
    # comp 3
    movsd   t_SR(%rsp), %xmm1
    mulsd   t_FL3(%rsp), %xmm1
    movsd   t_SL(%rsp), %xmm2
    mulsd   t_FR3(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   t_SR(%rsp), %xmm2
    mulsd   t_SL(%rsp), %xmm2
    movsd   t_wR(%rsp), %xmm3
    mulsd   t_rhoR(%rsp), %xmm3
    movsd   t_wL(%rsp), %xmm4
    mulsd   t_rhoL(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, t_R3(%rsp)
    # comp 4
    movsd   t_SR(%rsp), %xmm1
    mulsd   t_FL4(%rsp), %xmm1
    movsd   t_SL(%rsp), %xmm2
    mulsd   t_FR4(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    movsd   t_SR(%rsp), %xmm2
    mulsd   t_SL(%rsp), %xmm2
    movsd   t_ER(%rsp), %xmm3
    subsd   t_EL(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    divsd   %xmm15, %xmm1
    movsd   %xmm1, t_R4(%rsp)
    jmp     .Lface_visc
.LuseFL:
    movsd   t_FL0(%rsp), %xmm1
    movsd   %xmm1, t_R0(%rsp)
    movsd   t_FL1(%rsp), %xmm1
    movsd   %xmm1, t_R1(%rsp)
    movsd   t_FL2(%rsp), %xmm1
    movsd   %xmm1, t_R2(%rsp)
    movsd   t_FL3(%rsp), %xmm1
    movsd   %xmm1, t_R3(%rsp)
    movsd   t_FL4(%rsp), %xmm1
    movsd   %xmm1, t_R4(%rsp)
    jmp     .Lface_visc
.Lleftstar:
    # E*_L = (E_L N_L + p* q* - p_L u_L) / D_L
    movsd   t_EL(%rsp), %xmm1
    mulsd   t_NL(%rsp), %xmm1
    movsd   t_pst(%rsp), %xmm2
    mulsd   t_qst(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   t_pL(%rsp), %xmm2
    mulsd   t_uL(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   t_Dl(%rsp), %xmm1
    movsd   %xmm1, t_EsL(%rsp)
    # comp 0: F_L0 + S_L (rho_L N_L/D_L - rho_L)
    movsd   t_rhoL(%rsp), %xmm1
    mulsd   t_NL(%rsp), %xmm1
    divsd   t_Dl(%rsp), %xmm1
    subsd   t_rhoL(%rsp), %xmm1
    mulsd   t_SL(%rsp), %xmm1
    addsd   t_FL0(%rsp), %xmm1
    movsd   %xmm1, t_R0(%rsp)
    # comp 1: F_L1 + S_L ((rho_L N_L/D_L) q* - rho_L u_L)
    movsd   t_rhoL(%rsp), %xmm1
    mulsd   t_NL(%rsp), %xmm1
    divsd   t_Dl(%rsp), %xmm1
    mulsd   t_qst(%rsp), %xmm1
    movsd   t_rhoL(%rsp), %xmm2
    mulsd   t_uL(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_SL(%rsp), %xmm1
    addsd   t_FL1(%rsp), %xmm1
    movsd   %xmm1, t_R1(%rsp)
    # comp 2
    movsd   t_rhoL(%rsp), %xmm1
    mulsd   t_vL(%rsp), %xmm1
    mulsd   t_NL(%rsp), %xmm1
    divsd   t_Dl(%rsp), %xmm1
    movsd   t_rhoL(%rsp), %xmm2
    mulsd   t_vL(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_SL(%rsp), %xmm1
    addsd   t_FL2(%rsp), %xmm1
    movsd   %xmm1, t_R2(%rsp)
    # comp 3
    movsd   t_rhoL(%rsp), %xmm1
    mulsd   t_wL(%rsp), %xmm1
    mulsd   t_NL(%rsp), %xmm1
    divsd   t_Dl(%rsp), %xmm1
    movsd   t_rhoL(%rsp), %xmm2
    mulsd   t_wL(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_SL(%rsp), %xmm1
    addsd   t_FL3(%rsp), %xmm1
    movsd   %xmm1, t_R3(%rsp)
    # comp 4
    movsd   t_EsL(%rsp), %xmm1
    subsd   t_EL(%rsp), %xmm1
    mulsd   t_SL(%rsp), %xmm1
    addsd   t_FL4(%rsp), %xmm1
    movsd   %xmm1, t_R4(%rsp)
    jmp     .Lface_visc
.Lrightstar:
    # E*_R = (E_R N_R + p* q* - p_R u_R) / D_R
    movsd   t_ER(%rsp), %xmm1
    mulsd   t_NR(%rsp), %xmm1
    movsd   t_pst(%rsp), %xmm2
    mulsd   t_qst(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   t_pR(%rsp), %xmm2
    mulsd   t_uR(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   t_Dr(%rsp), %xmm1
    movsd   %xmm1, t_EsR(%rsp)
    # comp 0
    movsd   t_rhoR(%rsp), %xmm1
    mulsd   t_NR(%rsp), %xmm1
    divsd   t_Dr(%rsp), %xmm1
    subsd   t_rhoR(%rsp), %xmm1
    mulsd   t_SR(%rsp), %xmm1
    addsd   t_FR0(%rsp), %xmm1
    movsd   %xmm1, t_R0(%rsp)
    # comp 1
    movsd   t_rhoR(%rsp), %xmm1
    mulsd   t_NR(%rsp), %xmm1
    divsd   t_Dr(%rsp), %xmm1
    mulsd   t_qst(%rsp), %xmm1
    movsd   t_rhoR(%rsp), %xmm2
    mulsd   t_uR(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_SR(%rsp), %xmm1
    addsd   t_FR1(%rsp), %xmm1
    movsd   %xmm1, t_R1(%rsp)
    # comp 2
    movsd   t_rhoR(%rsp), %xmm1
    mulsd   t_vR(%rsp), %xmm1
    mulsd   t_NR(%rsp), %xmm1
    divsd   t_Dr(%rsp), %xmm1
    movsd   t_rhoR(%rsp), %xmm2
    mulsd   t_vR(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_SR(%rsp), %xmm1
    addsd   t_FR2(%rsp), %xmm1
    movsd   %xmm1, t_R2(%rsp)
    # comp 3
    movsd   t_rhoR(%rsp), %xmm1
    mulsd   t_wR(%rsp), %xmm1
    mulsd   t_NR(%rsp), %xmm1
    divsd   t_Dr(%rsp), %xmm1
    movsd   t_rhoR(%rsp), %xmm2
    mulsd   t_wR(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_SR(%rsp), %xmm1
    addsd   t_FR3(%rsp), %xmm1
    movsd   %xmm1, t_R3(%rsp)
    # comp 4
    movsd   t_EsR(%rsp), %xmm1
    subsd   t_ER(%rsp), %xmm1
    mulsd   t_SR(%rsp), %xmm1
    addsd   t_FR4(%rsp), %xmm1
    movsd   %xmm1, t_R4(%rsp)
    jmp     .Lface_visc
.Lzero:
    xorps   %xmm1, %xmm1
    movsd   %xmm1, t_R0(%rsp)
    movsd   %xmm1, t_R1(%rsp)
    movsd   %xmm1, t_R2(%rsp)
    movsd   %xmm1, t_R3(%rsp)
    movsd   %xmm1, t_R4(%rsp)
.Lface_visc:
    # ---- artificial viscosity from unreconstructed cells A, B ----
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   8(%r10), %xmm0         # u_A
    movsd   64(%r10), %xmm1        # u_B
    subsd   %xmm1, %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   FR_Cv(%rsp), %xmm0
    movsd   %xmm0, t_nu(%rsp)
    # E_A = 0.5*rho_A*|u_A|^2 + eps_A
    movsd   8(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   (%r10), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   c_half(%rip), %xmm1
    addsd   48(%r10), %xmm1        # + eps_A
    movsd   %xmm1, t_min4(%rsp)    # E_A
    # E_B = 0.5*rho_B*|u_B|^2 + eps_B
    movsd   64(%r10), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   72(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   80(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   56(%r10), %xmm2
    mulsd   %xmm2, %xmm1
    mulsd   c_half(%rip), %xmm1
    addsd   104(%r10), %xmm1       # + eps_B
    movsd   %xmm1, t_Cl(%rsp)      # E_B
    # flux[0] = F^R0 + nu*(rho_A - rho_B)
    movsd   (%r10), %xmm1          # rho_A
    movsd   56(%r10), %xmm2        # rho_B
    subsd   %xmm2, %xmm1
    mulsd   t_nu(%rsp), %xmm1
    addsd   t_R0(%rsp), %xmm1
    movsd   %xmm1, (%rdi)
    # flux[1] = F^R1 + nu*(rho_A u_A - rho_B u_B)
    movsd   8(%r10), %xmm1
    mulsd   (%r10), %xmm1
    movsd   64(%r10), %xmm2
    mulsd   56(%r10), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   t_nu(%rsp), %xmm1
    addsd   t_R1(%rsp), %xmm1
    movsd   %xmm1, 8(%rdi)
    # flux[2], flux[3] unchanged
    movsd   t_R2(%rsp), %xmm1
    movsd   %xmm1, 16(%rdi)
    movsd   t_R3(%rsp), %xmm1
    movsd   %xmm1, 24(%rdi)
    # flux[4] = F^R4 + nu*(E_A - E_B)
    movsd   t_min4(%rsp), %xmm1
    subsd   t_Cl(%rsp), %xmm1
    mulsd   t_nu(%rsp), %xmm1
    addsd   t_R4(%rsp), %xmm1
    movsd   %xmm1, 32(%rdi)
    # next face
    sub     $112, %r9
    sub     $40, %rdi
    sub     $56, %r10
    sub     $8, %rsi
    dec     %rcx
    jns     .Lface

    # epilogue
    mov     %r15, %rax
    imul    $120, %rax, %rax
    add     $800, %rax
    add     %rax, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size spark_faceflux, .-spark_faceflux

# ---------------------------------------------------------------------------
# constant pool
# ---------------------------------------------------------------------------
    .section .rodata
    .p2align 4
c_abs:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
c_one:      .double 1.0
c_zero:     .double 0.0
c_half:     .double 0.5
c_e36:      .double 1e-36
c_eta:      .double 1e-99
c_085:      .double 0.85
c_075:      .double 0.75
c_1_3:      .double 0.3333333333333333
c_7_6:      .double 1.1666666666666667
c_11_6:     .double 1.8333333333333333
c_5_6:      .double 0.8333333333333334
c_1_6:      .double 0.16666666666666666
c_2:        .double 2.0
c_3:        .double 3.0
c_4:        .double 4.0
c_13_12:    .double 1.0833333333333333
c_qtr:      .double 0.25
c_gp1:      .double 0.1
c_gp2:      .double 0.6
c_gp3:      .double 0.3
c_gm1:      .double 0.3
c_gm2:      .double 0.6
c_gm3:      .double 0.1

    .section .note.GNU-stack,"",@progbits
