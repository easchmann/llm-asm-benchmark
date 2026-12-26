# spark_rkupdate.S -- Runge-Kutta stage update for n cells.
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64: n=%rdi, s0=%rsi, s=%rdx, flux=%rcx,
#                 dt=%xmm0, dx=%xmm1, c1=%xmm2, c2=%xmm3, c3=%xmm4,
#                 smalldens=%xmm5, smalle=%xmm6
#
# State per cell (6 doubles): rho, vx, vy, vz, q (total e/mass), e (internal).
# Flux per face (5 doubles): mass, px, py, pz, energy.
#
# For each cell i (face i = left, face i+1 = right):
#   U^0 = (rho0, rho0*u0, rho0*q0), U^s = (rho_s, rho_s*u_s, rho_s*q_s)
#   U = a*U^0 + b*U^s + theta*(-DF),  a=c1, b=c2, theta=c3*dt,
#   (-DF)_w = (Fminus_w - Fplus_w)/dx
#   rho+ = max(rho~, smalldens); u+ = m~/rho+; q+ = max(smalle, E~/rho+)
#   k+ = |u+|^2/2; e+ = max(smalle, q+ - k+)
#   s[i] = (rho+, ux+, uy+, uz+, q+, e+)

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
    .p2align 4
spark_rkupdate:
    # ---------- scalar setup ----------
    # ymm10 = tdx = c3*dt/dx (broadcast)
    vmulsd      %xmm0, %xmm4, %xmm10        # t = c3 * dt
    vdivsd      %xmm1, %xmm10, %xmm10       # t = t / dx
    vbroadcastsd %xmm10, %ymm10
    # ymm8 = a, ymm9 = b (broadcast)
    vbroadcastsd %xmm2, %ymm8
    vbroadcastsd %xmm3, %ymm9
    # ymm11 = smalldens, ymm12 = smalle (broadcast)
    vbroadcastsd %xmm5, %ymm11
    vbroadcastsd %xmm6, %ymm12
    # ymm13 = 0.0, ymm14 = 0.5
    vpxor       %ymm13, %ymm13, %ymm13
    vmovsd      .Lc_half(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm14

    # ---------- per-cell loop ----------
    # %rdi: remaining cells, %rsi: s0 cell, %rdx: s cell, %rcx: face i
.Lloop:
    # --- conservative vector U^0 (from s0), components rho,px,py,pz ---
    vbroadcastsd (%rsi), %ymm4                 # rho0 in all lanes
    vmovupd      8(%rsi), %ymm5                # (vx0, vy0, vz0, q0)
    vmulpd       %ymm4, %ymm5, %ymm6           # (rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)
    vblendpd     $1, %ymm4, %ymm6, %ymm0       # (rho0, rho0*vx0, rho0*vy0, rho0*vz0)

    # --- conservative vector U^s (from s) ---
    vbroadcastsd (%rdx), %ymm4                 # rho_s in all lanes
    vmovupd      8(%rdx), %ymm5                # (vx_s, vy_s, vz_s, q_s)
    vmulpd       %ymm4, %ymm5, %ymm6
    vblendpd     $1, %ymm4, %ymm6, %ymm1       # U^s components rho,px,py,pz

    # --- U = a*U^0 + b*U^s ---
    vmulpd       %ymm8, %ymm0, %ymm0
    vmulpd       %ymm9, %ymm1, %ymm1
    vaddpd       %ymm1, %ymm0, %ymm0

    # --- flux contribution: tdx * (Fminus - Fplus) on components 0..3 ---
    vmovupd      (%rcx), %ymm2                 # Fminus, comps 0..3
    vmovupd      40(%rcx), %ymm3               # Fplus, comps 0..3
    vsubpd       %ymm3, %ymm2, %ymm2           # Fm - Fp
    vmulpd       %ymm10, %ymm2, %ymm2
    vaddpd       %ymm2, %ymm0, %ymm0           # ymm0 = (rho~, mx~, my~, mz~)

    # --- energy component (component 4), scalar ---
    vmovsd       32(%rsi), %xmm2               # q0
    vmulsd       (%rsi), %xmm2, %xmm2          # rho0 * q0
    vmovsd       32(%rdx), %xmm4               # q_s
    vmulsd       (%rdx), %xmm4, %xmm4          # rho_s * q_s
    vmulsd       %xmm8, %xmm2, %xmm2           # a * (rho0*q0)
    vmulsd       %xmm9, %xmm4, %xmm4           # b * (rho_s*q_s)
    vaddsd       %xmm4, %xmm2, %xmm2
    vmovsd       32(%rcx), %xmm4               # Fminus_E
    vmovsd       72(%rcx), %xmm5               # Fplus_E
    vsubsd       %xmm5, %xmm4, %xmm4           # Fm_E - Fp_E
    vmulsd       %xmm10, %xmm4, %xmm4
    vaddsd       %xmm4, %xmm2, %xmm2           # xmm2 = E~

    # --- rho+ = max(rho~, smalldens) ---
    vmaxsd       %xmm0, %xmm11, %xmm4
    vbroadcastsd %xmm4, %ymm1                  # rho+ broadcast

    # --- u+ = m~ / rho+  ->  ymm5 = (junk, ux, uy, uz) ---
    vdivpd       %ymm1, %ymm0, %ymm5

    # --- k+ = 0.5*|u+|^2 ---
    vmulpd       %ymm5, %ymm5, %ymm6           # squares (junk lane squared is finite)
    vblendpd     $1, %ymm13, %ymm6, %ymm6      # (0, ux2, uy2, uz2)
    vhaddpd      %ymm6, %ymm6, %ymm7           # (ux2, ux2, uy2+uz2, uy2+uz2)
    vperm2f128   $1, %ymm7, %ymm7, %ymm0       # low half = (uy2+uz2, uy2+uz2)
    vaddpd       %ymm0, %ymm7, %ymm7           # lane0 = ux2+uy2+uz2
    vextractf128 $0, %ymm7, %xmm6
    vmulsd       %xmm14, %xmm6, %xmm7          # k+

    # --- q+ = max(smalle, E~/rho+) ---
    vdivsd       %xmm4, %xmm2, %xmm3           # E~ / rho+
    vmaxsd       %xmm12, %xmm3, %xmm3          # q+

    # --- e+ = max(smalle, q+ - k+) ---
    vsubsd       %xmm7, %xmm3, %xmm2           # q+ - k+
    vmaxsd       %xmm12, %xmm2, %xmm2          # e+

    # --- store: s[i] = (rho+, ux, uy, uz, q+, e+) ---
    vshufpd      $2, %xmm5, %xmm4, %xmm7       # (rho+, ux)   [imm2: low<-xmm4, high<-xmm5]
    vmovups      %xmm7, (%rdx)                 # rho+, vx
    vextractf128 $1, %ymm5, %xmm7              # (uy, uz)
    vmovups      %xmm7, 16(%rdx)               # vy, vz
    vunpcklpd    %xmm2, %xmm3, %xmm7           # (q+, e+)
    vmovups      %xmm7, 32(%rdx)               # q, e

    # --- advance ---
    addq         $48, %rsi
    addq         $48, %rdx
    addq         $40, %rcx
    decq         %rdi
    jne          .Lloop

    vzeroupper
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lc_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
