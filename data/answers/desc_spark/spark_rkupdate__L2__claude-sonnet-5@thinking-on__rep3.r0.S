# spark_rkupdate - Runge-Kutta stage update for spark hydro cells
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# SysV AMD64 calling convention:
#   rdi = n
#   rsi = s0
#   rdx = s
#   rcx = flux
#   xmm0 = dt
#   xmm1 = dx
#   xmm2 = c1 (a)
#   xmm3 = c2 (b)
#   xmm4 = c3
#   xmm5 = smalldens
#   xmm6 = smalle

    .text
    .globl spark_rkupdate
    .type spark_rkupdate,@function

spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    # theta = c3 * dt  (store into xmm4, overwrites c3)
    mulsd   %xmm0, %xmm4

    # persistent registers for the whole loop:
    #   xmm1 = dx
    #   xmm2 = a (c1)
    #   xmm3 = b (c2)
    #   xmm4 = theta
    #   xmm5 = smalldens
    #   xmm6 = smalle

    movq    %rsi, %r8          # s0 pointer
    movq    %rdx, %r9          # s pointer
    movq    %rcx, %r10         # flux pointer (face i)
    movq    %rdi, %r11         # loop counter

.Lloop:
    # ---- load U0 primitive values, build mass/momentum/energy ----
    movsd   0(%r8), %xmm8      # rho0
    movsd   8(%r8), %xmm9      # vx0
    movsd   16(%r8), %xmm10    # vy0
    movsd   24(%r8), %xmm11    # vz0
    movsd   32(%r8), %xmm12    # q0 (total energy per mass)

    mulsd   %xmm8, %xmm9       # mx0 = rho0*vx0
    mulsd   %xmm8, %xmm10      # my0
    mulsd   %xmm8, %xmm11      # mz0
    mulsd   %xmm8, %xmm12      # E0  = rho0*q0

    # scale U0 by a
    mulsd   %xmm2, %xmm8
    mulsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm10
    mulsd   %xmm2, %xmm11
    mulsd   %xmm2, %xmm12

    # ---- load Us primitive values, build mass/momentum/energy ----
    movsd   0(%r9), %xmm13     # rho_s
    movsd   8(%r9), %xmm14     # vx_s
    movsd   16(%r9), %xmm15    # vy_s
    movsd   24(%r9), %xmm0     # vz_s
    movsd   32(%r9), %xmm7     # q_s

    mulsd   %xmm13, %xmm14     # mx_s
    mulsd   %xmm13, %xmm15     # my_s
    mulsd   %xmm13, %xmm0      # mz_s
    mulsd   %xmm13, %xmm7      # E_s = rho_s*q_s

    # scale Us by b
    mulsd   %xmm3, %xmm13
    mulsd   %xmm3, %xmm14
    mulsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm0
    mulsd   %xmm3, %xmm7

    # U = a*U0 + b*Us
    addsd   %xmm13, %xmm8
    addsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm10
    addsd   %xmm0, %xmm11
    addsd   %xmm7, %xmm12

    # ---- subtract theta*DF for each of the 5 components ----
    # component 0: mass
    movsd   0(%r10), %xmm13
    movsd   40(%r10), %xmm14
    subsd   %xmm13, %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm8

    # component 1: x-momentum
    movsd   8(%r10), %xmm13
    movsd   48(%r10), %xmm14
    subsd   %xmm13, %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm9

    # component 2: y-momentum
    movsd   16(%r10), %xmm13
    movsd   56(%r10), %xmm14
    subsd   %xmm13, %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm10

    # component 3: z-momentum
    movsd   24(%r10), %xmm13
    movsd   64(%r10), %xmm14
    subsd   %xmm13, %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm11

    # component 4: energy
    movsd   32(%r10), %xmm13
    movsd   72(%r10), %xmm14
    subsd   %xmm13, %xmm14
    divsd   %xmm1, %xmm14
    mulsd   %xmm4, %xmm14
    subsd   %xmm14, %xmm12

    # now xmm8=rho~, xmm9=mx~, xmm10=my~, xmm11=mz~, xmm12=E~

    # rho+ = max(rho~, smalldens)
    maxsd   %xmm5, %xmm8

    # u+ = m~ / rho+   and   q~ = E~ / rho+
    movapd  %xmm8, %xmm13
    divsd   %xmm13, %xmm9
    divsd   %xmm13, %xmm10
    divsd   %xmm13, %xmm11
    divsd   %xmm13, %xmm12

    # q+ = max(smalle, q~)
    maxsd   %xmm6, %xmm12

    # k+ = 0.5*(ux^2+uy^2+uz^2)
    movapd  %xmm9, %xmm14
    mulsd   %xmm9, %xmm14
    movapd  %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    movapd  %xmm11, %xmm0
    mulsd   %xmm11, %xmm0
    addsd   %xmm0, %xmm14
    mulsd   half(%rip), %xmm14

    # e+ = max(smalle, q+ - k+)
    movapd  %xmm12, %xmm15
    subsd   %xmm14, %xmm15
    maxsd   %xmm6, %xmm15

    # ---- store result into s[i] ----
    movsd   %xmm8, 0(%r9)
    movsd   %xmm9, 8(%r9)
    movsd   %xmm10, 16(%r9)
    movsd   %xmm11, 24(%r9)
    movsd   %xmm12, 32(%r9)
    movsd   %xmm15, 40(%r9)

    addq    $48, %r8
    addq    $48, %r9
    addq    $40, %r10
    decq    %r11
    jnz     .Lloop

.Ldone:
    ret

    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
half:
    .double 0.5
