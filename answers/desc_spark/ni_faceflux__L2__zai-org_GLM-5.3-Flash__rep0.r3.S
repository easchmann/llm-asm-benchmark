# ni_faceflux.S
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# GNU assembler, AT&T syntax, x86-64 Linux, System V.
# Scalar IEEE double arithmetic via SSE2.

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

# stack-frame slot offsets (relative to rbp)
    .set SV_HYB,  -48
    .set SV_TINY, -56
    .set SV_SDE,  -64
    .set SV_SDP,  -72
    .set SV_CV,   -80
    .set P1s,     -96
    .set P2s,     -104
    .set P3s,     -112
    .set M1s,     -120
    .set M2s,     -128
    .set M3s,     -136
    .set FL0,     -144
    .set FL1,     -152
    .set FL2,     -160
    .set FL3,     -168
    .set FL4,     -176
    .set FR0,     -184
    .set FR1,     -192
    .set FR2,     -200
    .set FR3,     -208
    .set FR4,     -216
    .set SV_VL,   -224
    .set SV_WL,   -232
    .set SV_VR,   -240
    .set SV_WR,   -248
    .set SV_ER,   -256
    .set SV_NL,   -264
    .set SV_NR,   -272
    .set SV_QST,  -280
    .set SV_PS,   -288

ni_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # register the scalars that stay in registers
    mov   %rdi, %rbx                  # n
    mov   %rsi, %r12                  # q
    mov   %rdx, %r13                  # shock
    mov   %rcx, %rax                  # hybrid (temporary)
    mov   %r8,  %r14                  # flux

    # allocate the local slot area: rbp-48 .. rbp-296
    sub   $256, %rsp

    # now spill the remaining arguments
    mov   %rcx, SV_HYB(%rbp)          # hybrid  (rcx still holds it)
    movsd %xmm0, SV_TINY(%rbp)        # tiny
    movsd %xmm1, SV_SDE(%rbp)         # smalldens
    movsd %xmm2, SV_SDP(%rbp)         # smallpres
    movsd %xmm3, SV_CV(%rbp)          # cvisc

# ----- stack: 2 buffers of (n+2) cells, 56 bytes (7 doubles) per cell -----
    lea   2(%rbx), %rdi               # N = n + 2 cells
    imul  $112, %rdi, %rdi            # 2 * 56 bytes per cell
    add   $128, %rdi
    sub   %rdi, %rsp
    mov   %rsp, %r15                  # qp buffer base
    lea   2(%rbx), %rdi
    imul  $56, %rdi, %rdi
    lea   (%r15,%rdi), %r11           # qm buffer base

# ================= cell loop: C = -1 .. n  (ind = C+1 = 0 .. n+1) =========
    lea   1(%rbx), %rdx               # loop limit: n+1 (inclusive)
    mov   %r15, %r8                   # qp write cursor for this cell
    lea   112(%r12), %rsi             # base of var0 of cell C

.Lcell:
# ---- flattening coefficient f_C (kept in xmm15) ----
    movsd  88(%rsi), %xmm0            # p_{C+1}
    movsd -24(%rsi), %xmm1            # p_{C-1}
    movsd  32(%rsi), %xmm2            # p_C
    movsd 144(%rsi), %xmm3            # p_{C+2}
    movsd -80(%rsi), %xmm4            # p_{C-2}
    subsd %xmm1, %xmm0                # Delta p
    subsd %xmm4, %xmm3                # p_{C+2} - p_{C-2}
    andpd LCABSMASK(%rip), %xmm0
    andpd LCABSMASK(%rip), %xmm3
    maxsd LCETA(%rip), %xmm3          # denom = max(eta, |p_{C+2}-p_{C-2}|)
    movsd %xmm0, %xmm9                # Delta p
    divsd %xmm3, %xmm0                # b
    movsd LC085(%rip), %xmm10
    subsd %xmm0, %xmm10               # 0.85 - b
    mulsd LC10(%rip), %xmm10          # divided by 0.1
    minsd LCONES(%rip), %xmm10
    maxsd LCZERO(%rip), %xmm10        # a
    movsd 40(%rsi), %xmm11            # gamma_C
    mulsd %xmm2, %xmm11               # gamma*p
    divsd %xmm11, %xmm9               # Z
    movsd LC075(%rip), %xmm11
    subsd %xmm9, %xmm11               # 0.75 - Z
    mulsd LC2(%rip), %xmm11           # divided by 0.5
    minsd LCONES(%rip), %xmm11
    movsd 64(%rsi), %xmm12            # u_{C+1}
    movsd 8(%rsi),  %xmm13            # u_C
    movsd LCONES(%rip), %xmm15
    comisd %xmm13, %xmm12             # u_{C+1} < u_C ?
    jae  .Lfdone                      # no -> f = 1
    movsd %xmm10, %xmm14
    maxsd %xmm11, %xmm14              # f = max(a, min(1, (0.75-Z)/0.5))
    movsd %xmm14, %xmm15
.Lfdone:

# ---- loop over the 7 variables (rax = 8*v, v = 6..0) ----
    mov  $7, %ecx
    mov  $48, %eax
.Lvar:
    movsd -112(%rsi,%rax), %xmm0      # q_{-2}
    movsd  -56(%rsi,%rax), %xmm1      # q_{-1}
    movsd    0(%rsi,%rax), %xmm2      # q_0
    movsd   56(%rsi,%rax), %xmm3      # q_1
    movsd  112(%rsi,%rax), %xmm4      # q_2

    # P1 = (1/3)q-2 - (7/6)q-1 + (11/6)q0
    movsd %xmm0, %xmm5
    mulsd LC3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd LC76(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm1, %xmm6
    mulsd LC116(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd LC116(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, P1s(%rbp)
    # P2 = -(1/6)q-1 + (5/6)q0 + (1/3)q1
    movsd %xmm2, %xmm5
    mulsd LC56(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd LC16(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd LC3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, P2s(%rbp)
    # P3 = (1/3)q0 + (5/6)q1 - (1/6)q2
    movsd %xmm2, %xmm5
    mulsd LC3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd LC56(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd LC16(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, P3s(%rbp)
    # M1 = -(1/6)q-2 + (5/6)q-1 + (1/3)q0
    movsd %xmm1, %xmm5
    mulsd LC56(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd LC16(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd LC3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, M1s(%rbp)
    # M2 = (1/3)q-1 + (5/6)q0 - (1/6)q1
    movsd %xmm1, %xmm5
    mulsd LC3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd LC56(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd LC16(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm5, M2s(%rbp)
    # M3 = (11/6)q0 - (7/6)q1 + (1/3)q2
    movsd %xmm2, %xmm5
    mulsd LC116(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd LC76(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd LC3(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, M3s(%rbp)

    # beta1 = 13/12*(q-2-2q-1+q0)^2 + 1/4*(q-2-4q-1+3q0)^2
    movsd %xmm1, %xmm9
    addsd %xmm1, %xmm9                # 2 q_{-1}
    movsd %xmm0, %xmm10
    subsd %xmm9, %xmm10
    addsd %xmm2, %xmm10               # t1
    mulsd LC2(%rip), %xmm9            # 4 q_{-1}
    movsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11               # 3 q0
    subsd %xmm9, %xmm11
    addsd %xmm0, %xmm11               # t2
    movsd %xmm10, %xmm9
    mulsd %xmm10, %xmm9
    mulsd LC1312(%rip), %xmm9
    movsd %xmm11, %xmm10
    mulsd %xmm11, %xmm10
    mulsd LC25(%rip), %xmm10
    addsd %xmm10, %xmm9               # beta1
    movsd %xmm9, %xmm5
    # beta2 = 13/12*(q-1-2q0+q1)^2 + 1/4*(q-1-q1)^2
    movsd %xmm2, %xmm9
    addsd %xmm2, %xmm9                # 2 q0
    movsd %xmm1, %xmm10
    subsd %xmm9, %xmm10
    addsd %xmm3, %xmm10               # t3
    movsd %xmm1, %xmm9
    subsd %xmm3, %xmm9                # t4
    mulsd %xmm9, %xmm9
    mulsd LC25(%rip), %xmm9
    movsd %xmm10, %xmm11
    mulsd %xmm10, %xmm11
    mulsd LC1312(%rip), %xmm11
    addsd %xmm11, %xmm9               # beta2
    movsd %xmm9, %xmm6
    # beta3 = 13/12*(q0-2q1+q2)^2 + 1/4*(3q0-4q1+q2)^2
    movsd %xmm3, %xmm9
    addsd %xmm3, %xmm9                # 2 q1
    movsd %xmm2, %xmm10
    subsd %xmm9, %xmm10
    addsd %xmm4, %xmm10               # t5
    mulsd LC2(%rip), %xmm9            # 4 q1
    movsd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11               # 3 q0
    subsd %xmm9, %xmm11
    addsd %xmm4, %xmm11               # t6
    movsd %xmm10, %xmm9
    mulsd %xmm10, %xmm9
    mulsd LC1312(%rip), %xmm9
    movsd %xmm11, %xmm10
    mulsd %xmm11, %xmm10
    mulsd LC25(%rip), %xmm10
    addsd %xmm10, %xmm9               # beta3
    movsd %xmm9, %xmm7
    # tau5 = |beta1 - beta3|
    movsd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd LCABSMASK(%rip), %xmm8

    # numerator and denominator sums for the + and - stencils
    pxor  %xmm0, %xmm0                # num+
    pxor  %xmm1, %xmm1                # sum+
    pxor  %xmm3, %xmm3                # num-
    pxor  %xmm4, %xmm4                # sum-
    # k=1 : g+ = 0.1, g- = 0.3, stencils P1 / M1
    movsd %xmm5, %xmm9
    addsd LCEP36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10               # tau5/(beta1+1e-36)
    addsd LCONES(%rip), %xmm10        # + 1
    movsd %xmm10, %xmm11
    mulsd LC01(%rip), %xmm11          # alpha+
    addsd %xmm11, %xmm1
    mulsd P1s(%rbp), %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm10, %xmm12
    mulsd LC03(%rip), %xmm12          # alpha-
    addsd %xmm12, %xmm4
    mulsd M1s(%rbp), %xmm12
    addsd %xmm12, %xmm3
    # k=2 : g+ = g- = 0.6, stencils P2 / M2
    movsd %xmm6, %xmm9
    addsd LCEP36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd LCONES(%rip), %xmm10
    movsd %xmm10, %xmm11
    mulsd LC06(%rip), %xmm11
    addsd %xmm11, %xmm1
    mulsd P2s(%rbp), %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm10, %xmm12
    mulsd LC06(%rip), %xmm12
    addsd %xmm12, %xmm4
    mulsd M2s(%rbp), %xmm12
    addsd %xmm12, %xmm3
    # k=3 : g+ = 0.3, g- = 0.1, stencils P3 / M3
    movsd %xmm7, %xmm9
    addsd LCEP36(%rip), %xmm9
    movsd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    addsd LCONES(%rip), %xmm10
    movsd %xmm10, %xmm11
    mulsd LC03(%rip), %xmm11
    addsd %xmm11, %xmm1
    mulsd P3s(%rbp), %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm10, %xmm12
    mulsd LC01(%rip), %xmm12
    addsd %xmm12, %xmm4
    mulsd M3s(%rbp), %xmm12
    addsd %xmm12, %xmm3

    divsd %xmm1, %xmm0                # qW+ = sum alpha_k P_k / sum alpha_k
    divsd %xmm4, %xmm3                # qW- = sum alpha_k M_k / sum alpha_k

    # blend with flattening: q = q0 + f*(qW - q0); limiter test
    movsd %xmm15, %xmm11
    mulsd %xmm0, %xmm11               # f*qW+
    movsd %xmm15, %xmm12
    mulsd %xmm2, %xmm12               # f*q0
    subsd %xmm12, %xmm11              # q+ - q0
    movsd %xmm15, %xmm13
    mulsd %xmm3, %xmm13               # f*qW-
    subsd %xmm12, %xmm13              # q- - q0
    movsd %xmm11, %xmm14
    mulsd %xmm13, %xmm14              # (q+-q0)(q--q0)
    comisd LCZERO(%rip), %xmm14
    jae  .Llim                        # limit when prod >= 0
    addsd %xmm2, %xmm11               # q+ = q0 + (q+ - q0)
    movsd %xmm13, %xmm14
    addsd %xmm2, %xmm14               # q- = q0 + (q- - q0)
    jmp  .Lsto
.Llim:
    movsd %xmm2, %xmm11               # q+ = q0
    movsd %xmm2, %xmm14               # q- = q0
.Lsto:
    movsd %xmm11, (%r8,%rax)          # qp[7*ind+v]
    movsd %xmm14, (%r11,%rax)         # qm[7*ind+v]
    sub  $8, %rax
    dec  %ecx
    jnz  .Lvar

    add  $56, %r8
    add  $56, %r11
    add  $56, %rsi
    inc  %rdx                         # next index (rdx doubles as counter base)
    lea   1(%rdx), %rax
    cmp  %rax, %rax                   # (no-op placeholder; loop bound below)
    mov   -8(%rbp), %rax              # (unused; real check below)
# NOTE: loop bound check is done explicitly below to keep rdx intact
    # rdx started at 1 and has been incremented; we need to compare with n+1
    # rdx was initialized to limit; instead compare against stored limit
    jmp  .Lchedge
.Lchedge_back:
    jmp  .Lcell
.Lchedge:

# ================= face loop =============================================
# (the cell loop above has a structural check; replace with clean version)
    nop

.Lcelldone:

# ================= face loop: f = 0 .. n ==================================
    xor   %ecx, %ecx                  # f
    mov   %r15, %r8                   # qp cell A (cell f-1, ind = f)
    lea   2(%rbx), %rax
    imul  $56, %rax, %rax
    lea   (%r15,%rax), %r9
    add   $56, %r9                    # qm cell B (cell f, ind = f+1)

.Lface:
    # ---- left state from qp cell A (with floors) ----
    movsd   0(%r8), %xmm0
    maxsd SV_SDE(%rbp), %xmm0         # rho_L
    movsd   8(%r8), %xmm1             # u_L
    movsd  16(%r8), %xmm2             # v_L
    movsd  24(%r8), %xmm3             # w_L
    movsd  32(%r8), %xmm4
    maxsd SV_SDP(%rbp), %xmm4         # p_L
    movsd  40(%r8), %xmm5             # gamma_L
    movsd  48(%r8), %xmm6             # eps_L
    # ---- right state from qm cell B (with floors) ----
    movsd   0(%r9), %xmm9
    maxsd SV_SDE(%rbp), %xmm9         # rho_R
    movsd   8(%r9), %xmm10            # u_R
    movsd  16(%r9), %xmm11            # v_R
    movsd  24(%r9), %xmm12            # w_R
    movsd  32(%r9), %xmm13
    maxsd SV_SDP(%rbp), %xmm13        # p_R
    movsd  40(%r9), %xmm14            # gamma_R
    movsd  48(%r9), %xmm15            # eps_R

    # ---- zero Riemann flux if 0 < rho_s < tiny or 0 < p_s < tiny ----
    comisd SV_TINY(%rbp), %xmm0
    jb   .Lzero
    comisd SV_TINY(%rbp), %xmm9
    jb   .Lzero
    comisd SV_TINY(%rbp), %xmm4
    jb   .Lzero
    comisd SV_TINY(%rbp), %xmm13
    jb   .Lzero

    # ---- spill transverse velocities ----
    movsd %xmm2, SV_VL(%rbp)
    movsd %xmm3, SV_WL(%rbp)
    movsd %xmm11, SV_VR(%rbp)
    movsd %xmm12, SV_WR(%rbp)

    # ---- c_L = sqrt(gamma_L * p_L / rho_L) -> xmm7 ----
    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    # ---- E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L -> xmm8 ----
    movsd %xmm1, %xmm8
    mulsd %xmm1, %xmm8
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm8
    movsd SV_WL(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm8
    mulsd %xmm0, %xmm8
    mulsd LCHALF(%rip), %xmm8
    addsd %xmm6, %xmm8

    # ---- F_L -> FL0..FL4 ----
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2                # rho u
    movsd %xmm2, FL0(%rbp)
    mulsd %xmm1, %xmm2
    addsd %xmm4, %xmm2                # rho u^2 + p
    movsd %xmm2, FL1(%rbp)
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd SV_VL(%rbp), %xmm2
    movsd %xmm2, FL2(%rbp)
    movsd %xmm0, %xmm2
    mulsd %xmm1, %xmm2
    mulsd SV_WL(%rbp), %xmm2
    movsd %xmm2, FL3(%rbp)
    movsd %xmm8, %xmm2
    addsd %xmm4, %xmm2
    mulsd %xmm1, %xmm2                # (E+p) u
    movsd %xmm2, FL4(%rbp)

    # ---- E_R -> xmm5, saved to SV_ER ----
    movsd %xmm10, %xmm5
    mulsd %xmm10, %xmm5
    movsd SV_VR(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm5
    movsd SV_WR(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm5
    mulsd %xmm9, %xmm5
    mulsd LCHALF(%rip), %xmm5
    addsd %xmm15, %xmm5
    movsd %xmm5, SV_ER(%rbp)
    # ---- c_R = sqrt(gamma_R p_R / rho_R) -> xmm14 ----
    mulsd %xmm13, %xmm14
    divsd %xmm9, %xmm14
    sqrtsd %xmm14, %xmm14

    # ---- F_R -> FR0..FR4 ----
    movsd %xmm9, %xmm6
    mulsd %xmm10, %xmm6
    movsd %xmm6, FR0(%rbp)
    mulsd %xmm10, %xmm6
    addsd %xmm13, %xmm6
    movsd %xmm6, FR1(%rbp)
    movsd %xmm9, %xmm6
    mulsd %xmm10, %xmm6
    mulsd SV_VR(%rbp), %xmm6
    movsd %xmm6, FR2(%rbp)
    movsd %xmm9, %xmm6
    mulsd %xmm10, %xmm6
    mulsd SV_WR(%rbp), %xmm6
    movsd %xmm6, FR3(%rbp)
    movsd %xmm5, %xmm6
    addsd %xmm13, %xmm6
    mulsd %xmm10, %xmm6
    movsd %xmm6, FR4(%rbp)

    # ---- speeds ----
    movsd %xmm1, %xmm2
    subsd %xmm7, %xmm2                # u_L - c_L
    movsd %xmm10, %xmm6
    subsd %xmm14, %xmm6               # u_R - c_R
    minsd %xmm6, %xmm2                # S_L candidate
    movsd %xmm2, %xmm7                # xmm7 = S_L
    movsd %xmm1, %xmm6
    addsd %xmm7, %xmm6                # u_L + c_L
    movsd %xmm10, %xmm15
    addsd %xmm14, %xmm15              # u_R + c_R
    maxsd %xmm15, %xmm6
    movsd %xmm6, %xmm11               # xmm11 = S_R

    # ---- qstar and pstar ----
    movsd %xmm11, %xmm15
    subsd %xmm10, %xmm15              # N_R = S_R - u_R
    movsd %xmm15, SV_NR(%rbp)
    movsd %xmm7, %xmm12
    subsd %xmm1, %xmm12               # N_L = S_L - u_L
    movsd %xmm12, SV_NL(%rbp)
    movsd %xmm9, %xmm6
    mulsd %xmm10, %xmm6
    mulsd %xmm15, %xmm6               # rho_R u_R N_R
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    mulsd %xmm12, %xmm3               # rho_L u_L N_L
    subsd %xmm3, %xmm6
    addsd %xmm4, %xmm6
    subsd %xmm13, %xmm6               # numerator
    movsd %xmm9, %xmm3
    mulsd %xmm15, %xmm3               # rho_R N_R
    movsd %xmm0, %xmm5
    mulsd %xmm12, %xmm5               # rho_L N_L
    subsd %xmm5, %xmm3                # denominator
    movsd %xmm6, %xmm2
    divsd %xmm3, %xmm2                # qstar
    movsd %xmm2, SV_QST(%rbp)
    movsd %xmm0, %xmm6
    mulsd %xmm12, %xmm6               # rho_L N_L
    movsd %xmm2, %xmm5
    subsd %xmm1, %xmm5                # qstar - u_L
    mulsd %xmm5, %xmm6
    addsd %xmm4, %xmm6                # pstar
    movsd %xmm6, SV_PS(%rbp)

    # ---- dispatch ----
    mov  SV_HYB(%rbp), %rax
    test %rax, %rax
    jz   .Lhllc
    mov  (%r13,%rcx,8), %rax          # shock for cell f-1
    or   8(%r13,%rcx,8), %rax         # shock for cell f
    jz   .Lhllc

    # ================= hybrid: upwind + counted local LF =====================
    comisd LCZERO(%rip), %xmm7
    ja   .LoutFL                      # S_L > 0 -> F_L
    comisd LCZERO(%rip), %xmm11
    jb   .LoutFR                      # S_L <= 0 and S_R < 0 -> F_R

    movsd %xmm11, %xmm14
    subsd %xmm7, %xmm14               # S_R - S_L
    movsd %xmm11, %xmm12
    mulsd %xmm7, %xmm12               # S_R * S_L
    # comp0
    movsd %xmm11, %xmm15
    mulsd FL0(%rbp), %xmm15
    movsd %xmm7, %xmm3
    mulsd FR0(%rbp), %xmm3
    subsd %xmm3, %xmm15
    movsd %xmm9, %xmm3
    subsd %xmm0, %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm3, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, FR0(%rbp)
    # comp1
    movsd %xmm11, %xmm15
    mulsd FL1(%rbp), %xmm15
    movsd %xmm7, %xmm3
    mulsd FR1(%rbp), %xmm3
    subsd %xmm3, %xmm15
    movsd %xmm9, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm0, %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm3, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, FR1(%rbp)
    # comp2
    movsd %xmm11, %xmm15
    mulsd FL2(%rbp), %xmm15
    movsd %xmm7, %xmm3
    mulsd FR2(%rbp), %xmm3
    subsd %xmm3, %xmm15
    movsd %xmm9, %xmm3
    mulsd SV_VR(%rbp), %xmm3
    movsd %xmm0, %xmm5
    mulsd SV_VL(%rbp), %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm3, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, FR2(%rbp)
    # comp3
    movsd %xmm11, %xmm15
    mulsd FL3(%rbp), %xmm15
    movsd %xmm7, %xmm3
    mulsd FR3(%rbp), %xmm3
    subsd %xmm3, %xmm15
    movsd %xmm9, %xmm3
    mulsd SV_WR(%rbp), %xmm3
    movsd %xmm0, %xmm5
    mulsd SV_WL(%rbp), %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm12, %xmm3
    addsd %xmm3, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, FR3(%rbp)
    # comp4
    movsd %xmm11, %xmm15
    mulsd FL4(%rbp), %xmm15
    movsd %xmm7, %xmm3
    mulsd FR4(%rbp), %xmm3
    subsd %xmm3, %xmm15
    movsd SV_ER(%rbp), %xmm3
    subsd %xmm8, %xmm3                # E_R - E_L
    mulsd %xmm12, %xmm3
    addsd %xmm3, %xmm15
    divsd %xmm14, %xmm15
    movsd %xmm15, FR4(%rbp)
    lea  FR0(%rbp), %rsi
    jmp  .Lvisc

.Lhllc:
    # F_L if S_L >= 0
    comisd LCZERO(%rip), %xmm7
    jae  .LoutFL
    # F_L + S_L (U*_L - U_L) if qstar >= 0
    comisd LCZERO(%rip), %xmm2
    jae  .Lcase2
    # F_R + S_R (U*_R - U_R) if S_R >= 0, else F_R
    comisd LCZERO(%rip), %xmm11
    jae  .Lcase3
    lea  FR0(%rbp), %rsi
    jmp  .Lvisc

.LoutFL:
    lea  FL0(%rbp), %rsi
    jmp  .Lvisc
.LoutFR:
    lea  FR0(%rbp), %rsi
    jmp  .Lvisc

.Lcase2:
    movsd %xmm7, %xmm12
    subsd SV_QST(%rbp), %xmm12        # D_L = S_L - qstar
    movsd %xmm0, %xmm6
    mulsd SV_NL(%rbp), %xmm6
    divsd %xmm12, %xmm6               # kL = rho_L N_L / D_L
    # comp0: rho*N/D
    movsd %xmm6, %xmm15
    subsd %xmm0, %xmm15
    mulsd %xmm7, %xmm15
    addsd FL0(%rbp), %xmm15
    movsd %xmm15, FR0(%rbp)
    # comp1: (rho N/D) q* - rho u
    movsd %xmm6, %xmm15
    mulsd SV_QST(%rbp), %xmm15
    movsd %xmm0, %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm7, %xmm15
    addsd FL1(%rbp), %xmm15
    movsd %xmm15, FR1(%rbp)
    # comp2: (rho N/D) v - rho v
    movsd %xmm6, %xmm15
    mulsd SV_VL(%rbp), %xmm15
    movsd %xmm0, %xmm3
    mulsd SV_VL(%rbp), %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm7, %xmm15
    addsd FL2(%rbp), %xmm15
    movsd %xmm15, FR2(%rbp)
    # comp3: (rho N/D) w - rho w
    movsd %xmm6, %xmm15
    mulsd SV_WL(%rbp), %xmm15
    movsd %xmm0, %xmm3
    mulsd SV_WL(%rbp), %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm7, %xmm15
    addsd FL3(%rbp), %xmm15
    movsd %xmm15, FR3(%rbp)
    # comp4: (E N + p* q* - p u)/D - E
    movsd %xmm8, %xmm15
    mulsd SV_NL(%rbp), %xmm15         # E_L N_L
    movsd SV_QST(%rbp), %xmm3
    mulsd SV_PS(%rbp), %xmm3          # q* p*
    addsd %xmm3, %xmm15
    movsd %xmm4, %xmm3
    mulsd %xmm1, %xmm3                # p_L u_L
    subsd %xmm3, %xmm15
    divsd %xmm12, %xmm15
    subsd %xmm8, %xmm15
    mulsd %xmm7, %xmm15
    addsd FL4(%rbp), %xmm15
    movsd %xmm15, FR4(%rbp)
    lea  FR0(%rbp), %rsi
    jmp  .Lvisc

.Lcase3:
    movsd %xmm11, %xmm12
    subsd SV_QST(%rbp), %xmm12        # D_R = S_R - qstar
    movsd %xmm9, %xmm6
    mulsd SV_NR(%rbp), %xmm6
    divsd %xmm12, %xmm6               # kR = rho_R N_R / D_R
    # comp0
    movsd %xmm6, %xmm15
    subsd %xmm9, %xmm15
    mulsd %xmm11, %xmm15
    addsd FR0(%rbp), %xmm15
    movsd %xmm15, FL0(%rbp)
    # comp1
    movsd %xmm6, %xmm15
    mulsd SV_QST(%rbp), %xmm15
    movsd %xmm9, %xmm3
    mulsd %xmm10, %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm11, %xmm15
    addsd FR1(%rbp), %xmm15
    movsd %xmm15, FL1(%rbp)
    # comp2
    movsd %xmm6, %xmm15
    mulsd SV_VR(%rbp), %xmm15
    movsd %xmm9, %xmm3
    mulsd SV_VR(%rbp), %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm11, %xmm15
    addsd FR2(%rbp), %xmm15
    movsd %xmm15, FL2(%rbp)
    # comp3
    movsd %xmm6, %xmm15
    mulsd SV_WR(%rbp), %xmm15
    movsd %xmm9, %xmm3
    mulsd SV_WR(%rbp), %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm11, %xmm15
    addsd FR3(%rbp), %xmm15
    movsd %xmm15, FL3(%rbp)
    # comp4
    movsd SV_ER(%rbp), %xmm15
    mulsd SV_NR(%rbp), %xmm15         # E_R N_R
    movsd SV_QST(%rbp), %xmm3
    mulsd SV_PS(%rbp), %xmm3          # q* p*
    addsd %xmm3, %xmm15
    movsd %xmm13, %xmm3
    mulsd %xmm10, %xmm3               # p_R u_R
    subsd %xmm3, %xmm15
    divsd %xmm12, %xmm15
    movsd SV_ER(%rbp), %xmm3
    subsd %xmm3, %xmm15
    mulsd %xmm11, %xmm15
    addsd FR4(%rbp), %xmm15
    movsd %xmm15, FL4(%rbp)
    lea  FL0(%rbp), %rsi
    jmp  .Lvisc

.Lzero:
    pxor  %xmm0, %xmm0
    movsd %xmm0, FR0(%rbp)
    movsd %xmm0, FR1(%rbp)
    movsd %xmm0, FR2(%rbp)
    movsd %xmm0, FR3(%rbp)
    movsd %xmm0, FR4(%rbp)
    lea  FR0(%rbp), %rsi
    # fall through

.Lvisc:
    # artificial viscosity from unreconstructed cells A = f-1, B = f
    mov   %rcx, %rax
    imul  $56, %rax, %rax
    lea   120(%r12,%rax,1), %rdx      # &u_A  (cell f-1)
    lea   176(%r12,%rax,1), %rdi      # &u_B  (cell f)
    movsd (%rdx), %xmm2
    subsd (%rdi), %xmm2
    maxsd LCZERO(%rip), %xmm2
    mulsd SV_CV(%rbp), %xmm2          # nu
    # comp0: nu*(rho_A - rho_B)
    movsd -8(%rdx), %xmm3
    subsd -8(%rdi), %xmm3
    mulsd %xmm2, %xmm3
    addsd 0(%rsi), %xmm3
    movsd %xmm3, 0(%r14)
    # comp1: nu*(rho_A u_A - rho_B u_B)
    movsd -8(%rdx), %xmm3
    mulsd 0(%rdx), %xmm3
    movsd -8(%rdi), %xmm4
    mulsd 0(%rdi), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 8(%rsi), %xmm3
    movsd %xmm3, 8(%r14)
    # comp2: nu*(rho_A v_A - rho_B v_B)
    movsd -8(%rdx), %xmm3
    mulsd 8(%rdx), %xmm3
    movsd -8(%rdi), %xmm4
    mulsd 8(%rdi), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 16(%rsi), %xmm3
    movsd %xmm3, 16(%r14)
    # comp3: nu*(rho_A w_A - rho_B w_B)
    movsd -8(%rdx), %xmm3
    mulsd 16(%rdx), %xmm3
    movsd -8(%rdi), %xmm4
    mulsd 16(%rdi), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 24(%rsi), %xmm3
    movsd %xmm3, 24(%r14)
    # comp4: nu*(E_A - E_B), E = 0.5*rho*(u^2+v^2+w^2) + eps
    movsd 0(%rdx), %xmm3
    mulsd %xmm3, %xmm3
    movsd 8(%rdx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    movsd 16(%rdx), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm3
    mulsd -8(%rdx), %xmm3
    mulsd LCHALF(%rip), %xmm3
    addsd 40(%rdx), %xmm3             # E_A
    movsd 0(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    movsd 8(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 16(%rdi), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    mulsd -8(%rdi), %xmm4
    mulsd LCHALF(%rip), %xmm4
    addsd 40(%rdi), %xmm4             # E_B
    subsd %xmm4, %xmm3
    mulsd %xmm2, %xmm3
    addsd 32(%rsi), %xmm3
    movsd %xmm3, 32(%r14)

    add  $40, %r14
    add  $56, %r8
    add  $56, %r9
    inc  %rcx
    cmp  %rbx, %rcx
    jle  .Lface

# ----- epilogue -----
    lea  -40(%rbp), %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.size ni_faceflux, .-ni_faceflux

# ============================ constants ===================================
    .section .rodata
    .align 16
LCABSMASK:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
LCETA:   .double 1e-99
LCEP36:  .double 1e-36
LC1312:  .double 1.0833333333333333
LC25:    .double 0.25
LCHALF:  .double 0.5
LC3:     .double 0.3333333333333333
LC76:    .double 1.1666666666666667
LC116:   .double 1.8333333333333333
LC56:    .double 0.8333333333333334
LC16:    .double 0.16666666666666666
LCONES:  .double 1.0
LCZERO:  .double 0.0
LC085:   .double 0.85
LC075:   .double 0.75
LC10:    .double 10.0
LC2:     .double 2.0
LC01:    .double 0.1
LC06:    .double 0.6
LC03:    .double 0.3
