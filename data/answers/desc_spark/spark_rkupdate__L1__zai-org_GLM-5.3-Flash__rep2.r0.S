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
# Per cell i (byte offsets within the iteration, rcx = face i of flux):
#   s0 cell:  [rsi], E0 at 32(%rsi)   (4 first doubles + E0)
#   s  cell:  [rdx], E  at 32(%rdx)
#   fluxL:    [rcx]     (5 doubles starting at face i)
#   fluxR:    40(%rcx)  (face i+1)
#
# W[k] = c1*U0[k] + c2*Us[k] + c3*(dt/dx)*(fluxL[k] - fluxR[k]), k=0..4

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    # ---- prologue: build constants -------------------------------------
    mov          %rdi, %r8               # r8 = loop counter (n >= 1)
    vdivsd       %xmm1, %xmm0, %xmm7     # xmm7 = dt/dx
    vbroadcastsd %xmm7, %ymm7            # ymm7 = dt/dx (all doubles)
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

    # ---- conservative states (U0, Us), first 4 components ---------------
    vbroadcastsd %xmm0, %ymm4            # rho0 broadcast
    vbroadcastsd %xmm1, %ymm6            # rho  broadcast
    vmulps       %ymm0, %ymm4, %ymm2     # [rho0^2, rho0*vx0, rho0*vy0, rho0*vz0]
    vblendpd     $1, %ymm4, %ymm2, %ymm2 # U0vec = [rho0, rho0*vx0, rho0*vy0, rho0*vz0]
    vmulps       %ymm1, %ymm6, %ymm3     # [rho^2, rho*vx, rho*vy, rho*vz]
    vblendpd     $1, %ymm6, %ymm3, %ymm3 # Usvec = [rho, rho*vx, rho*vy, rho*vz]

    # ---- energy components: U0[4] = rho0*E0, Us[4] = rho*E --------------
    vmulsd       %xmm4, %xmm14, %xmm14   # rho0*E0
    vmulsd       %xmm6, %xmm15, %xmm15   # rho*E

    # ---- flux differences (mass..z-momentum) -----------------------------
    vmovups      (%rcx), %ymm4           # fluxL[0..3]
    vmovups      32(%rcx), %ymm6         # fluxR[0..3]
    vsubps       %ymm6, %ymm4, %ymm4     # fluxL - fluxR

    # ---- W = c1*U0 + c2*Us + c3*(dt/dx)*(fluxL - fluxR) ------------------
    vmulps       %ymm8, %ymm2, %ymm0     # c1*U0vec
    vfmadd231ps  %ymm3, %ymm9, %ymm0     # += c2*Usvec
    vmulps       %ymm7, %ymm4, %ymm3     # (dt/dx)*(fluxL - fluxR)
    vfmadd231ps  %ymm3, %ymm10, %ymm0    # += c3*term      -> W[0..3] in ymm0

    # ---- energy component -------------------------------------------------
    vmovsd       32(%rcx), %xmm1         # fluxL energy
    vsubsd       72(%rcx), %xmm1, %xmm1  # fluxL energy - fluxR energy
    vmulsd       %xmm7, %xmm1, %xmm1     # * dt/dx
    vmulsd       %xmm8, %xmm14, %xmm4    # c1*(rho0*E0)
    vfmadd231sd  %xmm15, %xmm9, %xmm4    # += c2*(rho*E)
    vfmadd231sd  %xmm1, %xmm10, %xmm4    # += c3*term  -> W[4] in xmm4

    # ---- rho' = max(W0, smalldens) ----------------------------------------
    vmaxsd       %xmm11, %xmm0, %xmm6    # rho'

    # ---- vx',vy',vz' = W[1..3]/rho'; vector [rho', vx', vy', vz'] ---------
    vbroadcastsd %xmm6, %ymm1            # rho' broadcast
    vdivps       %ymm1, %ymm0, %ymm2     # [W0/rho', vx', vy', vz']
    vblendpd     $1, %ymm1, %ymm2, %ymm2 # [rho', vx', vy', vz']

    # ---- E' = max(W4/rho', smalle) ----------------------------------------
    vdivsd       %xmm6, %xmm4, %xmm3     # W4/rho'
    vmaxsd       %xmm12, %xmm3, %xmm3    # E'
    vmovaps      %xmm3, %xmm6            # keep E' (rhop no longer needed)

    # ---- kinetic energy = vx'^2 + vy'^2 + vz'^2 ---------------------------
    vpxor        %ymm4, %ymm4, %ymm4     # zero
    vpermpd      $0x39, %ymm2, %ymm15    # [vx', vy', vz', rho']
    vblendpd     $8, %ymm4, %ymm15, %ymm15  # [vx', vy', vz', 0]
    vmulps       %ymm15, %ymm15, %ymm15  # [vx'^2, vy'^2, vz'^2, 0]
    vhaddpd      %ymm15, %ymm15, %ymm15  # [vx'^2+vy'^2, vz'^2, ...]
    vhaddpd      %ymm15, %ymm15, %ymm15  # q0 = vx'^2+vy'^2+vz'^2

    # ---- e' = max(E' - 0.5*KE, smalle) ------------------------------------
    vmovaps      %xmm15, %xmm1           # KE
    vmulsd       %xmm13, %xmm1, %xmm1    # 0.5*KE
    vsubsd       %xmm1, %xmm6, %xmm6     # E' - 0.5*KE
    vmaxsd       %xmm12, %xmm6, %xmm6    # e'

    # ---- store results -----------------------------------------------------
    vmovups      %ymm2, (%rdx)           # rho', vx', vy', vz'
    vpunpcklqdq  %xmm6, %xmm3, %xmm3     # [E', e']
    vmovups      %xmm3, 32(%rdx)         # s[4] = E', s[5] = e'

    # ---- advance pointers / loop -------------------------------------------
    add          $48, %rsi
    add          $48, %rdx
    add          $40, %rcx
    dec          %r8
    jnz          .Lloop
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
