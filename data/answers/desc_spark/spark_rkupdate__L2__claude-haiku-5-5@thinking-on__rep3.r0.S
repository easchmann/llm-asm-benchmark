# spark_rkupdate: Runge-Kutta stage update of n cells (x86-64 SysV, GNU as, AT&T)
#
# Arguments:
#   rdi = n
#   rsi = s0 (6 doubles per cell, input)
#   rdx = s  (6 doubles per cell, input/output)
#   rcx = flux (5 doubles per face, n+1 faces)
#   xmm0 = dt, xmm1 = dx, xmm2 = c1 (a), xmm3 = c2 (b), xmm4 = c3 (c)
#   xmm5 = smalldens (rho_min), xmm6 = smalle (e_min)
#
# Register use inside the loop:
#   r8  = s0 cell pointer      (advances 48 bytes per cell)
#   r9  = s cell pointer       (advances 48 bytes per cell)
#   r10 = flux face pointer    (advances 40 bytes per cell; face i)
#   xmm0 = theta = c3*dt       xmm1 = dx        xmm2 = a
#   xmm3 = b                   xmm5 = rho_min   xmm6 = e_min
#   xmm7 = 0.5
#   xmm8  = rho~ / rho+        xmm9  = m~x / u+x
#   xmm10 = m~y / u+y          xmm11 = m~z / u+z
#   xmm12 = E~ / q+            xmm4, xmm13-15 = temporaries
#
# MAXSD dst,src returns dst if dst > src, otherwise src, so
# "maxsd %xmm_min, %xmm_val" computes max(val, min).

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function
        .p2align 4
spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Lret

        mulsd   %xmm4, %xmm0            # xmm0 = dt*c3 = theta
        movsd   .Lhalf(%rip), %xmm7     # 0.5
        movq    %rsi, %r8               # s0 cell pointer
        movq    %rdx, %r9               # s cell pointer
        movq    %rcx, %r10              # flux face pointer

        .p2align 4
.Lloop:
        # ---------------- mass (component 0) ----------------
        movsd   40(%r10), %xmm13        # F+_0
        subsd   (%r10), %xmm13          # F+_0 - F-_0
        divsd   %xmm1, %xmm13           # DF_0
        mulsd   %xmm0, %xmm13           # theta*DF_0

        movsd   (%r8), %xmm8            # rho0
        mulsd   %xmm2, %xmm8            # a*rho0
        movsd   (%r9), %xmm14           # rho_s
        mulsd   %xmm3, %xmm14           # b*rho_s
        addsd   %xmm14, %xmm8           # a*rho0 + b*rho_s
        subsd   %xmm13, %xmm8           # rho~
        maxsd   %xmm5, %xmm8            # rho+ = max(rho~, rho_min)

        # ---------------- x-momentum (component 1) ----------------
        movsd   48(%r10), %xmm13        # F+_1
        subsd   8(%r10), %xmm13         # F+_1 - F-_1
        divsd   %xmm1, %xmm13
        mulsd   %xmm0, %xmm13           # theta*DF_1

        movsd   (%r8), %xmm9            # rho0
        mulsd   8(%r8), %xmm9           # rho0*u0x
        mulsd   %xmm2, %xmm9            # a*rho0*u0x
        movsd   (%r9), %xmm14           # rho_s
        mulsd   8(%r9), %xmm14          # rho_s*usx
        mulsd   %xmm3, %xmm14           # b*rho_s*usx
        addsd   %xmm14, %xmm9
        subsd   %xmm13, %xmm9           # m~x

        # ---------------- y-momentum (component 2) ----------------
        movsd   56(%r10), %xmm13        # F+_2
        subsd   16(%r10), %xmm13
        divsd   %xmm1, %xmm13
        mulsd   %xmm0, %xmm13           # theta*DF_2

        movsd   (%r8), %xmm10
        mulsd   16(%r8), %xmm10         # rho0*u0y
        mulsd   %xmm2, %xmm10
        movsd   (%r9), %xmm14
        mulsd   16(%r9), %xmm14         # rho_s*usy
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm10
        subsd   %xmm13, %xmm10          # m~y

        # ---------------- z-momentum (component 3) ----------------
        movsd   64(%r10), %xmm13        # F+_3
        subsd   24(%r10), %xmm13
        divsd   %xmm1, %xmm13
        mulsd   %xmm0, %xmm13           # theta*DF_3

        movsd   (%r8), %xmm11
        mulsd   24(%r8), %xmm11         # rho0*u0z
        mulsd   %xmm2, %xmm11
        movsd   (%r9), %xmm14
        mulsd   24(%r9), %xmm14         # rho_s*usz
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm11
        subsd   %xmm13, %xmm11          # m~z

        # ---------------- energy (component 4) ----------------
        movsd   72(%r10), %xmm13        # F+_4
        subsd   32(%r10), %xmm13
        divsd   %xmm1, %xmm13
        mulsd   %xmm0, %xmm13           # theta*DF_4

        movsd   (%r8), %xmm12
        mulsd   32(%r8), %xmm12         # rho0*q0
        mulsd   %xmm2, %xmm12
        movsd   (%r9), %xmm14
        mulsd   32(%r9), %xmm14         # rho_s*qs
        mulsd   %xmm3, %xmm14
        addsd   %xmm14, %xmm12
        subsd   %xmm13, %xmm12          # E~

        # ---------------- primitive recovery ----------------
        divsd   %xmm8, %xmm9            # u+x = m~x / rho+
        divsd   %xmm8, %xmm10           # u+y
        divsd   %xmm8, %xmm11           # u+z

        divsd   %xmm8, %xmm12           # E~ / rho+
        maxsd   %xmm6, %xmm12           # q+ = max(e_min, E~/rho+)

        movapd  %xmm9, %xmm13
        mulsd   %xmm13, %xmm13          # ux^2
        movapd  %xmm10, %xmm14
        mulsd   %xmm14, %xmm14          # uy^2
        addsd   %xmm14, %xmm13
        movapd  %xmm11, %xmm15
        mulsd   %xmm15, %xmm15          # uz^2
        addsd   %xmm15, %xmm13          # |u+|^2
        mulsd   %xmm7, %xmm13           # k+ = 0.5*|u+|^2

        movapd  %xmm12, %xmm4
        subsd   %xmm13, %xmm4           # q+ - k+
        maxsd   %xmm6, %xmm4            # e+ = max(e_min, q+ - k+)

        # ---------------- store s[i] = (rho+, u+, q+, e+) ----------------
        movsd   %xmm8, (%r9)
        movsd   %xmm9, 8(%r9)
        movsd   %xmm10, 16(%r9)
        movsd   %xmm11, 24(%r9)
        movsd   %xmm12, 32(%r9)
        movsd   %xmm4, 40(%r9)

        addq    $48, %r8
        addq    $48, %r9
        addq    $40, %r10
        decq    %rdi
        jnz     .Lloop

.Lret:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .p2align 3
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
