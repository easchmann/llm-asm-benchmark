```asm
# spark_riemann: HLLC/HLLE Riemann fluxes for all faces 0..n
# System V AMD64: n=%rdi, qm=%rsi, qp=%rdx, shock=%rcx, hybrid=%r8,
#                 tiny=%xmm0, flux=%r9
        .text
        .p2align 4
        .globl  spark_riemann
        .type   spark_riemann, @function

# ------------------------------------------------------------------
# Frame layout (%rsp relative, 192 bytes):
#   0..32   U_L[0..4] (rho, rho*u, rho*v, rho*w, E)
#   40..72  U_R[0..4]
#   80..112 F_L[0..4]
#   120..152 F_R[0..4]
#   160 aL, 168 aR, 176 SL, 184 SR
# Live registers:
#   rbx = face index f, r10 = &qp[7f], r11 = &qm[7(f+1)]
#   r12 = &flux[5f], r13 = &shock[f], rdi = n, r8 = hybrid
#   xmm15 = tiny
# ------------------------------------------------------------------

# copy five doubles from frame offset \base to current flux output
.macro COPY5 base
        movsd   \base+0(%rsp),  %xmm0
        movsd   \base+8(%rsp),  %xmm1
        movsd   \base+16(%rsp), %xmm2
        movsd   \base+24(%rsp), %xmm3
        movsd   \base+32(%rsp), %xmm4
        movsd   %xmm0, 0(%r12)
        movsd   %xmm1, 8(%r12)
        movsd   %xmm2, 16(%r12)
        movsd   %xmm3, 24(%r12)
        movsd   %xmm4, 32(%r12)
.endm

# one component of the HLLE average flux
# in: xmm0=SL, xmm1=SR, xmm5=SR-SL, xmm6=SR*SL
.macro HLLECOMP off
        movsd   80+\off(%rsp),  %xmm2           # F_L[v]
        mulsd   %xmm1,          %xmm2           # SR*F_L
        movsd   120+\off(%rsp), %xmm3           # F_R[v]
        mulsd   %xmm0,          %xmm3           # SL*F_R
        subsd   %xmm3,          %xmm2           # SR*F_L - SL*F_R
        movsd   40+\off(%rsp),  %xmm4           # U_R[v]
        subsd   0+\off(%rsp),   %xmm4           # U_R - U_L
        mulsd   %xmm6,          %xmm4           # SR*SL*(U_R-U_L)
        addsd   %xmm4,          %xmm2
        divsd   %xmm5,          %xmm2           # / (SR-SL)
        movsd   %xmm2, \off(%r12)
.endm

spark_riemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        subq    $192, %rsp

        movapd  %xmm0, %xmm15                   # save tiny
        movq    %rdx, %r10                      # left state:  qp + 7f
        leaq    56(%rsi), %r11                  # right state: qm + 7(f+1)
        movq    %rcx, %r13                      # &shock[f]
        movq    %r9,  %r12                      # &flux[5f]
        xorl    %ebx, %ebx                      # f = 0
        jmp     .Ltest

.Lloop:
        # ---------------- load states ----------------
        movsd   0(%r10),  %xmm0                 # rhoL
        movsd   8(%r10),  %xmm1                 # uL
        movsd   16(%r10), %xmm2                 # vL
        movsd   24(%r10), %xmm3                 # wL
        movsd   32(%r10), %xmm4                 # pL
        movsd   40(%r10), %xmm5                 # gammaL
        movsd   48(%r10), %xmm6                 # eL
        movsd   0(%r11),  %xmm7                 # rhoR
        movsd   8(%r11),  %xmm8                 # uR
        movsd   16(%r11), %xmm9                 # vR
        movsd   24(%r11), %xmm10                # wR
        movsd   32(%r11), %xmm11                # pR
        movsd   40(%r11), %xmm12                # gammaR
        movsd   48(%r11), %xmm13                # eR

        # ---------------- tiny test ----------------
        movapd  %xmm0, %xmm14
        minsd   %xmm7,  %xmm14
        minsd   %xmm4,  %xmm14
        minsd   %xmm11, %xmm14                  # min(rhoL,rhoR,pL,pR)
        comisd  %xmm15, %xmm14
        jb      .Lzero_flux                     # min < tiny -> zero flux

        # ---------------- sound speeds ----------------
        mulsd   %xmm4,  %xmm5
        divsd   %xmm0,  %xmm5
        sqrtsd  %xmm5,  %xmm5                   # aL = sqrt(gL*pL/rhoL)
        mulsd   %xmm11, %xmm12
        divsd   %xmm7,  %xmm12
        sqrtsd  %xmm12, %xmm12                  # aR
        movsd   %xmm5,  160(%rsp)
        movsd   %xmm12, 168(%rsp)

        # ---------------- E_L, F_L[4] ----------------
        movapd  %xmm1, %xmm14
        mulsd   %xmm1, %xmm14                   # uL^2
        movapd  %xmm2, %xmm5
        mulsd   %xmm2, %xmm5                    # vL^2
        movapd  %xmm3, %xmm12
        mulsd   %xmm3, %xmm12                   # wL^2
        addsd   %xmm5,  %xmm14
        addsd   %xmm12, %xmm14                  # u^2+v^2+w^2
        movapd  %xmm0,  %xmm12
        mulsd   .LChalf(%rip), %xmm12           # 0.5*rhoL
        mulsd   %xmm14, %xmm12                  # 0.5*rhoL*(u^2+v^2+w^2)
        addsd   %xmm6,  %xmm12                  # E_L
        movsd   %xmm12, 32(%rsp)                # U_L[4]
        addsd   %xmm4,  %xmm12
        mulsd   %xmm1,  %xmm12                  # (E_L+pL)*uL
        movsd   %xmm12, 112(%rsp)               # F_L[4]

        # ---------------- U_L[0..3], F_L[0..3] ----------------
        movsd   %xmm0, 0(%rsp)                  # U_L[0] = rhoL
        movapd  %xmm0, %xmm14
        mulsd   %xmm1, %xmm14                   # rhoL*uL
        movsd   %xmm14, 8(%rsp)                 # U_L[1]
        movsd   %xmm14, 80(%rsp)                # F_L[0]
        mulsd   %xmm1, %xmm14
        addsd   %xmm4, %xmm14
        movsd   %xmm14, 88(%rsp)                # F_L[1] = rho*u*u+p
        movapd  %xmm0, %xmm14
        mulsd   %xmm2, %xmm14                   # rhoL*vL
        movsd   %xmm14, 16(%rsp)                # U_L[2]
        mulsd   %xmm1, %xmm14
        movsd   %xmm14, 96(%rsp)                # F
