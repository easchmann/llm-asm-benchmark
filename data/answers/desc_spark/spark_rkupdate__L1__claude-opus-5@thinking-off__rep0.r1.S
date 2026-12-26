        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

# void spark_rkupdate(long n,                 %rdi
#                     const double *s0,       %rsi
#                     double *s,              %rdx
#                     const double *flux,     %rcx
#                     double dt,              %xmm0
#                     double dx,              %xmm1
#                     double c1,              %xmm2
#                     double c2,              %xmm3
#                     double c3,              %xmm4
#                     double smalldens,       %xmm5
#                     double smalle)          %xmm6
#
# s0/s: 6 doubles per cell (rho, vx, vy, vz, E, e)
# flux: 5 doubles per face, n+1 faces
#
# W[k] = c1*U0[k] + c2*Us[k] + coef*(fluxR[k] - fluxL[k]),  coef = -c3*dt/dx

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        # coef = -(c3 * dt / dx)  -> %xmm14
        vdivsd  %xmm1, %xmm0, %xmm14            # dt/dx
        vmulsd  %xmm4, %xmm14, %xmm14           # c3*dt/dx
        vxorpd  %xmm7, %xmm7, %xmm7
        vsubsd  %xmm14, %xmm7, %xmm14           # -(c3*dt/dx)

        vmovapd %xmm2, %xmm12                   # c1
        vmovapd %xmm3, %xmm13                   # c2
        vmovapd %xmm5, %xmm9                    # smalldens
        vmovapd %xmm6, %xmm10                   # smalle
        vmovsd  .Lhalf(%rip), %xmm11            # 0.5

        xorl    %eax, %eax                      # i = 0

.Lloop:
        # ---------------- component 0: density ----------------
        vmovsd    0(%rsi), %xmm0                # rho0 = U0[0]
        vmovsd    0(%rdx), %xmm1                # rho  = Us[0]

        vmulsd    %xmm12, %xmm0, %xmm2          # c1*U0[0]
        vmulsd    %xmm13, %xmm1, %xmm3          # c2*Us[0]
        vaddsd    %xmm3, %xmm2, %xmm2

        vmovsd    40(%rcx), %xmm4               # fR[0]
        vsubsd    0(%rcx), %xmm4, %xmm4         # dF[0]
        vmulsd    %xmm14, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm2, %xmm2           # W[0]
        vmaxsd    %xmm9, %xmm2, %xmm15          # rho' = max(W0, smalldens)

        # ---------------- component 1: x-momentum ----------------
        vmovsd    8(%rsi), %xmm5
        vmulsd    %xmm0, %xmm5, %xmm5           # rho0*vx0
        vmulsd    %xmm12, %xmm5, %xmm5
        vmovsd    8(%rdx), %xmm6
        vmulsd    %xmm1, %xmm6, %xmm6           # rho*vx
        vmulsd    %xmm13, %xmm6, %xmm6
        vaddsd    %xmm6, %xmm5, %xmm5
        vmovsd    48(%rcx), %xmm4               # fR[1]
        vsubsd    8(%rcx), %xmm4, %xmm4         # dF[1]
        vmulsd    %xmm14, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm5, %xmm5           # W[1]
        vdivsd    %xmm15, %xmm5, %xmm5          # vx'

        # ---------------- component 2: y-momentum ----------------
        vmovsd    16(%rsi), %xmm6
        vmulsd    %xmm0, %xmm6, %xmm6
        vmulsd    %xmm12, %xmm6, %xmm6
        vmovsd    16(%rdx), %xmm7
        vmulsd    %xmm1, %xmm7, %xmm7
        vmulsd    %xmm13, %xmm7, %xmm7
        vaddsd    %xmm7, %xmm6, %xmm6
        vmovsd    56(%rcx), %xmm4               # fR[2]
        vsubsd    16(%rcx), %xmm4, %xmm4        # dF[2]
        vmulsd    %xmm14, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm6, %xmm6           # W[2]
        vdivsd    %xmm15, %xmm6, %xmm6          # vy'

        # ---------------- component 3: z-momentum ----------------
        vmovsd    24(%rsi), %xmm7
        vmulsd    %xmm0, %xmm7, %xmm7
        vmulsd    %xmm12, %xmm7, %xmm7
        vmovsd    24(%rdx), %xmm8
        vmulsd    %xmm1, %xmm8, %xmm8
        vmulsd    %xmm13, %xmm8, %xmm8
        vaddsd    %xmm8, %xmm7, %xmm7
        vmovsd    64(%rcx), %xmm4               # fR[3]
        vsubsd    24(%rcx), %xmm4, %xmm4        # dF[3]
        vmulsd    %xmm14, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm7, %xmm7           # W[3]
        vdivsd    %xmm15, %xmm7, %xmm7          # vz'

        # ---------------- component 4: energy ----------------
        vmovsd    32(%rsi), %xmm8
        vmulsd    %xmm0, %xmm8, %xmm8           # rho0*E0
        vmulsd    %xmm12, %xmm8, %xmm8
        vmovsd    32(%rdx), %xmm0               # (rho0 no longer needed)
        vmulsd    %xmm1, %xmm0, %xmm0           # rho*E
        vmulsd    %xmm13, %xmm0, %xmm0
        vaddsd    %xmm0, %xmm8, %xmm8
        vmovsd    72(%rcx), %xmm4               # fR[4]
        vsubsd    32(%rcx), %xmm4, %xmm4        # dF[4]
        vmulsd    %xmm14, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm8, %xmm8           # W[4]
        vdivsd    %xmm15, %xmm8, %xmm8          # W4/rho'
        vmaxsd    %xmm10, %xmm8, %xmm8          # E' = max(., smalle)

        # ---------------- internal energy ----------------
        vmulsd    %xmm5, %xmm5, %xmm0           # vx'^2
        vmulsd    %xmm6, %xmm6, %xmm1           # vy'^2
        vaddsd    %xmm1, %xmm0, %xmm0
        vmulsd    %xmm7, %xmm7, %xmm1           # vz'^2
        vaddsd    %xmm1, %xmm0, %xmm0
        vmulsd    %xmm11, %xmm0, %xmm0          # 0.5*v^2
        vsubsd    %xmm0, %xmm8, %xmm0           # E' - 0.5*v^2
        vmaxsd    %xmm10, %xmm0, %xmm0          # e'

        # ---------------- store ----------------
        vmovsd    %xmm15, 0(%rdx)               # rho'
        vmovsd    %xmm5,  8(%rdx)               # vx'
        vmovsd    %xmm6, 16(%rdx)               # vy'
        vmovsd    %xmm7, 24(%rdx)               # vz'
        vmovsd    %xmm8, 32(%rdx)               # E'
        vmovsd    %xmm0, 40(%rdx)               # e'

        addq      $48, %rsi
        addq      $48, %rdx
        addq      $40, %rcx
        incq      %rax
        cmpq      %rdi, %rax
        jl        .Lloop

.Ldone:
        vzeroupper
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5
