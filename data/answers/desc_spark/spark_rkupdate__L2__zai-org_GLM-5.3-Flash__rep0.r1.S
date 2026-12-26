# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Per cell i:
#   U = a*U0 + b*Us - (c*dt/dx)*(F+ - F-)   with a=c1, b=c2, c=c3
#   rho+ = max(rho~, smalldens)
#   u+   = m~ / rho+
#   q+   = max(smalle, E~ / rho+)
#   k+   = 0.5*|u+|^2
#   e+   = max(smalle, q+ - k+)
#   s[i] = (rho+, u+, q+, e+)

    .text
    .globl spark_rkupdate
    .type  spark_rkupdate, @function

spark_rkupdate:
    # Integer args:  n = %rdi, s0 = %rsi, s = %rdx, flux = %rcx
    # Floating args: dt = %xmm0, dx = %xmm1, c1 = %xmm2, c2 = %xmm3, c3 = %xmm4,
    #                smalldens = %xmm5, smalle = %xmm6

    # Local stack frame (56 bytes, rsp kept 16-byte aligned):
    #   0(%rsp)  : coef = c3*dt/dx
    #   8(%rsp)  : a = c1
    #   16(%rsp) : b = c2
    #   24(%rsp) : smalldens
    #   32(%rsp) : smalle

    sub     $56, %rsp

    # coef = c3 * dt / dx
    mulsd   %xmm4, %xmm0                # dt * c3
    divsd   %xmm1, %xmm0                # / dx
    movsd   %xmm0, (%rsp)

    movsd   %xmm2, 8(%rsp)              # a = c1
    movsd   %xmm3, 16(%rsp)             # b = c2
    movsd   %xmm5, 24(%rsp)             # smalldens
    movsd   %xmm6, 32(%rsp)             # smalle

    # Set up pointers and counter
    mov     %rsi, %r10                  # %r10 = s0
    mov     %rdx, %r11                  # %r11 = s
    mov     %rcx, %r8                   # %r8  = flux (face i, left face of cell i)

.Lcell_loop:
    # ---- rho~ = a*rho0 + b*rho_s - coef*(Fmass+ - Fmass-) ----
    movsd   (%r10), %xmm0               # rho0
    mulsd   8(%rsp), %xmm0              # * a
    movsd   (%r11), %xmm6               # rho_s
    mulsd   16(%rsp), %xmm6             # * b
    addsd   %xmm6, %xmm0
    movsd   40(%r8), %xmm6              # Fmass+ (face i+1, comp 0)
    subsd   (%r8), %xmm6                # - Fmass- (face i, comp 0)
    mulsd   (%rsp), %xmm6               # * coef
    subsd   %xmm6, %xmm0                # rho~

    # ---- m~x = a*(rho0*vx0) + b*(rho_s*vxs) - coef*(Fmx+ - Fmx-) ----
    movsd   (%r10), %xmm1               # rho0
    mulsd   8(%r10), %xmm1              # * vx0
    mulsd   8(%rsp), %xmm1              # * a
    movsd   (%r11), %xmm6               # rho_s
    mulsd   8(%r11), %xmm6              # * vxs
    mulsd   16(%rsp), %xmm6             # * b
    addsd   %xmm6, %xmm1
    movsd   48(%r8), %xmm6              # Fmx+
    subsd   8(%r8), %xmm6               # - Fmx-
    mulsd   (%rsp), %xmm6               # * coef
    subsd   %xmm6, %xmm1                # m~x

    # ---- m~y ----
    movsd   (%r10), %xmm2               # rho0
    mulsd   16(%r10), %xmm2             # * vy0
    mulsd   8(%rsp), %xmm2              # * a
    movsd   (%r11), %xmm6               # rho_s
    mulsd   16(%r11), %xmm6             # * vys
    mulsd   16(%rsp), %xmm6             # * b
    addsd   %xmm6, %xmm2
    movsd   56(%r8), %xmm6              # Fmy+
    subsd   16(%r8), %xmm6              # - Fmy-
    mulsd   (%rsp), %xmm6               # * coef
    subsd   %xmm6, %xmm2                # m~y

    # ---- m~z ----
    movsd   (%r10), %xmm3               # rho0
    mulsd   24(%r10), %xmm3             # * vz0
    mulsd   8(%rsp), %xmm3              # * a
    movsd   (%r11), %xmm6               # rho_s
    mulsd   24(%r11), %xmm6             # * vzs
    mulsd   16(%rsp), %xmm6             # * b
    addsd   %xmm6, %xmm3
    movsd   64(%r8), %xmm6              # Fmz+
    subsd   24(%r8), %xmm6              # - Fmz-
    mulsd   (%rsp), %xmm6               # * coef
    subsd   %xmm6, %xmm3                # m~z

    # ---- E~ = a*(rho0*q0) + b*(rho_s*qs) - coef*(FE+ - FE-) ----
    movsd   (%r10), %xmm7               # rho0
    mulsd   32(%r10), %xmm7             # * q0 (total energy per mass)
    mulsd   8(%rsp), %xmm7              # * a
    movsd   (%r11), %xmm6               # rho_s
    mulsd   32(%r11), %xmm6             # * qs
    mulsd   16(%rsp), %xmm6             # * b
    addsd   %xmm6, %xmm7
    movsd   72(%r8), %xmm6              # FE+
    subsd   32(%r8), %xmm6              # - FE-
    mulsd   (%rsp), %xmm6               # * coef
    subsd   %xmm6, %xmm7                # E~

    # ---- rho+ = max(rho~, smalldens) ----
    maxsd   24(%rsp), %xmm0

    # ---- u+ = m~ / rho+ ----
    divsd   %xmm0, %xmm1
    divsd   %xmm0, %xmm2
    divsd   %xmm0, %xmm3

    # ---- q+ = max(smalle, E~ / rho+) ----
    movsd   %xmm7, %xmm5
    divsd   %xmm0, %xmm5
    maxsd   32(%rsp), %xmm5

    # ---- k+ = 0.5*|u+|^2 ----
    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4
    movsd   %xmm2, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm4
    movsd   %xmm3, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    mulsd   half_const(%rip), %xmm4     # * 0.5

    # ---- e+ = max(smalle, q+ - k+) ----
    movsd   %xmm5, %xmm7
    subsd   %xmm4, %xmm7
    maxsd   32(%rsp), %xmm7

    # ---- store s[i] = (rho+, u+, q+, e+) ----
    movsd   %xmm0, (%r11)               # density
    movsd   %xmm1, 8(%r11)              # x-velocity
    movsd   %xmm2, 16(%r11)             # y-velocity
    movsd   %xmm3, 24(%r11)             # z-velocity
    movsd   %xmm5, 32(%r11)             # total energy per mass (q+)
    movsd   %xmm7, 40(%r11)             # internal energy per mass (e+)

    # ---- advance ----
    add     $48, %r10                   # next cell in s0 (6 doubles)
    add     $48, %r11                   # next cell in s
    add     $40, %r8                    # next face in flux (5 doubles)
    dec     %rdi
    jnz     .Lcell_loop

    add     $56, %rsp
    ret

    .section .rodata
    .align 8
half_const:
    .double 0.5
