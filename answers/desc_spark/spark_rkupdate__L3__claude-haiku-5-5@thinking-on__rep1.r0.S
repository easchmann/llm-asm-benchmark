# spark_rkupdate - x86-64 SysV, GNU as (AT&T syntax)
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Register use on entry:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Loop-invariant registers:
#   xmm8  = k = c3 * (dt/dx)
#   xmm9  = c1,  xmm10 = c2
#   xmm11 = smalldens, xmm12 = smalle
#   xmm13 = 0.5
#
# Per-cell registers:
#   xmm0  = rho0 (s0 density), xmm1 = rho (s density)
#   xmm15 = new density (rhon)
#   xmm14 = sum of squared velocity components
#
# In-place safety: each state slot of s is read before it is overwritten.
# Slot 0 is copied to xmm1 first; slot v (1..4) is read before its store.
# Slot 5 (internal energy) is never read.

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        # k = c3 * (dt / dx)
        movapd  %xmm0, %xmm7
        divsd   %xmm1, %xmm7
        mulsd   %xmm4, %xmm7
        movapd  %xmm7, %xmm8

        movapd  %xmm2, %xmm9            # c1
        movapd  %xmm3, %xmm10           # c2
        movapd  %xmm5, %xmm11           # smalldens
        movapd  %xmm6, %xmm12           # smalle
        movabsq $0x3FE0000000000000, %rax
        movq    %rax, %xmm13            # 0.5

.Lloop:
        xorpd   %xmm14, %xmm14          # sum of squared velocities
        movsd   (%rsi), %xmm0           # rho0 = s0[0]
        movsd   (%rdx), %xmm1           # rho  = s[0]

        # ---- mass -> new density ----
        movapd  %xmm0, %xmm2
        mulsd   %xmm9, %xmm2            # c1*rho0
        movapd  %xmm1, %xmm6
        mulsd   %xmm10, %xmm6           # c2*rho
        addsd   %xmm6, %xmm2
        movsd   40(%rcx), %xmm6         # FR0
        subsd   (%rcx), %xmm6           # FR0 - FL0
        mulsd   %xmm8, %xmm6
        subsd   %xmm6, %xmm2            # new mass
        maxsd   %xmm11, %xmm2           # rhon = max(mass, smalldens)
        movsd   %xmm2, (%rdx)           # store density
        movapd  %xmm2, %xmm15           # keep rhon

        # ---- x-momentum -> vx ----
        movsd   8(%rsi), %xmm2          # s0[1]
        mulsd   %xmm0, %xmm2            # rho0*u0
        mulsd   %xmm9, %xmm2            # c1*(rho0*u0)
        movsd   8(%rdx), %xmm6          # s[1]
        mulsd   %xmm1, %xmm6            # rho*u
        mulsd   %xmm10, %xmm6           # c2*(rho*u)
        addsd   %xmm6, %xmm2
        movsd   48(%rcx), %xmm6         # FR1
        subsd   8(%rcx), %xmm6          # FR1 - FL1
        mulsd   %xmm8, %xmm6
        subsd   %xmm6, %xmm2            # new mx
        divsd   %xmm15, %xmm2           # vx
        movsd   %xmm2, 8(%rdx)
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm14

        # ---- y-momentum -> vy ----
        movsd   16(%rsi), %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   %xmm9, %xmm2
        movsd   16(%rdx), %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm2
        movsd   56(%rcx), %xmm6         # FR2
        subsd   16(%rcx), %xmm6         # FR2 - FL2
        mulsd   %xmm8, %xmm6
        subsd   %xmm6, %xmm2            # new my
        divsd   %xmm15, %xmm2           # vy
        movsd   %xmm2, 16(%rdx)
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm14

        # ---- z-momentum -> vz ----
        movsd   24(%rsi), %xmm2
        mulsd   %xmm0, %xmm2
        mulsd   %xmm9, %xmm2
        movsd   24(%rdx), %xmm6
        mulsd   %xmm1, %xmm6
        mulsd   %xmm10, %xmm6
        addsd   %xmm6, %xmm2
        movsd   64(%rcx), %xmm6         # FR3
        subsd   24(%rcx), %xmm6         # FR3 - FL3
        mulsd   %xmm8, %xmm6
        subsd   %xmm6, %xmm2            # new mz
        divsd   %xmm15, %xmm2           # vz
        movsd   %xmm2, 24(%rdx)
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm14

        # ---- energy -> etot ----
        movsd   32(%rsi), %xmm2         # s0[4]
        mulsd   %xmm0, %xmm2            # rho0*E0
        mulsd   %xmm9, %xmm2            # c1*(rho0*E0)
        movsd   32(%rdx), %xmm6         # s[4]
        mulsd   %xmm1, %xmm6            # rho*E
        mulsd   %xmm10, %xmm6           # c2*(rho*E)
        addsd   %xmm6, %xmm2
        movsd   72(%rcx), %xmm6         # FR4
        subsd   32(%rcx), %xmm6         # FR4 - FL4
        mulsd   %xmm8, %xmm6
        subsd   %xmm6, %xmm2            # new energy
        divsd   %xmm15, %xmm2           # E / rhon
        maxsd   %xmm12, %xmm2           # etot = max(E/rhon, smalle)
        movsd   %xmm2, 32(%rdx)

        # ---- internal energy = max(etot - 0.5*|v|^2, smalle) ----
        mulsd   %xmm13, %xmm14          # 0.5*|v|^2
        movapd  %xmm2, %xmm6
        subsd   %xmm14, %xmm6           # etot - 0.5*|v|^2
        maxsd   %xmm12, %xmm6           # max(..., smalle)
        movsd   %xmm6, 40(%rdx)

        # ---- advance to next cell ----
        addq    $48, %rsi               # s0 cell stride: 6 doubles
        addq    $48, %rdx               # s cell stride:  6 doubles
        addq    $40, %rcx               # flux face stride: 5 doubles
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
