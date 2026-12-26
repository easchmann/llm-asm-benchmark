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
    .quad 0x3ff1555555555555        # 13/12
LC_quart:
    .double 0.25
LC_third:
    .quad 0x3fd5555555555555        # 1/3
LC_sixth:
    .quad 0x3fc5555555555555        # 1/6
LC_f56:
    .quad 0x3feaaaaaaaaaaaab        # 5/6
LC_s76:
    .quad 0x3ff2aaaaaaaaaaab        # 7/6
LC_e116:
    .quad 0x3ffd555555555555        # 11/6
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
# ---- offsets in fixed stack scratch (base = %rbx) ----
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
    movsd   S_FL0+\k(%rbx), %xmm6
    movsd   %xmm6, S_RF0+\k(%rbx)
.endm
.macro RF_CP_B k                    # RF[k] = F_R[k]
    movsd   S_FR0+\k(%rbx), %xmm6
    movsd   %xmm6, S_RF0+\k(%rbx)
.endm
.macro RF_ST_L k                    # RF[k] = F_L[k] + S_L*(U*_L[k] - U_L[k])
    movsd   S_FL0+\k(%rbx), %xmm6
    movsd   S_XL0+\k(%rbx), %xmm7
    subsd   S_UL0+\k(%rbx), %xmm7
    mulsd   S_SL(%rbx), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, S_RF0+\k(%rbx)
.endm
.macro RF_ST_R k                    # RF[k] = F_R[k] + S_R*(U*_R[k] - U_R[k])
    movsd   S_FR0+\k(%rbx), %xmm6
    movsd   S_XR0+\k(%rbx), %xmm7
    subsd   S_UR0+\k(%rbx), %xmm7
    mulsd   S_SR(%rbx), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, S_RF0+\k(%rbx)
.endm
.macro RF_HLL k                     # RF[k] = (S_R F_L - S_L F_R + S_R S_L (U_R-U_L))/(S_R-S_L)
    movsd   S_SR(%rbx), %xmm6
    mulsd   S_FL0+\k(%rbx), %xmm6
    movsd   S_SL(%rbx), %xmm7
    mulsd   S_FR0+\k(%rbx), %xmm7
    subsd   %xmm7, %xmm6
    movsd   S_SR(%rbx), %xmm8
    mulsd   S_SL(%rbx), %xmm8
    movsd   S_UR0+\k(%rbx), %xmm7
    subsd   S_UL0+\k(%rbx), %xmm7
    mulsd   %xmm8, %xmm7
    addsd   %xmm7, %xmm6
    divsd   S_DH(%rbx), %xmm6
    movsd   %xmm6, S_RF0+\k(%rbx)
.endm
.macro RF_Z k
    movsd   LC_zero(%rip), %xmm6
    movsd   %xmm6, S_RF0+\k(%rbx)
.endm

# ---- WENO reconstruction of one variable for one cell ----
# %r9  : &q[7*(C+3)+v]          (current var of cell C)
# %r10 : &qp[7*(C+1)+v]         (+ state slot)
# %r11 : &qm[7*(C+1)+v]         (- state slot)
# %xmm15 = f_C ; advances %r9/%r10/%r11 by 8 bytes
.macro RECON_VAR
    movsd   -112(%r9), %xmm0
    movsd   -56(%r9), %xmm1
    movsd   (%r9), %xmm2
    movsd   56(%r9), %xmm3
    movsd   112(%r9), %xmm4
    # beta1
    movapd  %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    movapd  %xmm1, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm0, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   LC_b1312(%rip), %xmm5
    mulsd   LC_quart(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm8                    # beta1
    # beta2
    movapd  %xmm1, %xmm5
    subsd   %xmm2, %xmm5
    subsd   %xmm2, %xmm5
    addsd   %xmm3, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   LC_b1312(%rip), %xmm5
    mulsd   LC_quart(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm9                    # beta2
    # beta3
    movapd  %xmm2, %xmm5
    subsd   %xmm3, %xmm5
    subsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm5
    movapd  %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    addsd   %xmm2, %xmm6
    movapd  %xmm3, %xmm7
    addsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    mulsd   %xmm6, %xmm6
    mulsd   LC_b1312(%rip), %xmm5
    mulsd   LC_quart(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm5, %xmm10                   # beta3
    # tau5 = |beta1 - beta3|
    movapd  %xmm8, %xmm5
    subsd   %xmm10, %xmm5
    andpd   LC_cabs(%rip), %xmm5
    movapd  %xmm5, %xmm11                   # tau5
    # P1 -> xmm12
    movapd  %xmm2, %xmm12
    mulsd   LC_e116(%rip), %xmm12
    movapd  %xmm1, %xmm13
    mulsd   LC_s76(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movapd  %xmm0, %xmm13
    mulsd   LC_third(%rip), %xmm13
    addsd   %xmm13, %xmm12
    # P2 -> xmm14
    movapd  %xmm2, %xmm14
    mulsd   LC_f56(%rip), %xmm14
    movapd  %xmm1, %xmm13
    mulsd   LC_sixth(%rip), %xmm13
    subsd   %xmm13, %xmm14
    movapd  %xmm3, %xmm13
    mulsd   LC_third(%rip), %xmm13
    addsd   %xmm13, %xmm14
    # P3 -> xmm5
    movapd  %xmm2, %xmm5
    mulsd   LC_third(%rip), %xmm5
    movapd  %xmm3, %xmm13
    mulsd   LC_f56(%rip), %xmm13
    addsd   %xmm13, %xmm5
    movapd  %xmm4, %xmm13
    mulsd   LC_sixth(%rip), %xmm13
    subsd   %xmm13, %xmm5
    # r1 = tau5/(beta1 + 1e-36)
    movapd  %xmm8, %xmm7
    addsd   LC_eps36(%rip), %xmm7
    movapd  %xmm11, %xmm6
    divsd   %xmm7, %xmm6
    # r2 = tau5/(beta2 + 1e-36)
    movapd  %xmm9, %xmm7
    addsd   LC_eps36(%rip), %xmm7
    movapd  %xmm11, %xmm8
    divsd   %xmm7, %xmm8
    # r3 = tau5/(beta3 + 1e-36)
    movapd  %xmm10, %xmm7
    addsd   LC_eps36(%rip), %xmm7
    movapd  %xmm11, %xmm9
    divsd   %xmm7, %xmm9
    # ---- q+ : omega_k = g+_k (1+r_k), sum g+ = 1
    movsd   LC_one(%rip), %xmm11
    movapd  %xmm6, %xmm7
    mulsd   LC_gp1(%rip), %xmm7
    addsd   %xmm7, %xmm11
    movapd  %xmm8, %xmm7
    mulsd   LC_gp2(%rip), %xmm7
    addsd   %xmm7, %xmm11
    movapd  %xmm9, %xmm7
    mulsd   LC_gp3(%rip), %xmm7
    addsd   %xmm7, %xmm11                   # den+
    movapd  %xmm12, %xmm10
    mulsd   LC_gp1(%rip), %xmm10
    movapd  %xmm14, %xmm7
    mulsd   LC_gp2(%rip), %xmm7
    addsd   %xmm7, %xmm10
    movapd  %xmm5, %xmm7
    mulsd   LC_gp3(%rip), %xmm7
    addsd   %xmm7, %xmm10                   # sum g+ P
    movapd  %xmm6, %xmm7
    mulsd   LC_gp1(%rip), %xmm7
    mulsd   %xmm12, %xmm7
    addsd   %xmm7, %xmm10
    movapd  %xmm8, %xmm7
    mulsd   LC_gp2(%rip), %xmm7
    mulsd   %xmm14, %xmm7
    addsd   %xmm7, %xmm10
    movapd  %xmm9, %xmm7
    mulsd   LC_gp3(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm10                   # num+
    divsd   %xmm11, %xmm10
    mulsd   %xmm15, %xmm10                  # * f_C
    movsd   LC_one(%rip), %xmm11
    subsd   %xmm15, %xmm11
    mulsd   %xmm2, %xmm11                   # (1-f) q0
    addsd   %xmm11, %xmm10                  # q+ candidate
    # ---- M1 -> xmm5
    movapd  %xmm1, %xmm5
    mulsd   LC_f56(%rip), %xmm5
    movapd  %xmm0, %xmm12
    mulsd   LC_sixth(%rip), %xmm12
    subsd   %xmm12, %xmm5
    movapd  %xmm2, %xmm12
    mulsd   LC_third(%rip), %xmm12
    addsd   %xmm12, %xmm5
    # ---- M2 -> xmm7
    movapd  %xmm1, %xmm7
    mulsd   LC_third(%rip), %xmm7
    movapd  %xmm2, %xmm12
    mulsd   LC_f56(%rip), %xmm12
    addsd   %xmm12, %xmm7
    movapd  %xmm3, %xmm12
    mulsd   LC_sixth(%rip), %xmm12
    subsd   %xmm12, %xmm7
    # ---- M3 -> xmm14
    movapd  %xmm2, %xmm14
    mulsd   LC_e116(%rip), %xmm14
    movapd  %xmm3, %xmm12
    mulsd   LC_s76(%rip), %xmm12
    subsd   %xmm12, %xmm14
    movapd  %xmm4, %xmm12
    mulsd   LC_third(%rip), %xmm12
    addsd   %xmm12, %xmm14
    # ---- q- : omega_k = g-_k (1+r_k), sum g- = 1
    movsd   LC_one(%rip), %xmm11
    movapd  %xmm6, %xmm13
    mulsd   LC_gm1(%rip), %xmm13
    addsd   %xmm13, %xmm11
    movapd  %xmm8, %xmm13
    mulsd   LC_gm2(%rip), %xmm13
    addsd   %xmm13, %xmm11
    movapd  %xmm9, %xmm13
    mulsd   LC_gm3(%rip), %xmm13
    addsd   %xmm13, %xmm11                  # den-
    movapd  %xmm5, %xmm12
    mulsd   LC_gm1(%rip), %xmm12
    movapd  %xmm6, %xmm13
    mulsd   LC_gm1(%rip), %xmm13
    mulsd   %xmm5, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm7, %xmm13
    mulsd   LC_gm2(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm8, %xmm13
    mulsd   LC_gm2(%rip), %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm14, %xmm13
    mulsd   LC_gm3(%rip), %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm9, %xmm13
    mulsd   LC_gm3(%rip), %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12                  # num-
    divsd   %xmm11, %xmm12
    mulsd   %xmm15, %xmm12                  # * f_C
    movsd   LC_one(%rip), %xmm11
    subsd   %xmm15, %xmm11
    mulsd   %xmm2, %xmm11                   # (1-f) q0
    addsd   %xmm11, %xmm12                  # q- candidate
    # ---- limiter: if (q+ - q0)(q0 - q-) <= 0 both become q0
    movapd  %xmm10, %xmm13
    subsd   %xmm2, %xmm13                   # q+ - q0
    movapd  %xmm2, %xmm7
    subsd   %xmm12, %xmm7                   # q0 - q-
    mulsd   %xmm13, %xmm7
    ucomisd LC_zero(%rip), %xmm7
    ja      .LRK\@
    movsd   %xmm2, (%r10)
    movsd   %xmm2, (%r11)
    jmp     .LRD\@
.LRK\@:
    movsd   %xmm10, (%r10)
    movsd   %xmm12, (%r11)
.LRD\@:
    addq    $8, %r9
    addq    $8, %r10
    addq    $8, %r11
.endm

    .p2align 4
    .globl  ni_faceflux
    .type   ni_faceflux, @function
ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $SCR_ALL, %rsp
    mov     %rsp, %rbx                      # fixed-scratch base
    movq    %rcx, S_HYB(%rbx)
    movsd   %xmm0, S_TINY(%rbx)
    movsd   %xmm1, S_SMD(%rbx)
    movsd   %xmm2, S_SPP(%rbx)
    movsd   %xmm3, S_CVS(%rbx)
    # dynamic buffers: flt (n+2 doubles) | qp (7*(n+2)) | qm (7*(n+2))
    leaq    2(%rdi), %rax
    imulq   $120, %rax, %rax
    addq    $63, %rax
    andq    $-64, %rax
    subq    %rax, %rsp
    mov     %rsp, %r12                      # flt base
    mov     %rdi, %r13
    addq    $2, %r13
    salq    $3, %r13
    addq    %r12, %r13                      # qp base
    mov     %rdi, %r14
    addq    $2, %r14
    imulq   $56, %r14, %r14
    addq    %r13, %r14                      # qm base

    # ================= flattening coefficients (cells -1..n) =================
    mov     %rdi, %rcx
    addq    $2, %rcx                        # n+2 cells
    leaq    112(%rsi), %r9                  # &q[7*(-1+3)] : cell C = -1, var 0
    mov     %r12, %r10
.Lflt:
    movsd   88(%r9), %xmm0                  # p_{C+1}
    subsd   -24(%r9), %xmm0                 # - p_{C-1}
    movapd  %xmm0, %xmm1
    andpd   LC_cabs(%rip), %xmm1            # Delta p
    movsd   144(%r9), %xmm2                 # p_{C+2}
    subsd   -80(%r9), %xmm2                 # - p_{C-2}
    andpd   LC_cabs(%rip), %xmm2
    maxsd   LC_eta(%rip), %xmm2             # max(eta, |dp2|)
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3                    # b
    movsd   LC_085(%rip), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   LC_ten(%rip), %xmm4
    minsd   LC_one(%rip), %xmm4
    maxsd   LC_zero(%rip), %xmm4            # a
    movsd   40(%r9), %xmm5                  # gamma_C
    mulsd   32(%r9), %xmm5                  # * p_C
    divsd   %xmm5, %xmm1                    # Z = dp/(gamma*p)
    movsd   LC_075(%rip), %xmm5
    subsd   %xmm1, %xmm5
    mulsd   LC_two(%rip), %xmm5
    minsd   LC_one(%rip), %xmm5
    maxsd   %xmm4, %xmm5                    # max(a, min(1,(0.75-Z)/0.5))
    movsd   64(%r9), %xmm6                  # u_{C+1}
    ucomisd 8(%r9), %xmm6                   # vs u_C
    jb      .Lfltkeep
    movsd   LC_one(%rip), %xmm5             # f = 1
.Lfltkeep:
    movsd   %xmm5, (%r10)
    addq    $8, %r10
    addq    $56, %r9
    decq    %rcx
    jnz     .Lflt

    # ================= WENO reconstruction (cells -1..n, 7 vars) =============
    mov     %rdi, %rcx
    addq    $2, %rcx
    leaq    112(%rsi), %r9
    mov     %r13, %r10
    mov     %r14, %r11
    mov     %r12, %rax                      # f_C cursor
.Lrecon:
    movsd   (%rax), %xmm15                  # f_C
    addq    $8, %rax
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    RECON_VAR
    decq    %rcx
    jnz     .Lrecon

    # ================= face loop (faces 0..n) ================================
    # %r9 : qp slot for cell A = f-1 ; %r10 : qm slot for cell B = f
    # %rdx: shock cursor ; %r11 : &q[7*(f+2)] ; %r8 : flux
    mov     %rdi, %rcx
    addq    $1, %rcx                        # n+1 faces
    mov     %r13, %r9
    leaq    56(%r14), %r10
    leaq    112(%rsi), %r11
.Lface:
    # left / right states with floors
    movsd   (%r9), %xmm0
    maxsd   S_SMD(%rbx), %xmm0              # rho_L
    movsd   8(%r9), %xmm1                   # u_L
    movsd   32(%r9), %xmm4
    maxsd   S_SPP(%rbx), %xmm4              # p_L
    movsd   (%r10), %xmm2
    maxsd   S_SMD(%rbx), %xmm2              # rho_R
    movsd   8(%r10), %xmm3                  # u_R
    movsd   32(%r10), %xmm5
    maxsd   S_SPP(%rbx), %xmm5              # p_R
    # zero-flux test: min of the four < tiny
    movapd  %xmm0, %xmm6
    minsd   %xmm4, %xmm6
    minsd   %xmm2, %xmm6
    minsd   %xmm5, %xmm6
    ucomisd S_TINY(%rbx), %xmm6
    jb      .Lzfl
    # c_L, c_R
    movsd   40(%r9), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6                    # c_L
    movsd   40(%r10), %xmm7
    mulsd   %xmm5, %xmm7
    divsd   %xmm2, %xmm7
    sqrtsd  %xmm7, %xmm7                    # c_R
    # S_L, S_R
    movapd  %xmm1, %xmm8                    # u_L
    subsd   %xmm6, %xmm8                    # u_L - c_L
    movapd  %xmm3, %xmm9                    # u_R
    subsd   %xmm7, %xmm9                    # u_R - c_R
    minsd   %xmm9, %xmm8
    movsd   %xmm8, S_SL(%rbx)
    movapd  %xmm1, %xmm9
    addsd   %xmm6, %xmm9                    # u_L + c_L
    movapd  %xmm3, %xmm8
    addsd   %xmm7, %xmm8
    maxsd   %xmm8, %xmm9
    movsd   %xmm9, S_SR(%rbx)
    # E_L
    movsd   48(%r9), %xmm10                 # eps_L
    movapd  %xmm1, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   16(%r9), %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    movsd   24(%r9), %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm0, %xmm11
    mulsd   LC_half(%rip), %xmm11
    addsd   %xmm10, %xmm11
    movsd   %xmm11, S_EL(%rbx)
    # E_R
    movsd   48(%r10), %xmm10                # eps_R
    movapd  %xmm3, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   16(%r10), %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    movsd   24(%r10), %xmm12
    mulsd   %xmm12, %xmm12
    addsd   %xmm12, %xmm11
    mulsd   %xmm2, %xmm11
    mulsd   LC_half(%rip), %xmm11
    addsd   %xmm10, %xmm11
    movsd   %xmm11, S_ER(%rbx)
    # N_L, N_R
    movsd   S_SL(%rbx), %xmm10
    subsd   %xmm1, %xmm10                   # N_L = S_L - u_L
    movsd   %xmm10, S_NL(%rbx)
    movsd   S_SR(%rbx), %xmm11
    subsd   %xmm3, %xmm11                   # N_R = S_R - u_R
    movsd   %xmm11, S_NR(%rbx)
    # den = rho_R N_R - rho_L N_L
    movapd  %xmm2, %xmm12
    mulsd   %xmm11, %xmm12                  # rho_R N_R
    movapd  %xmm0, %xmm13
    mulsd   %xmm10, %xmm13                  # rho_L N_L
    movapd  %xmm12, %xmm14
    subsd   %xmm13, %xmm14
    # q* = (rho_R u_R N_R - rho_L u_L N_L + p_L - p_R) / den
    mulsd   %xmm3, %xmm12
    mulsd   %xmm1, %xmm13
    subsd   %xmm13, %xmm12
    addsd   %xmm4, %xmm12
    subsd   %xmm5, %xmm12
    divsd   %xmm14, %xmm12
    movsd   %xmm12, S_QS(%rbx)
    # denH = S_R - S_L
    movsd   S_SR(%rbx), %xmm13
    subsd   S_SL(%rbx), %xmm13
    movsd   %xmm13, S_DH(%rbx)
    # D_L, D_R
    movsd   S_SL(%rbx), %xmm14
    subsd   %xmm12, %xmm14
    movsd   %xmm14, S_DL(%rbx)
    movsd   S_SR(%rbx), %xmm14
    subsd   %xmm12, %xmm14
    movsd   %xmm14, S_DR(%rbx)
    # p* = rho_L N_L (q* - u_L) + p_L
    mulsd   %xmm0, %xmm10                   # rho_L N_L
    movapd  %xmm12, %xmm14
    subsd   %xmm1, %xmm14
    mulsd   %xmm10, %xmm14
    addsd   %xmm4, %xmm14
    movsd   %xmm14, S_PS(%rbx)
    # F_L
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, S_FL0(%rbx)
    mulsd   %xmm1, %xmm15
    addsd   %xmm4, %xmm15
    movsd   %xmm15, S_FL1(%rbx)
    movsd   S_FL0(%rbx), %xmm15
    mulsd   16(%r9), %xmm15
    movsd   %xmm15, S_FL2(%rbx)
    movsd   S_FL0(%rbx), %xmm15
    mulsd   24(%r9), %xmm15
    movsd   %xmm15, S_FL3(%rbx)
    movsd   S_EL(%rbx), %xmm15
    addsd   %xmm4, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, S_FL4(%rbx)
    # F_R
    movapd  %xmm2, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, S_FR0(%rbx)
    mulsd   %xmm3, %xmm15
    addsd   %xmm5, %xmm15
    movsd   %xmm15, S_FR1(%rbx)
    movsd   S_FR0(%rbx), %xmm15
    mulsd   16(%r10), %xmm15
    movsd   %xmm15, S_FR2(%rbx)
    movsd   S_FR0(%rbx), %xmm15
    mulsd   24(%r10), %xmm15
    movsd   %xmm15, S_FR3(%rbx)
    movsd   S_ER(%rbx), %xmm15
    addsd   %xmm5, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, S_FR4(%rbx)
    # U_L
    movsd   %xmm0, S_UL0(%rbx)
    movapd  %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm15, S_UL1(%rbx)
    movapd  %xmm0, %xmm15
    mulsd   16(%r9), %xmm15
    movsd   %xmm15, S_UL2(%rbx)
    movapd  %xmm0, %xmm15
    mulsd   24(%r9), %xmm15
    movsd   %xmm15, S_UL3(%rbx)
    movsd   S_EL(%rbx), %xmm15
    movsd   %xmm15, S_UL4(%rbx)
    # U_R
    movsd   %xmm2, S_UR0(%rbx)
    movapd  %xmm2, %xmm15
    mulsd   %xmm3, %xmm15
    movsd   %xmm15, S_UR1(%rbx)
    movapd  %xmm2, %xmm15
    mulsd   16(%r10), %xmm15
    movsd   %xmm15, S_UR2(%rbx)
    movapd  %xmm2, %xmm15
    mulsd   24(%r10), %xmm15
    movsd   %xmm15, S_UR3(%rbx)
    movsd   S_ER(%rbx), %xmm15
    movsd   %xmm15, S_UR4(%rbx)
    # U*_L
    movsd   S_DL(%rbx), %xmm15
    movapd  %xmm0, %xmm14
    mulsd   S_NL(%rbx), %xmm14
    divsd   %xmm15, %xmm14
    movsd   %xmm14, S_XL0(%rbx)
    movsd   S_QS(%rbx), %xmm15
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, S_XL1(%rbx)
    movsd   16(%r9), %xmm15
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, S_XL2(%rbx)
    movsd   24(%r9), %xmm15
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, S_XL3(%rbx)
    movsd   S_EL(%rbx), %xmm15
    mulsd   S_NL(%rbx), %xmm15
    movsd   S_PS(%rbx), %xmm13
    mulsd   S_QS(%rbx), %xmm13
    addsd   %xmm13, %xmm15
    movapd  %xmm4, %xmm13
    mulsd   %xmm1, %xmm13
    subsd   %xmm13, %xmm15
    divsd   S_DL(%rbx), %xmm15
    movsd   %xmm15, S_XL4(%rbx)
    # U*_R
    movsd   S_DR(%rbx), %xmm15
    movapd  %xmm2, %xmm14
    mulsd   S_NR(%rbx), %xmm14
    divsd   %xmm15, %xmm14
    movsd   %xmm14, S_XR0(%rbx)
    movsd   S_QS(%rbx), %xmm15
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, S_XR1(%rbx)
    movsd   16(%r10), %xmm15
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, S_XR2(%rbx)
    movsd   24(%r10), %xmm15
    mulsd   %xmm14, %xmm15
    movsd   %xmm15, S_XR3(%rbx)
    movsd   S_ER(%rbx), %xmm15
    mulsd   S_NR(%rbx), %xmm15
    movsd   S_PS(%rbx), %xmm13
    mulsd   S_QS(%rbx), %xmm13
    addsd   %xmm13, %xmm15
    movapd  %xmm5, %xmm13
    mulsd   %xmm3, %xmm13
    subsd   %xmm13, %xmm15
    divsd   S_DR(%rbx), %xmm15
    movsd   %xmm15, S_XR4(%rbx)
    # ---- choose variant
    movq    S_HYB(%rbx), %rax
    testq   %rax, %rax
    jz      .Lhllc
    movq    (%rdx), %rax                    # shock (cell A)
    orq     8(%rdx), %rax                   # shock (cell B)
    jz      .Lhllc
    # hybrid + shock : left / right / HLL average
    movsd   S_SL(%rbx), %xmm6
    ucomisd LC_zero(%rip), %xmm6
    ja      .Lcfl
    movsd   S_SR(%rbx), %xmm6
    ucomisd LC_zero(%rip), %xmm6
    jb      .Lcfr
    RF_HLL  0
    RF_HLL  8
    RF_HLL  16
    RF_HLL  24
    RF_HLL  32
    jmp     .Lvisc
.Lhllc:
    movsd   S_SL(%rbx), %xmm6
    ucomisd LC_zero(%rip), %xmm6
    jae     .Lcfl                           # S_L >= 0
    movsd   S_QS(%rbx), %xmm6
    ucomisd LC_zero(%rip), %xmm6
    jae     .Lstl                           # S_L < 0, q* >= 0
    movsd   S_SR(%rbx), %xmm6
    ucomisd LC_zero(%rip), %xmm6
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
    RF_Z    0
    RF_Z    8
    RF_Z    16
    RF_Z    24
    RF_Z    32
.Lvisc:
    # artificial viscosity from unreconstructed cells A=[r11], B=[r11+56]
    # nu = cvisc * max(u_A - u_B, 0)
    movsd   8(%r11), %xmm0
    subsd   64(%r11), %xmm0
    movsd   LC_zero(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    mulsd   S_CVS(%rbx), %xmm0
    # E_A = 0.5 rho_A |u_A|^2 + eps_A
    movsd   8(%r11), %xmm1
    mulsd   %xmm1, %xmm1
    movsd   16(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    movsd   24(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    mulsd   (%r11), %xmm1
    mulsd   LC_half(%rip), %xmm1
    addsd   48(%r11), %xmm1
    # E_B = 0.5 rho_B |u_B|^2 + eps_B
    movsd   64(%r11), %xmm2
    mulsd   %xmm2, %xmm2
    movsd   72(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    movsd   80(%r11), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm2
    mulsd   56(%r11), %xmm2
    mulsd   LC_half(%rip), %xmm2
    addsd   104(%r11), %xmm2
    # nu * (W_A - W_B)
    movsd   (%r11), %xmm3
    subsd   56(%r11), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, S_W0(%rbx)
    movsd   8(%r11), %xmm3
    mulsd   (%r11), %xmm3
    movsd   64(%r11), %xmm4
    mulsd   56(%r11), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, S_W1(%rbx)
    movsd   16(%r11), %xmm3
    mulsd   (%r11), %xmm3
    movsd   72(%r11), %xmm4
    mulsd   56(%r11), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, S_W2(%rbx)
    movsd   24(%r11), %xmm3
    mulsd   (%r11), %xmm3
    movsd   80(%r11), %xmm4
    mulsd   56(%r11), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, S_W3(%rbx)
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, S_W4(%rbx)
    # flux = F^R + nu (W_A - W_B)
    movsd   S_RF0(%rbx), %xmm1
    addsd   S_W0(%rbx), %xmm1
    movsd   %xmm1, (%r8)
    movsd   S_RF1(%rbx), %xmm1
    addsd   S_W1(%rbx), %xmm1
    movsd   %xmm1, 8(%r8)
    movsd   S_RF2(%rbx), %xmm1
    addsd   S_W2(%rbx), %xmm1
    movsd   %xmm1, 16(%r8)
    movsd   S_RF3(%rbx), %xmm1
    addsd   S_W3(%rbx), %xmm1
    movsd   %xmm1, 24(%r8)
    movsd   S_RF4(%rbx), %xmm1
    addsd   S_W4(%rbx), %xmm1
    movsd   %xmm1, 32(%r8)
    addq    $40, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $8, %rdx
    addq    $56, %r11
    decq    %rcx
    jnz     .Lface
    # ================= epilogue =================
    leaq    SCR_ALL(%rbx), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   ni_faceflux, .-ni_faceflux

    .section .note.GNU-stack,"",@progbits
