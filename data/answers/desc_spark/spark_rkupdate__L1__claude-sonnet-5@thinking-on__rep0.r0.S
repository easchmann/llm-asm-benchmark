# spark_rkupdate - x86-64 SysV ABI implementation
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args:  n -> rdi, s0 -> rsi, s -> rdx, flux -> rcx
# FP args:       dt -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4,
#                smalldens -> xmm5, smalle -> xmm6
#
# Register usage inside the loop:
#   xmm2  = c1              (persistent)
#   xmm3  = c2              (persistent)
#   xmm5  = smalldens       (persistent)
#   xmm6  = smalle          (persistent)
#   xmm7  = scale = -(c3*dt/dx)   (persistent)
#   xmm15 = 0.5 constant    (persistent)
#   xmm8  = rho0 (per cell)
#   xmm9  = rho  (per cell)
#   xmm10 = rho' (per cell)
#   xmm11 = vx'  (kept for kinetic energy)
#   xmm12 = vy'  (kept for kinetic energy)
#   xmm13 = vz'  (kept for kinetic energy)
#   xmm14 = E'   (kept for internal-energy computation)
#   xmm0,xmm1,xmm4 = scratch

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function
spark_rkupdate:
    # scale = -(c3 * dt / dx)
    divsd   %xmm1, %xmm0        # xmm0 = dt/dx
    mulsd   %xmm0, %xmm4        # xmm4 = c3*dt/dx
    xorpd   %xmm7, %xmm7
    subsd   %xmm4, %xmm7        # xmm7 = -c3*dt/dx

    movsd   .Lhalf(%rip), %xmm15

.Lcellloop:
    movsd   (%rsi), %xmm8       # rho0
    movsd   (%rdx), %xmm9       # rho

    # ---------------- component 0: density ----------------
    movsd   (%rcx), %xmm0       # flux_left[0]
    movsd   40(%rcx), %xmm1     # flux_right[0]
    subsd   %xmm0, %xmm1        # diff0
    mulsd   %xmm7, %xmm1        # scale*diff0
    movsd   %xmm8, %xmm0
    mulsd   %xmm2, %xmm0        # c1*rho0
    movsd   %xmm9, %xmm4
    mulsd   %xmm3, %xmm4        # c2*rho
    addsd   %xmm4, %xmm0
    addsd   %xmm1, %xmm0        # W0
    maxsd   %xmm5, %xmm0        # rho' = max(W0, smalldens)
    movsd   %xmm0, %xmm10       # keep rho'
    movsd   %xmm0, (%rdx)       # store rho'

    # ---------------- component 1: x-velocity ----------------
    movsd   8(%rsi), %xmm0      # vx0
    mulsd   %xmm8, %xmm0        # rho0*vx0
    mulsd   %xmm2, %xmm0        # c1*(rho0*vx0)
    movsd   8(%rdx), %xmm1      # vx (old value)
    mulsd   %xmm9, %xmm1        # rho*vx
    mulsd   %xmm3, %xmm1        # c2*(rho*vx)
    addsd   %xmm1, %xmm0
    movsd   8(%rcx), %xmm1
    movsd   48(%rcx), %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm0        # W1
    divsd   %xmm10, %xmm0       # vx' = W1/rho'
    movsd   %xmm0, %xmm11
    movsd   %xmm0, 8(%rdx)

    # ---------------- component 2: y-velocity ----------------
    movsd   16(%rsi), %xmm0     # vy0
    mulsd   %xmm8, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   16(%rdx), %xmm1     # vy (old value)
    mulsd   %xmm9, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   16(%rcx), %xmm1
    movsd   56(%rcx), %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm0         # W2
    divsd   %xmm10, %xmm0        # vy'
    movsd   %xmm0, %xmm12
    movsd   %xmm0, 16(%rdx)

    # ---------------- component 3: z-velocity ----------------
    movsd   24(%rsi), %xmm0      # vz0
    mulsd   %xmm8, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   24(%rdx), %xmm1      # vz (old value)
    mulsd   %xmm9, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rcx), %xmm1
    movsd   64(%rcx), %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm0          # W3
    divsd   %xmm10, %xmm0         # vz'
    movsd   %xmm0, %xmm13
    movsd   %xmm0, 24(%rdx)

    # ---------------- component 4: energy ----------------
    movsd   32(%rsi), %xmm0       # E0
    mulsd   %xmm8, %xmm0          # rho0*E0
    mulsd   %xmm2, %xmm0          # c1*(rho0*E0)
    movsd   32(%rdx), %xmm1       # E (old value)
    mulsd   %xmm9, %xmm1          # rho*E
    mulsd   %xmm3, %xmm1          # c2*(rho*E)
    addsd   %xmm1, %xmm0
    movsd   32(%rcx), %xmm1
    movsd   72(%rcx), %xmm4
    subsd   %xmm1, %xmm4
    mulsd   %xmm7, %xmm4
    addsd   %xmm4, %xmm0           # W4
    divsd   %xmm10, %xmm0          # E_raw = W4/rho'
    maxsd   %xmm6, %xmm0           # E' = max(E_raw, smalle)
    movsd   %xmm0, 32(%rdx)
    movsd   %xmm0, %xmm14          # keep E' for internal-energy calc

    # kinetic energy = 0.5*(vx'^2+vy'^2+vz'^2)
    mulsd   %xmm11, %xmm11
    mulsd   %xmm12, %xmm12
    mulsd   %xmm13, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    mulsd   %xmm15, %xmm11         # ke

    subsd   %xmm11, %xmm14          # E' - ke
    maxsd   %xmm6, %xmm14           # e' = max(E'-ke, smalle)
    movsd   %xmm14, 40(%rdx)

    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx
    dec     %rdi
    jnz     .Lcellloop

    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
