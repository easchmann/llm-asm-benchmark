    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s,
#                     const double *flux, double dt, double dx,
#                     double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle

spark_rkupdate:
    divsd   %xmm1, %xmm0        # xmm0 = dt/dx
    mulsd   %xmm0, %xmm4        # xmm4 = c3*(dt/dx)
    movsd   %xmm4, %xmm15       # xmm15 = k = c3*dt/dx
    movsd   .LChalf(%rip), %xmm14   # xmm14 = 0.5
    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lloop:
    # ---- build conserved values from s0 (rho, rho*u, rho*v, rho*w, rho*E) ----
    movsd   (%rsi), %xmm0       # rho0
    movsd   8(%rsi), %xmm1
    mulsd   %xmm0, %xmm1        # rho0*u0
    movsd   16(%rsi), %xmm7
    mulsd   %xmm0, %xmm7        # rho0*v0
    movsd   24(%rsi), %xmm8
    mulsd   %xmm0, %xmm8        # rho0*w0
    movsd   32(%rsi), %xmm9
    mulsd   %xmm0, %xmm9        # rho0*E0

    # ---- build conserved values from s (internal energy of s is not read) ----
    movsd   (%rdx), %xmm4       # rhoS
    movsd   8(%rdx), %xmm10
    mulsd   %xmm4, %xmm10       # rhoS*uS
    movsd   16(%rdx), %xmm11
    mulsd   %xmm4, %xmm11       # rhoS*vS
    movsd   24(%rdx), %xmm12
    mulsd   %xmm4, %xmm12       # rhoS*wS
    movsd   32(%rdx), %xmm13
    mulsd   %xmm4, %xmm13       # rhoS*ES

    # ---- mass: c1*m0 + c2*mS - k*(fr - fl), clamped below by smalldens ----
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm0
    movsd   40(%rcx), %xmm4     # right face (i+1), mass component
    subsd   (%rcx), %xmm4       # fr - fl
    mulsd   %xmm15, %xmm4
    subsd   %xmm4, %xmm0        # new mass
    maxsd   %xmm5, %xmm0        # rho_new = max(mass, smalldens)

    # ---- x-momentum ----
    mulsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm1
    movsd   48(%rcx), %xmm4
    subsd   8(%rcx), %xmm4
    mulsd   %xmm15, %xmm4
    subsd   %xmm4, %xmm1        # Mx

    # ---- y-momentum ----
    mulsd   %xmm2, %xmm7
    mulsd   %xmm3, %xmm11
    addsd   %xmm11, %xmm7
    movsd   56(%rcx), %xmm4
    subsd   16(%rcx), %xmm4
    mulsd   %xmm15, %xmm4
    subsd   %xmm4, %xmm7        # My

    # ---- z-momentum ----
    mulsd   %xmm2, %xmm8
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm8
    movsd   64(%rcx), %xmm4
    subsd   24(%rcx), %xmm4
    mulsd   %xmm15, %xmm4
    subsd   %xmm4, %xmm8        # Mz

    # ---- energy ----
    mulsd   %xmm2, %xmm9
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm9
    movsd   72(%rcx), %xmm4
    subsd   32(%rcx), %xmm4
    mulsd   %xmm15, %xmm4
    subsd   %xmm4, %xmm9        # ME

    # ---- primitive quantities ----
    divsd   %xmm0, %xmm1        # u = Mx / rho_new
    divsd   %xmm0, %xmm7        # v = My / rho_new
    divsd   %xmm0, %xmm8        # w = Mz / rho_new
    divsd   %xmm0, %xmm9        # E = ME / rho_new
    maxsd   %xmm6, %xmm9        # E = max(E, smalle)

    # ---- internal energy: e = max(E - 0.5*(u^2+v^2+w^2), smalle) ----
    movsd   %xmm1, %xmm4
    mulsd   %xmm1, %xmm4        # u^2
    movsd   %xmm7, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm4       # u^2+v^2
    movsd   %xmm8, %xmm10
    mulsd   %xmm8, %xmm10
    addsd   %xmm10, %xmm4       # u^2+v^2+w^2
    mulsd   %xmm14, %xmm4       # 0.5*|vel|^2
    movsd   %xmm9, %xmm10
    subsd   %xmm4, %xmm10
    maxsd   %xmm6, %xmm10       # e = max(E - .5*v^2, smalle)

    # ---- store updated state ----
    movsd   %xmm0, (%rdx)       # density
    movsd   %xmm1, 8(%rdx)      # x-velocity
    movsd   %xmm7, 16(%rdx)     # y-velocity
    movsd   %xmm8, 24(%rdx)     # z-velocity
    movsd   %xmm9, 32(%rdx)     # total energy per mass
    movsd   %xmm10, 40(%rdx)    # internal energy per mass

    addq    $48, %rsi           # next cell in s0 (6 doubles)
    addq    $48, %rdx           # next cell in s
    addq    $40, %rcx           # next face in flux (5 doubles)
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.LChalf:
    .double 0.5
