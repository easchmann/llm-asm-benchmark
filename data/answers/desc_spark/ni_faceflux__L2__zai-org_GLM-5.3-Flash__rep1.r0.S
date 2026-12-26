# ni_faceflux -- x86-64 GNU assembler (AT&T), System V ABI
#
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)
#
# Integer args : n=rdi, q=rsi, shock=rdx, hybrid=rcx, flux=r8
# Double  args : tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3

    .section .rodata
    .p2align 4
LC_cabs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
LC_zero:
    .double 0.0
LC_half:
    .double 0.5
LC_one:
    .double 1.0
LC_two:
    .double 2.0
LC_ten:
    .double 10.0
LC_eta:
    .double 1e-99
LC_085:
    .double 0.85
LC_075:
    .double 0.75
LC_b1312:
    .double 1.0833333333333333      # 13/12
LC_quart:
    .double 0.25
LC_third:
    .double 0.3333333333333333      # 1/3
LC_sixth:
    .double 0.16666666666666666     # 1/6
LC_f56:
    .double 0.8333333333333334      # 5/6
LC_s76:
    .double 1.1666666666666667      # 7/6
LC_e116:
    .double 1.8333333333333333      # 11/6
LC_gp1:
    .double 0.1
LC_gp2:
    .double 0.6
LC_gp3:
    .double 0.3
LC_gm1:
    .double 0.3
LC_gm2:
    .double 0.6
LC_gm3:
    .double 0.1
LC_eps36:
    .double 1e-36

    .text
# ---- offsets in fixed stack scratch (base = rbx) ----
    .set S_HYB, 0
    .set S_TINY, 8
    .set S_SMD, 16
    .set S_SPP, 24
    .set S_CVS, 32
    .set S_SL, 40
    .set S_SR, 48
    .set S_QS, 56
    .set S_DH, 64
    .set S_EL, 72
    .set S_ER, 80
    .set S_NL, 88
    .set S_NR, 96
    .set S_DL, 104
    .set S_DR, 112
    .set S_PS, 120
    .set S_FL0, 128
    .set S_FL1, 136
    .set S_FL2, 144
    .set S_FL3, 152
    .set S_FL4, 160
    .set S_FR0, 168
    .set S_FR1, 176
    .set S_FR2, 184
    .set S_FR3, 192
    .set S_FR4, 200
    .set S_UL0, 208
    .set S_UL1, 216
    .set S_UL2, 224
    .set S_UL3, 232
    .set S_UL4, 240
    .set S_UR0, 248
    .set S_UR1, 256
    .set S_UR2, 264
    .set S_UR3, 272
    .set S_UR4, 280
    .set S_XL0, 288
    .set S_XL1, 296
    .set S_XL2, 304
    .set S_XL3, 312
    .set S_XL4, 320
    .set S_XR0, 328
    .set S_XR1, 336
    .set S_XR2, 344
    .set S_XR3, 352
    .set S_XR4, 360
    .set S_RF0, 368
    .set S_RF1, 376
    .set S_RF2, 384
    .set S_RF3, 392
    .set S_RF4, 400
    .set S_W0, 408
    .set S_W1, 416
    .set S_W2, 424
    .set S_W3, 432
    .set S_W4, 440
    .set SCR_ALL, 448

# ---- result-vector helpers (k = byte offset 0,8,16,24,32) ----
.macro RF_CP_A k                    # RF[k] = F_L[k]
    movsd xmm6, [rbx + S_FL0 + \k]
    movsd [rbx + S_RF0 + \k], xmm6
.endm
.macro RF_CP_B k                    # RF[k] = F_R[k]
    movsd xmm6, [rbx + S_FR0 + \k]
    movsd [rbx + S_RF0 + \k], xmm6
.endm
.macro RF_ST_L k                    # RF[k] = F_L[k] + S_L*(U*_L[k] - U_L[k])
    movsd xmm6, [rbx + S_FL0 + \k]
    movsd xmm7, [rbx + S_XL0 + \k]
    subsd xmm7, [rbx + S_UL0 + \k]
    mulsd xmm7, [rbx + S_SL]
    subsd xmm6, xmm6
    addsd xmm6, xmm7
    addsd xmm6, xmm7
    movsd [rbx + S_RF0 + \k], xmm6
.endm
.macro RF_ST_R k                    # RF[k] = F_R[k] + S_R*(U*_R[k] - U_R[k])
    movsd xmm6, [rbx + S_FR0 + \k]
    movsd xmm7, [rbx + S_XR0 + \k]
    subsd xmm7, [rbx + S_UR0 + \k]
    mulsd xmm7, [rbx + S_SR]
    addsd xmm6, xmm7
    movsd [rbx + S_RF0 + \k], xmm6
.endm
.macro RF_HLL k                     # RF[k] = (S_R F_L - S_L F_R + S_R S_L (U_R-U_L))/(S_R-S_L)
    movsd xmm6, [rbx + S_SR]
    mulsd xmm6, [rbx + S_FL0 + \k]
    movsd xmm7, [rbx + S_SL]
    mulsd xmm7, [rbx + S_FR0 + \k]
    subsd xmm6, xmm7
    movsd xmm8, [rbx + S_SR]
    mulsd xmm8, [rbx + S_SL]
    movsd xmm7, [rbx + S_UR0 + \k]
    subsd xmm7, [rbx + S_UL0 + \k]
    mulsd xmm8, xmm7
    addsd xmm6, xmm8
    divsd xmm6, [rbx + S_DH]
    movsd [rbx + S_RF0 + \k], xmm6
.endm
.macro RF_Z k
    movsd xmm6, [rip + LC_zero]
    movsd [rbx + S_RF0 + \k], xmm6
.endm

# ---- WENO reconstruction of one variable for one cell ----
# r9  : &q[7*(C+3)+v]          (current var of cell C)
# r10 : &qp[7*(C+1)+v]         (+ state slot)
# r11 : &qm[7*(C+1)+v]         (- state slot)
# xmm15 = f_C ; advances r9/r10/r11 by 8 bytes
.macro RECON_VAR
    movsd xmm0, [r9-112]
    movsd xmm1, [r9-56]
    movsd xmm2, [r9]
    movsd xmm3, [r9+56]
    movsd xmm4, [r9+112]
    # beta1
    movapd xmm5, xmm0
    subsd xmm5, xmm1
    subsd xmm5, xmm1
    addsd xmm5, xmm2
    movapd xmm6, xmm2
    addsd xmm6, xmm2
    addsd xmm6, xmm2
    movapd xmm7, xmm1
    addsd xmm7, xmm7
    addsd xmm7, xmm7
    subsd xmm6, xmm7
    addsd xmm6, xmm0
    mulsd xmm5, xmm5
    mulsd xmm6, xmm6
    mulsd xmm5, [rip+LC_b1312]
    mulsd xmm6, [rip+LC_quart]
    addsd xmm5, xmm6
    movapd xmm8, xmm5                       # beta1
    # beta2
    movapd xmm5, xmm1
    subsd xmm5, xmm2
    subsd xmm5, xmm2
    addsd xmm5, xmm3
    movapd xmm6, xmm1
    subsd xmm6, xmm3
    mulsd xmm5, xmm5
    mulsd xmm6, xmm6
    mulsd xmm5, [rip+LC_b1312]
    mulsd xmm6, [rip+LC_quart]
    addsd xmm5, xmm6
    movapd xmm9, xmm5                       # beta2
    # beta3
    movapd xmm5, xmm2
    subsd xmm5, xmm3
    subsd xmm5, xmm3
    addsd xmm5, xmm4
    movapd xmm6, xmm2
    addsd xmm6, xmm2
    addsd xmm6, xmm2
    movapd xmm7, xmm3
    addsd xmm7, xmm7
    addsd xmm7, xmm7
    subsd xmm6, xmm7
    addsd xmm6, xmm4
    mulsd xmm5, xmm5
    mulsd xmm6, xmm6
    mulsd xmm5, [rip+LC_b1312]
    mulsd xmm6, [rip+LC_quart]
    addsd xmm5, xmm6
    movapd xmm10, xmm5                      # beta3
    # tau5 = |beta1 - beta3|
    movapd xmm5, xmm8
    subsd xmm5, xmm10
    andpd xmm5, [rip+LC_cabs]
    movapd xmm11, xmm5                      # tau5
    # P1 -> xmm12
    movapd xmm12, xmm2
    mulsd xmm12, [rip+LC_e116]
    movapd xmm13, xmm1
    mulsd xmm13, [rip+LC_s76]
    subsd xmm12, xmm13
    movapd xmm13, xmm0
    mulsd xmm13, [rip+LC_third]
    addsd xmm12, xmm13
    # P2 -> xmm14
    movapd xmm14, xmm2
    mulsd xmm14, [rip+LC_f56]
    movapd xmm13, xmm1
    mulsd xmm13, [rip+LC_sixth]
    subsd xmm14, xmm13
    movapd xmm13, xmm3
    mulsd xmm13, [rip+LC_third]
    addsd xmm14, xmm13
    # P3 -> xmm5
    movapd xmm5, xmm2
    mulsd xmm5, [rip+LC_third]
    movapd xmm13, xmm3
    mulsd xmm13, [rip+LC_f56]
    addsd xmm5, xmm13
    movapd xmm13, xmm4
    mulsd xmm13, [rip+LC_sixth]
    subsd xmm5, xmm13
    # r_k = tau5/(beta_k + 1e-36)
    movapd xmm6, xmm8
    addsd xmm6, [rip+LC_eps36]
    divsd xmm6, xmm11
    movapd xmm7, xmm9
    addsd xmm7, [rip+LC_eps36]
    divsd xmm7, xmm11
    movapd xmm13, xmm10
    addsd xmm13, [rip+LC_eps36]
    divsd xmm13, xmm11
    # keep raw r_k for the minus weights
    movapd xmm8, xmm6
    movapd xmm9, xmm7
    movapd xmm10, xmm13
    # ---- q+ : omega_k = g+_k (1+r_k), sum g+ = 1
    mulsd xmm6, [rip+LC_gp1]
    mulsd xmm7, [rip+LC_gp2]
    mulsd xmm13, [rip+LC_gp3]
    movsd xmm11, [rip+LC_one]
    addsd xmm11, xmm6
    addsd xmm11, xmm7
    addsd xmm11, xmm13                      # den+
    mulsd xmm6, xmm12                       # r1' P1
    mulsd xmm7, xmm14                       # r2' P2
    mulsd xmm13, xmm5                       # r3' P3
    mulsd xmm12, [rip+LC_gp1]
    mulsd xmm14, [rip+LC_gp2]
    mulsd xmm5, [rip+LC_gp3]
    addsd xmm6, xmm7
    addsd xmm6, xmm13
    addsd xmm12, xmm14
    addsd xmm12, xmm5
    addsd xmm12, xmm6                       # num+
    divsd xmm12, xmm11
    mulsd xmm12, xmm15                      # * f_C
    movsd xmm11, [rip+LC_one]
    subsd xmm11, xmm15
    mulsd xmm11, xmm2                       # (1-f) q0
    addsd xmm11, xmm12                      # q+ candidate
    # ---- M1 -> xmm5
    movapd xmm5, xmm1
    mulsd xmm5, [rip+LC_f56]
    movapd xmm6, xmm0
    mulsd xmm6, [rip+LC_sixth]
    subsd xmm5, xmm6
    movapd xmm6, xmm2
    mulsd xmm6, [rip+LC_third]
    addsd xmm5, xmm6
    # ---- M2 -> xmm7
    movapd xmm7, xmm1
    mulsd xmm7, [rip+LC_third]
    movapd xmm6, xmm2
    mulsd xmm6, [rip+LC_f56]
    addsd xmm7, xmm6
    movapd xmm6, xmm3
    mulsd xmm6, [rip+LC_sixth]
    subsd xmm7, xmm6
    # ---- M3 -> xmm12
    movapd xmm12, xmm2
    mulsd xmm12, [rip+LC_e116]
    movapd xmm6, xmm3
    mulsd xmm6, [rip+LC_s76]
    subsd xmm12, xmm6
    movapd xmm6, xmm4
    mulsd xmm6, [rip+LC_third]
    addsd xmm12, xmm6
    # ---- q- : omega_k = g-_k (1+r_k), sum g- = 1
    mulsd xmm8, [rip+LC_gm1]
    mulsd xmm9, [rip+LC_gm2]
    mulsd xmm10, [rip+LC_gm3]
    movsd xmm14, [rip+LC_one]
    addsd xmm14, xmm8
    addsd xmm14, xmm9
    addsd xmm14, xmm10                      # den-
    mulsd xmm8, xmm5                        # r1' M1
    mulsd xmm9, xmm7                        # r2' M2
    mulsd xmm10, xmm12                      # r3' M3
    mulsd xmm5, [rip+LC_gm1]
    mulsd xmm7, [rip+LC_gm2]
    mulsd xmm12, [rip+LC_gm3]
    addsd xmm8, xmm9
    addsd xmm8, xmm10
    addsd xmm5, xmm7
    addsd xmm5, xmm12
    addsd xmm5, xmm8                        # num-
    divsd xmm5, xmm14
    mulsd xmm5, xmm15                       # * f_C
    movsd xmm14, [rip+LC_one]
    subsd xmm14, xmm15
    mulsd xmm14, xmm2                       # (1-f) q0
    addsd xmm5, xmm14                       # q- candidate
    # ---- limiter: if (q+ - q0)(q0 - q-) <= 0 both become q0
    movapd xmm6, xmm11
    subsd xmm6, xmm2
    movapd xmm7, xmm2
    subsd xmm7, xmm5
    mulsd xmm6, xmm7
    ucomisd xmm6, [rip+LC_zero]
    ja .LRK\@
    movsd [r10], xmm2
    movsd [r11], xmm2
    jmp .LRD\@
.LRK\@:
    movsd [r10], xmm11
    movsd [r11], xmm5
.LRD\@:
    add r9, 8
    add r10, 8
    add r11, 8
.endm

    .p2align 4
    .globl  ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r13
    push    r14
    push    r15
    sub     rsp, SCR_ALL
    mov     rbx, rsp                        # fixed-scratch base
    mov     [rbx + S_HYB], rcx
    movsd   [rbx + S_TINY], xmm0
    movsd   [rbx + S_SMD], xmm1
    movsd   [rbx + S_SPP], xmm2
    movsd   [rbx + S_CVS], xmm3
    # dynamic buffers: flt (n+2 doubles) | qp (7*(n+2)) | qm (7*(n+2))
    lea     rax, [rdi + 2]
    imul    rax, rax, 120
    add     rax, 63
    and     rax, -64
    sub     rsp, rax
    mov     r12, rsp                        # flt base
    mov     r13, rdi
    add     r13, 2
    sal     r13, 3
    add     r13, r12                        # qp base
    mov     r14, rdi
    add     r14, 2
    imul    r14, r14, 56
    add     r14, r13                        # qm base

    # ================= flattening coefficients (cells -1..n) =================
    mov     rcx, rdi
    add     rcx, 2                          # n+2 cells
    lea     r9, [rsi + 112]                 # &q[7*(-1+3)] : cell C = -1, var 0
    mov     r10, r12
.Lflt:
    movsd   xmm0, [r9 + 88]                 # p_{C+1}
    subsd   xmm0, [r9 - 24]                 # p_{C-1}
    movapd  xmm1, xmm0
    andpd   xmm1, [rip + LC_cabs]           # d1
    movsd   xmm2, [r9 + 144]                # p_{C+2}
    subsd   xmm2, [r9 - 80]                 # p_{C-2}
    andpd   xmm2, [rip + LC_cabs]
    maxsd   xmm2, [rip + LC_eta]            # max(eta, |dp2|)
    movapd  xmm3, xmm1
    divsd   xmm3, xmm2                      # b
    movsd   xmm4, [rip + LC_085]
    subsd   xmm4, xmm3
    mulsd   xmm4, [rip + LC_ten]
    minsd   xmm4, [rip + LC_one]
    maxsd   xmm4, [rip + LC_zero]           # a
    movsd   xmm5, [r9 + 40]                 # gamma_C
    mulsd   xmm5, [r9 + 32]                 # * p_C
    divsd   xmm1, xmm5                      # Z = d1/(gamma*p)
    movsd   xmm5, [rip + LC_075]
    subsd   xmm5, xmm1
    mulsd   xmm5, [rip + LC_two]
    minsd   xmm5, [rip + LC_one]
    maxsd   xmm5, xmm4                      # max(a, min(1,(0.75-Z)/0.5))
    movsd   xmm6, [r9 + 64]                 # u_{C+1}
    ucomisd xmm6, [r9 + 8]                  # vs u_C
    jb      1f
    movsd   xmm5, [rip + LC_one]            # f = 1
1:
    movsd   [r10], xmm5
    add     r10, 8
    add     r9, 56
    dec     rcx
    jnz     .Lflt

    # ================= WENO reconstruction (cells -1..n, 7 vars) =============
    mov     rcx, rdi
    add     rcx, 2
    lea     r9, [rsi + 112]
    mov     r10, r13
    mov     r11, r14
    mov     rax, r12                        # f_C cursor
.Lrecon:
    movsd   xmm15, [rax]                    # f_C
    add     rax, 8
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    dec     rcx
    jnz     .Lrecon

    # ================= face loop (faces 0..n) ================================
    # r9 : qp slot for cell A = f-1 ; r10 : qm slot for cell B = f
    # rdx: shock cursor (shock[f], shock[f+1]) ; r11 : &q[7*(f+2)] ; r8 : flux
    mov     rcx, rdi
    add     rcx, 1                          # n+1 faces
    mov     r9, r13
    lea     r10, [r14 + 56]
    lea     r11, [rsi + 112]
.Lface:
    # left / right states with floors
    movsd   xmm0, [r9]
    maxsd   xmm0, [rbx + S_SMD]             # rho_L
    movsd   xmm1, [r9 + 8]                  # u_L
    movsd   xmm4, [r9 + 32]
    maxsd   xmm4, [rbx + S_SPP]             # p_L
    movsd   xmm2, [r10]
    maxsd   xmm2, [rbx + S_SMD]             # rho_R
    movsd   xmm3, [r10 + 8]                 # u_R
    movsd   xmm5, [r10 + 32]
    maxsd   xmm5, [rbx + S_SPP]             # p_R
    # zero-flux test: min of the four (all floored positive) < tiny
    movapd  xmm6, xmm0
    minsd   xmm6, xmm4
    minsd   xmm6, xmm2
    minsd   xmm6, xmm5
    ucomisd xmm6, [rbx + S_TINY]
    jb      .Lzfl
    # c_L, c_R
    movsd   xmm6, [r9 + 40]
    mulsd   xmm6, xmm4
    divsd   xmm6, xmm0
    sqrtsd  xmm6, xmm6                      # c_L
    movsd   xmm7, [r10 + 40]
    mulsd   xmm7, xmm5
    divsd   xmm7, xmm2
    sqrtsd  xmm7, xmm7                      # c_R
    # S_L, S_R
    movapd  xmm8, xmm1
    subsd   xmm8, xmm6
    movapd  xmm9, xmm3
    subsd   xmm9, xmm7
    minsd   xmm8, xmm9
    movsd   [rbx + S_SL], xmm8
    movapd  xmm9, xmm1
    addsd   xmm9, xmm6
    movapd  xmm8, xmm3
    addsd   xmm8, xmm7
    maxsd   xmm9, xmm8
    movsd   [rbx + S_SR], xmm9
    # E_L
    movsd   xmm10, [r9 + 48]
    movapd  xmm11, xmm1
    mulsd   xmm11, xmm1
    movsd   xmm12, [r9 + 16]
    mulsd   xmm12, xmm12
    addsd   xmm11, xmm12
    movsd   xmm12, [r9 + 24]
    mulsd   xmm12, xmm12
    addsd   xmm11, xmm12
    mulsd   xmm11, xmm0
    mulsd   xmm11, [rip + LC_half]
    addsd   xmm11, xmm10
    movsd   [rbx + S_EL], xmm11
    # E_R
    movsd   xmm10, [r10 + 48]
    movapd  xmm11, xmm3
    mulsd   xmm11, xmm3
    movsd   xmm12, [r10 + 16]
    mulsd   xmm12, xmm12
    addsd   xmm11, xmm12
    movsd   xmm12, [r10 + 24]
    mulsd   xmm12, xmm12
    addsd   xmm11, xmm12
    mulsd   xmm11, xmm2
    mulsd   xmm11, [rip + LC_half]
    addsd   xmm11, xmm10
    movsd   [rbx + S_ER], xmm11
    # N_L, N_R
    movsd   xmm10, [rbx + S_SL]
    subsd   xmm10, xmm1
    movsd   [rbx + S_NL], xmm10
    movsd   xmm11, [rbx + S_SR]
    subsd   xmm11, xmm3
    movsd   [rbx + S_NR], xmm11
    # den = rho_R N_R - rho_L N_L
    movapd  xmm12, xmm2
    mulsd   xmm12, xmm11
    movapd  xmm13, xmm0
    mulsd   xmm13, xmm10
    movapd  xmm14, xmm12
    subsd   xmm14, xmm13
    # q* = (rho_R u_R N_R - rho_L u_L N_L + p_L - p_R) / den
    mulsd   xmm12, xmm3
    mulsd   xmm13, xmm1
    subsd   xmm12, xmm13
    addsd   xmm12, xmm4
    subsd   xmm12, xmm5
    divsd   xmm12, xmm14
    movsd   [rbx + S_QS], xmm12
    # denH = S_R - S_L
    movsd   xmm13, [rbx + S_SR]
    subsd   xmm13, [rbx + S_SL]
    movsd   [rbx + S_DH], xmm13
    # D_L, D_R
    movsd   xmm14, [rbx + S_SL]
    subsd   xmm14, xmm12
    movsd   [rbx + S_DL], xmm14
    movsd   xmm14, [rbx + S_SR]
    subsd   xmm14, xmm12
    movsd   [rbx + S_DR], xmm14
    # p* = rho_L N_L (q* - u_L) + p_L
    mulsd   xmm10, xmm0
    movapd  xmm14, xmm12
    subsd   xmm14, xmm1
    mulsd   xmm10, xmm14
    addsd   xmm10, xmm4
    movsd   [rbx + S_PS], xmm10
    # F_L
    movapd  xmm15, xmm0
    mulsd   xmm15, xmm1
    movsd   [rbx + S_FL0], xmm15
    mulsd   xmm15, xmm1
    addsd   xmm15, xmm4
    movsd   [rbx + S_FL1], xmm15
    movsd   xmm15, [rbx + S_FL0]
    mulsd   xmm15, [r9 + 16]
    movsd   [rbx + S_FL2], xmm15
    movsd   xmm15, [rbx + S_FL0]
    mulsd   xmm15, [r9 + 24]
    movsd   [rbx + S_FL3], xmm15
    movsd   xmm15, [rbx + S_EL]
    addsd   xmm15, xmm4
    mulsd   xmm15, xmm1
    movsd   [rbx + S_FL4], xmm15
    # F_R
    movapd  xmm15, xmm2
    mulsd   xmm15, xmm3
    movsd   [rbx + S_FR0], xmm15
    mulsd   xmm15, xmm3
    addsd   xmm15, xmm5
    movsd   [rbx + S_FR1], xmm15
    movsd   xmm15, [rbx + S_FR0]
    mulsd   xmm15, [r10 + 16]
    movsd   [rbx + S_FR2], xmm15
    movsd   xmm15, [rbx + S_FR0]
    mulsd   xmm15, [r10 + 24]
    movsd   [rbx + S_FR3], xmm15
    movsd   xmm15, [rbx + S_ER]
    addsd   xmm15, xmm5
    mulsd   xmm15, xmm3
    movsd   [rbx + S_FR4], xmm15
    # U_L
    movsd   [rbx + S_UL0], xmm0
    movapd  xmm15, xmm0
    mulsd   xmm15, xmm1
    movsd   [rbx + S_UL1], xmm15
    movsd   xmm15, xmm0
    mulsd   xmm15, [r9 + 16]
    movsd   [rbx + S_UL2], xmm15
    movsd   xmm15, xmm0
    mulsd   xmm15, [r9 + 24]
    movsd   [rbx + S_UL3], xmm15
    movsd   xmm15, [rbx + S_EL]
    movsd   [rbx + S_UL4], xmm15
    # U_R
    movsd   [rbx + S_UR0], xmm2
    movapd  xmm15, xmm2
    mulsd   xmm15, xmm3
    movsd   [rbx + S_UR1], xmm15
    movsd   xmm15, xmm2
    mulsd   xmm15, [r10 + 16]
    movsd   [rbx + S_UR2], xmm15
    movsd   xmm15, xmm2
    mulsd   xmm15, [r10 + 24]
    movsd   [rbx + S_UR3], xmm15
    movsd   xmm15, [rbx + S_ER]
    movsd   [rbx + S_UR4], xmm15
    # U*_L
    movsd   xmm15, [rbx + S_DL]
    movapd  xmm14, xmm0
    mulsd   xmm14, [rbx + S_NL]
    divsd   xmm14, xmm15
    movsd   [rbx + S_XL0], xmm14
    movsd   xmm15, [rbx + S_QS]
    mulsd   xmm15, xmm14
    movsd   [rbx + S_XL1], xmm15
    movsd   xmm15, [r9 + 16]
    mulsd   xmm15, xmm14
    movsd   [rbx + S_XL2], xmm15
    movsd   xmm15, [r9 + 24]
    mulsd   xmm15, xmm14
    movsd   [rbx + S_XL3], xmm15
    movsd   xmm15, [rbx + S_EL]
    mulsd   xmm15, [rbx + S_NL]
    movapd  xmm13, [rbx + S_PS]
    mulsd   xmm13, [rbx + S_QS]
    addsd   xmm15, xmm13
    movapd  xmm13, xmm4
    mulsd   xmm13, xmm1
    subsd   xmm15, xmm13
    divsd   xmm15, [rbx + S_DL]
    movsd   [rbx + S_XL4], xmm15
    # U*_R
    movsd   xmm15, [rbx + S_DR]
    movapd  xmm14, xmm2
    mulsd   xmm14, [rbx + S_NR]
    divsd   xmm14, xmm15
    movsd   [rbx + S_XR0], xmm14
    movsd   xmm15, [rbx + S_QS]
    mulsd   xmm15, xmm14
    movsd   [rbx + S_XR1], xmm15
    movsd   xmm15, [r10 + 16]
    mulsd   xmm15, xmm14
    movsd   [rbx + S_XR2], xmm15
    movsd   xmm15, [r10 + 24]
    mulsd   xmm15, xmm14
    movsd   [rbx + S_XR3], xmm15
    movsd   xmm15, [rbx + S_ER]
    mulsd   xmm15, [rbx + S_NR]
    movapd  xmm13, [rbx + S_PS]
    mulsd   xmm13, [rbx + S_QS]
    addsd   xmm15, xmm13
    movapd  xmm13, xmm5
    mulsd   xmm13, xmm3
    subsd   xmm15, xmm13
    divsd   xmm15, [rbx + S_DR]
    movsd   [rbx + S_XR4], xmm15
    # ---- choose variant
    mov     rax, [rbx + S_HYB]
    test    rax, rax
    jz      .Lhllc
    mov     rax, [rdx]                      # shock (cell A)
    or      rax, [rdx + 8]                  # shock (cell B)
    jz      .Lhllc
    # hybrid + shock : left / right / HLL average
    movsd   xmm6, [rbx + S_SL]
    ucomisd xmm6, [rip + LC_zero]
    ja      .Lcfl
    movsd   xmm6, [rbx + S_SR]
    ucomisd xmm6, [rip + LC_zero]
    jb      .Lcfr
    RF_HLL 0
    RF_HLL 8
    RF_HLL 16
    RF_HLL 24
    RF_HLL 32
    jmp     .Lvisc
.Lhllc:
    movsd   xmm6, [rbx + S_SL]
    ucomisd xmm6, [rip + LC_zero]
    jae     .Lcfl                           # S_L >= 0
    movsd   xmm6, [rbx + S_QS]
    ucomisd xmm6, [rip + LC_zero]
    jae     .Lstl                           # S_L < 0, q* >= 0
    movsd   xmm6, [rbx + S_SR]
    ucomisd xmm6, [rip + LC_zero]
    jae     .Lstr                           # S_L < 0, q* < 0, S_R >= 0
    jmp     .Lcfr
.Lcfl:
    RF_CP_A 0
    RF_CP_A 8
    RF_CP_A 16
    RF_CP_A 24
    RF_CP_A 32
    jmp     .Lvisc
.Lcfr:
    RF_CP_B 0
    RF_CP_B 8
    RF_CP_B 16
    RF_CP_B 24
    RF_CP_B 32
    jmp     .Lvisc
.Lstl:
    RF_ST_L 0
    RF_ST_L 8
    RF_ST_L 16
    RF_ST_L 24
    RF_ST_L 32
    jmp     .Lvisc
.Lstr:
    RF_ST_R 0
    RF_ST_R 8
    RF_ST_R 16
    RF_ST_R 24
    RF_ST_R 32
    jmp     .Lvisc
.Lzfl:
    RF_Z 0
    RF_Z 8
    RF_Z 16
    RF_Z 24
    RF_Z 32
.Lvisc:
    # artificial viscosity from unreconstructed cells A=[r11], B=[r11+56]
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   xmm0, [r11 + 8]
    subsd   xmm0, [r11 + 64]
    movsd   xmm1, [rip + LC_zero]
    maxsd   xmm0, xmm1
    mulsd   xmm0, [rbx + S_CVS]
    # E_A = 0.5 rho_A |u_A|^2 + eps_A
    movsd   xmm1, [r11 + 8]
    mulsd   xmm1, xmm1
    movsd   xmm2, [r11 + 16]
    mulsd   xmm2, xmm2
    addsd   xmm1, xmm2
    movsd   xmm2, [r11 + 24]
    mulsd   xmm2, xmm2
    addsd   xmm1, xmm2
    mulsd   xmm1, [r11]
    mulsd   xmm1, [rip + LC_half]
    addsd   xmm1, [r11 + 48]
    # E_B = 0.5 rho_B |u_B|^2 + eps_B
    movsd   xmm2, [r11 + 64]
    mulsd   xmm2, xmm2
    movsd   xmm3, [r11 + 72]
    mulsd   xmm3, xmm3
    addsd   xmm2, xmm3
    movsd   xmm3, [r11 + 80]
    mulsd   xmm3, xmm3
    addsd   xmm2, xmm3
    mulsd   xmm2, [r11 + 56]
    mulsd   xmm2, [rip + LC_half]
    addsd   xmm2, [r11 + 104]
    # nu * (W_A - W_B)
    movsd   xmm3, [r11]
    subsd   xmm3, [r11 + 56]
    mulsd   xmm3, xmm0
    movsd   [rbx + S_W0], xmm3
    movsd   xmm3, [r11]
    mulsd   xmm3, [r11 + 8]
    movsd   xmm4, [r11 + 56]
    mulsd   xmm4, [r11 + 64]
    subsd   xmm3, xmm4
    mulsd   xmm3, xmm0
    movsd   [rbx + S_W1], xmm3
    movsd   xmm3, [r11]
    mulsd   xmm3, [r11 + 16]
    movsd   xmm4, [r11 + 56]
    mulsd   xmm4, [r11 + 72]
    subsd   xmm3, xmm4
    mulsd   xmm3, xmm0
    movsd   [rbx + S_W2], xmm3
    movsd   xmm3, [r11]
    mulsd   xmm3, [r11 + 24]
    movsd   xmm4, [r11 + 56]
    mulsd   xmm4, [r11 + 80]
    subsd   xmm3, xmm4
    mulsd   xmm3, xmm0
    movsd   [rbx + S_W3], xmm3
    subsd   xmm1, xmm2
    mulsd   xmm1, xmm0
    movsd   [rbx + S_W4], xmm1
    # flux = F^R + nu (W_A - W_B)
    movsd   xmm1, [rbx + S_RF0]
    addsd   xmm1, [rbx + S_W0]
    movsd   [r8], xmm1
    movsd   xmm1, [rbx + S_RF1]
    addsd   xmm1, [rbx + S_W1]
    movsd   [r8 + 8], xmm1
    movsd   xmm1, [rbx + S_RF2]
    addsd   xmm1, [rbx + S_W2]
    movsd   [r8 + 16], xmm1
    movsd   xmm1, [rbx + S_RF3]
    addsd   xmm1, [rbx + S_W3]
    movsd   [r8 + 24], xmm1
    movsd   xmm1, [rbx + S_RF4]
    addsd   xmm1, [rbx + S_W4]
    movsd   [r8 + 32], xmm1
    add     r8, 40
    add     r9, 56
    add     r10, 56
    add     rdx, 8
    add     r11, 56
    dec     rcx
    jnz     .Lface
    # ================= epilogue =================
    lea     rsp, [rbx + SCR_ALL]
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    pop     rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

    .section .note.GNU-stack,"",@progbits
