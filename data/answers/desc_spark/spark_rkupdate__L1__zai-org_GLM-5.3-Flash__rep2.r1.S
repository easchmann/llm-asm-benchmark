# spark_rkupdate: one step of a Runge-Kutta update for a 1D finite-volume
# hydro scheme (6 doubles/cell: rho, vx, vy, vz, E, e; 5 fluxes/face).
#
# System V AMD64, GNU as (AT&T syntax), AVX/AVX2 (no AVX-512).
#
# long n              -> %rdi
# const double *s0    -> %rsi
# double *s           -> %rdx
# const double *flux  -> %rcx
# double dt           -> %xmm0
# double dx           -> %xmm1
# double c1           -> %xmm2
# double c2           -> %xmm3
# double c3           -> %xmm4
# double smalldens    -> %xmm5
# double smalle       -> %xmm6
#
# Per cell i (rcx = flux + 40*i, i.e. face i):
#   s0 cell: [rsi], E0 at 32(%rsi)
#   s  cell: [rdx], E  at 32(%rdx)
#
# W[k] = c1*U0[k] + c2*Us[k] - c3*(dt/dx)*(fluxR[k] - fluxL[k]), k = 0..4

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    # ---- build constants ------------------------------------------------
    mov          %rdi, %r8               # r8 = loop counter (n >= 1)
    vdivsd       %xmm1, %xmm0, %xmm7     # xmm7 = dt/dx
    vbroadcastsd %xmm7, %ymm7            # ymm7 = dt/dx
    vbroadcastsd %xmm2, %ymm8            # ymm8 = c1
    vbroadcastsd %xmm3, %ymm9            # ymm9 = c2
    vbroadcastsd %xmm4, %ymm10           # ymm10 = c3
    vbroadcastsd %xmm5, %ymm11           # ymm11 = smalldens
    vbroadcastsd %xmm6, %ymm12           # ymm12 = smalle
    vmovsd       .Lhalf(%rip), %xmm13
    vbroadcastsd %xmm13, %ymm13          # ymm13 = 0.5

.Lloop:
    # ---- load cell i ----------------------------------------------------
    vmovups      (%rsi), %ymm0           # [rho0, vx0, vy0, vz0]
    vmovsd       32(%rsi), %xmm14        # E0
    vmovups      (%rdx), %ymm1           # [rho,  vx,  vy,  vz ]
    vmovsd       32(%rdx), %xmm15        # E

    # ---- conservative states, first 4 components (double precision!) ----
    vbroadcastsd %xmm0, %ymm4            # ymm4 = rho0
    vbroadcastsd %xmm1, %ymm6            # ymm6 = rho
    vmulpd       %ymm0, %ymm4, %ymm2     # [rho0^2, rho0*vx0, rho0*vy0, rho0*vz0]
    vblendpd     $1, %ymm4, %ymm2, %ymm2 # U0[0..3] = [rho0, rho0*vx0, rho0*vy0, rho0*vz0]
    vmulpd       %ymm1, %ymm6, %ymm3     # [rho^2, rho*vx, rho*vy, rho*vz]
    vblendpd     $1, %ymm6, %ymm3, %ymm3 # Us[0..3]

    # ---- energy components: U0[4] = rho0*E0, Us[4] = rho*E --------------
    vmulsd       %xmm4, %xmm14, %xmm14   # rho0*E0
    vmulsd       %xmm6, %xmm15, %xmm15   # rho*E

    # ---- flux differences (mass..z-momentum) -----------------------------
    vmovups      (%rcx), %ymm4           # fluxL[0..3]
    vmovups      32(%rcx), %ymm6         # fluxR[0..3]
    vsubpd       %ymm6, %ymm4, %ymm4     # fluxL - fluxR

    # ---- W[0..3] = c1*U0 + c2*Us + c3*(dt/dx)*(fluxL - fluxR) -----------
    vmulpd       %ymm8, %ymm2, %ymm0     # c1*U0[0..3]
    vfmadd231pd  %ymm3, %ymm9, %ymm0     # += c2*Us[0..3]
    vmulpd       %ymm7, %ymm4, %ymm3     # (dt/dx)*(fluxL - fluxR)
    vfmadd231pd  %ymm3, %ymm10, %ymm0    # += c3*term   -> W[0..3] in ymm0

    # ---- W[4] (energy component) -----------------------------------------
    vmovsd       32(%rcx), %xmm1         # fluxL energy
    vsubsd       72(%rcx), %xmm1, %xmm1  # fluxL energy - fluxR energy
    vmulsd       %xmm7, %xmm1, %xmm1     # * dt/dx
    vmulsd       %xmm8, %xmm14, %xmm4    # c1*(rho0*E0)
    vfmadd231sd  %xmm15, %xmm9, %xmm4    # += c2*(rho*E)
    vfmadd231sd  %xmm1, %xmm10, %xmm4    # += c3*term  -> W[4] in xmm4

    # ---- rho' = max(W0, smalldens) ----------------------------------------
    vmaxsd       %xmm11, %xmm0, %xmm6    # rho'

    # ---- vx',vy',vz' = W[1..3]/rho'; [rho', vx', vy', vz'] ---------------
    vbroadcastsd %xmm6, %ymm1            # rho' broadcast
    vdivpd       %ymm1, %ymm0, %ymm2     # [W0/rho', vx', vy', vz']
    vblendpd     $1, %ymm1, %ymm2, %ymm2 # [rho', vx', vy', vz']

    # ---- E' = max(W4/rho', smalle) ----------------------------------------
    vdivsd       %xmm6, %xmm4, %xmm3     # W4/rho'
    vmaxsd       %xmm12, %xmm3, %xmm3    # E'

    # ---- kinetic energy = vx'^2 + vy'^2 + vz'^2 ---------------------------
    vpxor        %ymm6, %ymm6, %ymm6     # zero (rho' no longer needed)
    vpermpd      $0x39, %ymm2, %ymm15    # [vx', vy', vz', rho']
    vblendpd     $8, %ymm6, %ymm15, %ymm15  # [vx', vy', vz', 0]
    vmulpd       %ymm15, %ymm15, %ymm15  # [vx'^2, vy'^2, vz'^2, 0]
    vhaddpd      %ymm15, %ymm15, %ymm15  # [vx'^2+vy'^2, vx'^2+vy'^2, vz'^2, vz'^2]
    vextractf128 $1, %ymm15, %xmm1       # [vz'^2, vz'^2]
    vaddsd       %xmm1, %xmm15, %xmm15   # lane0 = vx'^2+vy'^2+vz'^2

    # ---- e' = max(E' - 0.5*KE, smalle) ------------------------------------
    vmulsd       %xmm13, %xmm15, %xmm15  # 0.5*KE
    vmovaps      %xmm3, %xmm5            # keep E'
    vsubsd       %xmm15, %xmm3, %xmm3    # E' - 0.5*KE
    vmaxsd       %xmm12, %xmm3, %xmm3    # e'

    # ---- store results -----------------------------------------------------
    vmovups      %ymm2, (%rdx)           # rho', vx', vy', vz'
    vpunpcklqdq  %xmm3, %xmm5, %xmm3     # [E', e']
    vmovups      %xmm3, 32(%rdx)         # s[4] = E', s[5] = e'

    # ---- advance pointers / loop -------------------------------------------
    add          $48, %rsi
    add          $48, %rdx
    add          $40, %rcx
    dec          %r8
    jnz          .Lloop
    vzeroupper
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
