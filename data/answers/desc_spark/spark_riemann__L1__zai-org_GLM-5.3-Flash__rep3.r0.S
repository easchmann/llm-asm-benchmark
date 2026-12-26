# ---------------------------------------------------------------------------
# spark_riemann(n, qm, qp, shock, hybrid, tiny, flux)
#
# Approximate Riemann solver (HLLC, or HLLE for shock-flagged cells when
# hybrid != 0).  GNU assembler / AT&T syntax, x86-64 System V, Linux.
# Uses AVX (VEX encodings only; no AVX-512, no FMA).  Leaf function:
# makes no calls.
#
# Arguments:  rdi = n        rsi = qm      rdx = qp     rcx = shock
#             r8  = hybrid   xmm0 = tiny   r9  = flux
#
# Per-face state layout (offsets in bytes from state base):
#   0: rho   8: u   16: v   24: w   32: p   40: gamma   48: re
#
# For face f:  left  state = qp[7*f]      (right face of cell f-1)
#              right state = qm[7*f+7]    (left face of cell f)
#              shock[f], shock[f+1]       flags of cells f-1 and f
#              flux[5*f .. 5*f+4]         mass,momx,momy,momz,energy
# ---------------------------------------------------------------------------

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .text
    .globl  spark_riemann
    .type   spark_riemann, @function

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    lea     1(%rdi), %r13           # face loop counter = n+1
    mov     %r8, %rbp               # hybrid
    mov     %rsi, %r15
    addq    $56, %r15               # r15 -> right state of face f (qm + 7*(f+1))
    mov     %rdx, %r14              # r14 -> left  state of face f (qp + 7*f)
    mov     %rcx, %r12              # r12 -> shock[f]
    mov     %r9, %rbx               # rbx -> flux[5*f]
    subq    $200, %rsp
    vmovsd  %xmm0, 192(%rsp)        # save tiny
    # stack frame (register r14/r15 = state bases):
    #   16..48  F_L[0..4]      56..88   U_L[0..4]
    #   96..128 F_R[0..4]     136..168  U_R[0..4]
    #  192      tiny copy

.Lloop:
    # ---------------- reject if any of rho_L,rho_R,p_L,p_R in (0,tiny) ---
    vmovsd  192(%rsp), %xmm0        # tiny
    vxorpd  %xmm2, %xmm2, %xmm2     # 0.0
    vxorpd  %xmm5, %xmm5, %xmm5     # OR-accumulator
    vmovsd  (%r14), %xmm1           # rho_L
    vcmpltpd %xmm1, %xmm2, %xmm3    # 0 < rho_L
    vcmpltpd %xmm0, %xmm1, %xmm4    # rho_L < tiny
    vandpd  %xmm4, %xmm3, %xmm3
    vorpd   %xmm3, %xmm5, %xmm5
    vmovsd  (%r15), %xmm1           # rho_R
    vcmpltpd %xmm1, %xmm2, %xmm3
    vcmpltpd %xmm0, %xmm1, %xmm4
    vandpd  %xmm4, %xmm3, %xmm3
    vorpd   %xmm3, %xmm5, %xmm5
    vmovsd  32(%r14), %xmm1         # p_L
    vcmpltpd %xmm1, %xmm2, %xmm3
    vcmpltpd %xmm0, %xmm1, %xmm4
    vandpd  %xmm4, %xmm3, %xmm3
    vorpd   %xmm3, %xmm5, %xmm5
    vmovsd  32(%r15), %xmm1         # p_R
    vcmpltpd %xmm1, %xmm2, %xmm3
    vcmpltpd %xmm0, %xmm1, %xmm4
    vandpd  %xmm4, %xmm3, %xmm3
    vorpd   %xmm3, %xmm5, %xmm5
    vmovq   %xmm5, %rax
    testq   %rax, %rax
    jne     .Lzeroflux

    # ---------------- SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) ----
    vmovsd  8(%r14), %xmm0          # u_L
    vmovsd  40(%r14), %xmm1         # gamma_L
    vmovsd  32(%r14), %xmm2         # p_L
    vmulsd  %xmm2, %xmm1, %xmm1     # gamma_L * p_L
    vdivsd  (%r14), %xmm1, %xmm1    # / rho_L
    vsqrtsd %xmm1, %xmm1, %xmm1     # c_L
    vsubsd  %xmm1, %xmm0, %xmm2     # u_L - c_L
    vaddsd  %xmm1, %xmm0, %xmm1     # u_L + c_L
    vmovsd  8(%r15), %xmm3          # u_R
    vmovsd  40(%r15), %xmm4         # gamma_R
    vmovsd  32(%r15), %xmm5         # p_R
    vmulsd  %xmm5, %xmm4, %xmm4     # gamma_R * p_R
    vdivsd  (%r15), %xmm4, %xmm4    # / rho_R
    vsqrtsd %xmm4, %xmm4, %xmm4     # c_R
    vsubsd  %xmm4, %xmm3, %xmm5     # u_R - c_R
    vaddsd  %xmm4, %xmm3, %xmm4     # u_R + c_R
    vminsd  %xmm5, %xmm2, %xmm14    # SL   (kept in xmm14)
    vmaxsd  %xmm4, %xmm1, %xmm15    # SR   (kept in xmm15)

    # ---------------- U_L, F_L ------------------------------------------
    vmovsd  (%r14), %xmm0           # rho
    vmovsd  8(%r14), %xmm1          # u
    vmovsd  16(%r14), %xmm2         # v
    vmovsd  24(%r14), %xmm3         # w
    vmovsd  32(%r14), %xmm4         # p
    vmovsd  48(%r14), %xmm5         # re
    vmulsd  %xmm1, %xmm1, %xmm6     # u^2
    vmulsd  %xmm2, %xmm2, %xmm7     # v^2
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7     # w^2
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  .Lhalf(%rip), %xmm0, %xmm8   # 0.5*rho
    vmulsd  %xmm6, %xmm8, %xmm8     # * (u^2+v^2+w^2)
    vaddsd  %xmm5, %xmm8, %xmm8     # E
    vmovsd  %xmm0, 56(%rsp)         # U_L[0] = rho
    vmulsd  %xmm1, %xmm0, %xmm9     # rho*u
    vmovsd  %xmm9, 64(%rsp)         # U_L[1]
    vmovsd  %xmm9, 16(%rsp)         # F_L[0]
    vmulsd  %xmm1, %xmm9, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 24(%rsp)        # F_L[1]
    vmulsd  %xmm2, %xmm9, %xmm10
    vmovsd  %xmm10, 32(%rsp)        # F_L[2]
    vmulsd  %xmm3, %xmm9, %xmm10
    vmovsd  %xmm10, 40(%rsp)        # F_L[3]
    vmulsd  %xmm2, %xmm0, %xmm9
    vmovsd  %xmm9, 72(%rsp)         # U_L[2]
    vmulsd  %xmm3, %xmm0, %xmm9
    vmovsd  %xmm9, 80(%rsp)         # U_L[3]
    vmovsd  %xmm8, 88(%rsp)         # U_L[4] = E
    vaddsd  %xmm4, %xmm8, %xmm9     # E + p
    vmulsd  %xmm1, %xmm9, %xmm9
    vmovsd  %xmm9, 48(%rsp)         # F_L[4]

    # ---------------- U_R, F_R ------------------------------------------
    vmovsd  (%r15), %xmm0           # rho
    vmovsd  8(%r15), %xmm1          # u
    vmovsd  16(%r15), %xmm2         # v
    vmovsd  24(%r15), %xmm3         # w
    vmovsd  32(%r15), %xmm4         # p
    vmovsd  48(%r15), %xmm5         # re
    vmulsd  %xmm1, %xmm1, %xmm6
    vmulsd  %xmm2, %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  .Lhalf(%rip), %xmm0, %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm5, %xmm8, %xmm8     # E
    vmovsd  %xmm0, 136(%rsp)        # U_R[0] = rho
    vmulsd  %xmm1, %xmm0, %xmm9     # rho*u
    vmovsd  %xmm9, 144(%rsp)        # U_R[1]
    vmovsd  %xmm9, 96(%rsp)         # F_R[0]
    vmulsd  %xmm1, %xmm9, %xmm10
    vaddsd  %xmm4, %xmm10, %xmm10
    vmovsd  %xmm10, 104(%rsp)       # F_R[1]
    vmulsd  %xmm2, %xmm9, %xmm10
    vmovsd  %xmm10, 112(%rsp)       # F_R[2]
    vmulsd  %xmm3, %xmm9, %xmm10
    vmovsd  %xmm10, 120(%rsp)       # F_R[3]
    vmulsd  %xmm2, %xmm0, %xmm9
    vmovsd  %xmm9, 152(%rsp)        # U_R[2]
    vmulsd  %xmm3, %xmm0, %xmm9
    vmovsd  %xmm9, 160(%rsp)        # U_R[3]
    vmovsd  %xmm8, 168(%rsp)        # U_R[4] = E
    vaddsd  %xmm4, %xmm8, %xmm9     # E + p
    vmulsd  %xmm1, %xmm9, %xmm9
    vmovsd  %xmm9, 128(%rsp)        # F_R[4]

    # ---------------- solver selection ----------------------------------
    testq   %rbp, %rbp              # hybrid != 0 ?
    je      .Lhllc
    mov     (%r12), %rax            # shock[f] | shock[f+1]
    or      8(%r12), %rax
    jne     .Lhlle

.Lhllc:
    vxorpd  %xmm11, %xmm11, %xmm11
    vucomisd %xmm11, %xmm14         # SL >= 0 ? -> F = F_L
    jae     .LcopyFL

    # qs = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R)
    #      / (rho_R*(SR-u_R) - rho_L*(SL-u_L))
    # ps = rho_L*(SL-u_L)*(qs-u_L) + p_L
    vmovsd  (%r15), %xmm0           # rho_R
    vmovsd  8(%r15), %xmm1          # u_R
    vmovsd  (%r14), %xmm2           # rho_L
    vmovsd  8(%r14), %xmm3          # u_L
    vmovsd  32(%r14), %xmm4         # p_L
    vmovsd  32(%r15), %xmm5         # p_R
    vsubsd  %xmm1, %xmm15, %xmm6    # SR - u_R
    vsubsd  %xmm3, %xmm14, %xmm7    # SL - u_L
    vmulsd  %xmm1, %xmm0, %xmm8     # rho_R*u_R
    vmulsd  %xmm6, %xmm8, %xmm8     # *(SR-u_R)
    vmulsd  %xmm3, %xmm2, %xmm9     # rho_L*u_L
    vmulsd  %xmm7, %xmm9, %xmm9     # *(SL-u_L)
    vmulsd  %xmm6, %xmm0, %xmm10    # rho_R*(SR-u_R)
    vmulsd  %xmm7, %xmm2, %xmm11    # rho_L*(SL-u_L)
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vsubsd  %xmm5, %xmm8, %xmm8     # numerator
    vsubsd  %xmm11, %xmm10, %xmm10  # denominator
    vdivsd  %xmm10, %xmm8, %xmm9    # qs
    vsubsd  %xmm3, %xmm9, %xmm6     # qs - u_L
    vmulsd  %xmm11, %xmm6, %xmm6    # *(rho_L*(SL-u_L))
    vaddsd  %xmm4, %xmm6, %xmm10    # ps

    vxorpd  %xmm11, %xmm11, %xmm11
    vucomisd %xmm11, %xmm9          # qs >= 0 ? -> K = L, S = SL
    jae     .LstarL
    vucomisd %xmm11, %xmm15         # SR >= 0 ? -> K = R, S = SR
    jae     .LstarR
    jmp     .LcopyFR                # SR < 0 -> F = F_R

    # K = L, S = SL (xmm14), qs = xmm9, ps = xmm10
.LstarL:
    vmovsd  (%r14), %xmm0           # rho
    vmovsd  8(%r14), %xmm1          # u
    vmovsd  16(%r14), %xmm2         # v
    vmovsd  24(%r14), %xmm3         # w
    vmovsd  32(%r14), %xmm4         # p
    vmovsd  88(%rsp), %xmm5         # E = U_L[4]
    vsubsd  %xmm9, %xmm14, %xmm6    # d = S - qs
    vsubsd  %xmm1, %xmm14, %xmm7    # m = S - u_K
    vmulsd  %xmm7, %xmm0, %xmm8     # rho*(S-u_K)
    vdivsd  %xmm6, %xmm8, %xmm11    # Us0 = rho*(S-u_K)/d  (kept)
    vsubsd  56(%rsp), %xmm11, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  16(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, (%rbx)           # F[0]
    vmulsd  %xmm9, %xmm11, %xmm8    # Us1 = Us0 * qs
    vsubsd  64(%rsp), %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  24(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 8(%rbx)          # F[1]
    vmulsd  %xmm2, %xmm0, %xmm8     # rho*v
    vmulsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8
    vsubsd  72(%rsp), %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  32(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rbx)         # F[2]
    vmulsd  %xmm3, %xmm0, %xmm8     # rho*w
    vmulsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8
    vsubsd  80(%rsp), %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  40(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 24(%rbx)         # F[3]
    vmulsd  %xmm7, %xmm5, %xmm8     # E*(S-u_K)
    vdivsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm9, %xmm10, %xmm12   # ps*qs
    vmulsd  %xmm1, %xmm4, %xmm13    # p_K*u_K
    vsubsd  %xmm13, %xmm12, %xmm12
    vdivsd  %xmm6, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8    # Us4
    vsubsd  %xmm5, %xmm8, %xmm8     # - U_K[4] (=E_K)
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  48(%rsp), %xmm8, %xmm8  # + F_K[4]
    vmovsd  %xmm8, 32(%rbx)         # F[4]
    jmp     .Lnext

    # K = R, S = SR (xmm15), qs = xmm9, ps = xmm10
.LstarR:
    vmovsd  (%r15), %xmm0           # rho
    vmovsd  8(%r15), %xmm1          # u
    vmovsd  16(%r15), %xmm2         # v
    vmovsd  24(%r15), %xmm3         # w
    vmovsd  32(%r15), %xmm4         # p
    vmovsd  168(%rsp), %xmm5        # E = U_R[4]
    vsubsd  %xmm9, %xmm15, %xmm6    # d = S - qs
    vsubsd  %xmm1, %xmm15, %xmm7    # m = S - u_K
    vmulsd  %xmm7, %xmm0, %xmm8     # rho*(S-u_K)
    vdivsd  %xmm6, %xmm8, %xmm11    # Us0 (kept)
    vsubsd  136(%rsp), %xmm11, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vaddsd  96(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, (%rbx)           # F[0]
    vmulsd  %xmm9, %xmm11, %xmm8
    vsubsd  144(%rsp), %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vaddsd  104(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 8(%rbx)          # F[1]
    vmulsd  %xmm2, %xmm0, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8
    vsubsd  152(%rsp), %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vaddsd  112(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 16(%rbx)         # F[2]
    vmulsd  %xmm3, %xmm0, %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8
    vsubsd  160(%rsp), %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vaddsd  120(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 24(%rbx)         # F[3]
    vmulsd  %xmm7, %xmm5, %xmm8
    vdivsd  %xmm6, %xmm8, %xmm8
    vmulsd  %xmm9, %xmm10, %xmm12
    vmulsd  %xmm1, %xmm4, %xmm13
    vsubsd  %xmm13, %xmm12, %xmm12
    vdivsd  %xmm6, %xmm12, %xmm12
    vaddsd  %xmm12, %xmm8, %xmm8
    vsubsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm15, %xmm8, %xmm8
    vaddsd  128(%rsp), %xmm8, %xmm8
    vmovsd  %xmm8, 32(%rbx)         # F[4]
    jmp     .Lnext

.Lhlle:
    vxorpd  %xmm11, %xmm11, %xmm11
    vucomisd %xmm11, %xmm14         # SL > 0 ? -> F = F_L
    ja      .LcopyFL
    vucomisd %xmm15, %xmm11         # 0 > SR (SR < 0) ? -> F = F_R
    ja      .LcopyFR
    # F <- (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL), componentwise
    vsubsd  %xmm14, %xmm15, %xmm12  # SR - SL
    vmulsd  %xmm14, %xmm15, %xmm13  # SR*SL
    vmulsd  16(%rsp), %xmm15, %xmm0 # SR*F_L[0]
    vmulsd  96(%rsp), %xmm14, %xmm1 # SL*F_R[0]
    vmovsd  136(%rsp), %xmm2        # U_R[0]
    vsubsd  56(%rsp), %xmm2, %xmm2  # U_R[0] - U_L[0]
    vmulsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    vmulsd  24(%rsp), %xmm15, %xmm0
    vmulsd  104(%rsp), %xmm14, %xmm1
    vmovsd  144(%rsp), %xmm2
    vsubsd  64(%rsp), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rbx)
    vmulsd  32(%rsp), %xmm15, %xmm0
    vmulsd  112(%rsp), %xmm14, %xmm1
    vmovsd  152(%rsp), %xmm2
    vsubsd  72(%rsp), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%rbx)
    vmulsd  40(%rsp), %xmm15, %xmm0
    vmulsd  120(%rsp), %xmm14, %xmm1
    vmovsd  160(%rsp), %xmm2
    vsubsd  80(%rsp), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%rbx)
    vmulsd  48(%rsp), %xmm15, %xmm0
    vmulsd  128(%rsp), %xmm14, %xmm1
    vmovsd  168(%rsp), %xmm2
    vsubsd  88(%rsp), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vsubsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm12, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rbx)
    jmp     .Lnext

.LcopyFL:
    vmovupd 16(%rsp), %ymm0
    vmovupd %ymm0, (%rbx)           # flux[0..3]
    vmovsd  48(%rsp), %xmm0
    vmovsd  %xmm0, 32(%rbx)         # flux[4]
    jmp     .Lnext

.LcopyFR:
    vmovupd 96(%rsp), %ymm0
    vmovupd %ymm0, (%rbx)
    vmovsd  128(%rsp), %xmm0
    vmovsd  %xmm0, 32(%rbx)
    jmp     .Lnext

.Lzeroflux:
    vxorpd  %ymm3, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)
    vmovsd  %xmm3, 32(%rbx)
    # fall through

.Lnext:
    addq    $8, %r12
    addq    $56, %r14
    addq    $56, %r15
    addq    $40, %rbx
    decq    %r13
    jne     .Lloop

    vzeroupper
    addq    $200, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spark_riemann, .-spark_riemann

    .section .note.GNU-stack,"",@progbits
