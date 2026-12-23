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
    # Integer args:  n = rdi, s0 = rsi, s = rdx, flux = rcx
    # Floating args: dt = xmm0, dx = xmm1, c1 = xmm2, c2 = xmm3, c3 = xmm4,
    #                smalldens = xmm5, smalle = xmm6

    # Local stack frame (56 bytes, rsp kept 16-byte aligned):
    #   [rsp+0]  : coef = c3*dt/dx
    #   [rsp+8]  : a = c1
    #   [rsp+16] : b = c2
    #   [rsp+24] : smalldens
    #   [rsp+32] : smalle

    sub     rsp, 56

    # coef = c3 * dt / dx
    mulsd   xmm0, xmm4                  # dt * c3
    divsd   xmm0, xmm1                  # / dx
    movsd   [rsp], xmm0

    movsd   [rsp+8],  xmm2              # a = c1
    movsd   [rsp+16], xmm3              # b = c2
    movsd   [rsp+24], xmm5              # smalldens
    movsd   [rsp+32], xmm6              # smalle

    # Set up pointers and counter
    mov     r10, rsi                    # r10 = s0
    mov     r11, rdx                    # r11 = s
    mov     r8,  rcx                    # r8  = flux (face i, left face of cell i)

.Lcell_loop:
    # ---- rho~ = a*rho0 + b*rho_s - coef*(Fmass+ - Fmass-) ----
    movsd   xmm0, [r10]                 # rho0
    mulsd   xmm0, [rsp+8]               # * a
    movsd   xmm6, [r11]                 # rho_s
    mulsd   xmm6, [rsp+16]              # * b
    addsd   xmm0, xmm6
    movsd   xmm6, [r8+40]               # Fmass+ (face i+1, comp 0)
    subsd   xmm6, [r8]                  # - Fmass- (face i, comp 0)
    mulsd   xmm6, [rsp]                 # * coef
    subsd   xmm0, xmm6                  # rho~

    # ---- m~x = a*(rho0*vx0) + b*(rho_s*vxs) - coef*(Fmx+ - Fmx-) ----
    movsd   xmm1, [r10]                 # rho0
    mulsd   xmm1, [r10+8]               # * vx0
    mulsd   xmm1, [rsp+8]               # * a
    movsd   xmm6, [r11]                 # rho_s
    mulsd   xmm6, [r11+8]               # * vxs
    mulsd   xmm6, [rsp+16]              # * b
    addsd   xmm1, xmm6
    movsd   xmm6, [r8+48]               # Fmx+
    subsd   xmm6, [r8+8]                # - Fmx-
    mulsd   xmm6, [rsp]                 # * coef
    subsd   xmm1, xmm6                  # m~x

    # ---- m~y ----
    movsd   xmm2, [r10]                 # rho0
    mulsd   xmm2, [r10+16]              # * vy0
    mulsd   xmm2, [rsp+8]               # * a
    movsd   xmm6, [r11]                 # rho_s
    mulsd   xmm6, [r11+16]              # * vys
    mulsd   xmm6, [rsp+16]              # * b
    addsd   xmm2, xmm6
    movsd   xmm6, [r8+56]               # Fmy+
    subsd   xmm6, [r8+16]               # - Fmy-
    mulsd   xmm6, [rsp]                 # * coef
    subsd   xmm2, xmm6                  # m~y

    # ---- m~z ----
    movsd   xmm3, [r10]                 # rho0
    mulsd   xmm3, [r10+24]              # * vz0
    mulsd   xmm3, [rsp+8]               # * a
    movsd   xmm6, [r11]                 # rho_s
    mulsd   xmm6, [r11+24]              # * vzs
    mulsd   xmm6, [rsp+16]              # * b
    addsd   xmm3, xmm6
    movsd   xmm6, [r8+64]               # Fmz+
    subsd   xmm6, [r8+24]               # - Fmz-
    mulsd   xmm6, [rsp]                 # * coef
    subsd   xmm3, xmm6                  # m~z

    # ---- E~ = a*(rho0*q0) + b*(rho_s*qs) - coef*(FE+ - FE-) ----
    movsd   xmm7, [r10]                 # rho0
    mulsd   xmm7, [r10+32]              # * q0 (total energy per mass)
    mulsd   xmm7, [rsp+8]               # * a
    movsd   xmm6, [r11]                 # rho_s
    mulsd   xmm6, [r11+32]              # * qs
    mulsd   xmm6, [rsp+16]              # * b
    addsd   xmm7, xmm6
    movsd   xmm6, [r8+72]               # FE+
    subsd   xmm6, [r8+32]               # - FE-
    mulsd   xmm6, [rsp]                 # * coef
    subsd   xmm7, xmm6                  # E~

    # ---- rho+ = max(rho~, smalldens) ----
    maxsd   xmm0, [rsp+24]

    # ---- u+ = m~ / rho+ ----
    divsd   xmm1, xmm0
    divsd   xmm2, xmm0
    divsd   xmm3, xmm0

    # ---- q+ = max(smalle, E~ / rho+) ----
    movsd   xmm5, xmm7
    divsd   xmm5, xmm0
    maxsd   xmm5, [rsp+32]

    # ---- k+ = 0.5*|u+|^2 ----
    movsd   xmm4, xmm1
    mulsd   xmm4, xmm1
    movsd   xmm6, xmm2
    mulsd   xmm6, xmm2
    addsd   xmm4, xmm6
    movsd   xmm6, xmm3
    mulsd   xmm6, xmm3
    addsd   xmm4, xmm6
    mulsd   xmm4, half_const(%rip)      # * 0.5

    # ---- e+ = max(smalle, q+ - k+) ----
    movsd   xmm7, xmm5
    subsd   xmm7, xmm4
    maxsd   xmm7, [rsp+32]

    # ---- store s[i] = (rho+, u+, q+, e+) ----
    movsd   [r11],    xmm0              # density
    movsd   [r11+8],  xmm1              # x-velocity
    movsd   [r11+16], xmm2              # y-velocity
    movsd   [r11+24], xmm3              # z-velocity
    movsd   [r11+32], xmm5              # total energy per mass (q+)
    movsd   [r11+40], xmm7              # internal energy per mass (e+)

    # ---- advance ----
    add     r10, 48                     # next cell in s0 (6 doubles)
    add     r11, 48                     # next cell in s
    add     r8,  40                     # next face in flux (5 doubles)
    dec     rdi
    jnz     .Lcell_loop

    add     rsp, 56
    ret

    .section .rodata
    .align 8
half_const:
    .double 0.5
