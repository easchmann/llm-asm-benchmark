# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi=n, rsi=s0, rdx=s, rcx=flux
# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

        .section .rodata
        .align 8
.Lhalf:
        .double 0.5

        .text
        .globl spark_rkupdate
        .type spark_rkupdate, @function

# Computes one conserved component and leaves it in xmm11:
#   c1*(r0*s0[v]) + c2*(r*s[v]) - k*(fR[v]-fL[v])
.macro CONS soff, foffL, foffR
        vmulsd  \soff(%rsi), %xmm8, %xmm11
        vmulsd  \soff(%rdx), %xmm9, %xmm12
        vmulsd  %xmm2, %xmm11, %xmm11
        vmulsd  %xmm3, %xmm12, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmovsd  \foffR(%rcx), %xmm12
        vsubsd  \foffL(%rcx), %xmm12, %xmm12
        vmulsd  %xmm7, %xmm12, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
.endm

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone
        # k = c3 * (dt/dx)
        vdivsd  %xmm1, %xmm0, %xmm7
        vmulsd  %xmm4, %xmm7, %xmm7
        vmovsd  .Lhalf(%rip), %xmm4         # xmm4 = 0.5 (c3 no longer needed)

.Lloop:
        vmovsd  (%rsi), %xmm8               # rho0
        vmovsd  (%rdx), %xmm9               # rho

        # mass
        vmulsd  %xmm2, %xmm8, %xmm10
        vmulsd  %xmm3, %xmm9, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  40(%rcx), %xmm12
        vsubsd  (%rcx), %xmm12, %xmm12
        vmulsd  %xmm7, %xmm12, %xmm12
        vsubsd  %xmm12, %xmm10, %xmm10
        vmaxsd  %xmm5, %xmm10, %xmm10       # new rho = max(mass, smalldens)

        # x-momentum
        CONS    8, 8, 48
        vdivsd  %xmm10, %xmm11, %xmm13      # vx
        # y-momentum
        CONS    16, 16, 56
        vdivsd  %xmm10, %xmm11, %xmm14      # vy
        # z-momentum
        CONS    24, 24, 64
        vdivsd  %xmm10, %xmm11, %xmm15      # vz
        # energy
        CONS    32, 32, 72
        vdivsd  %xmm10, %xmm11, %xmm11
        vmaxsd  %xmm6, %xmm11, %xmm11       # E = max(en/rho, smalle)

        # kinetic energy per mass
        vmulsd  %xmm13, %xmm13, %xmm0
        vmulsd  %xmm14, %xmm14, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm15, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm11, %xmm0
        vmaxsd  %xmm6, %xmm0, %xmm0         # eint = max(E - ke, smalle)

        # store
        vmovsd  %xmm10, (%rdx)
        vmovsd  %xmm13, 8(%rdx)
        vmovsd  %xmm14, 16(%rdx)
        vmovsd  %xmm15, 24(%rdx)
        vmovsd  %xmm11, 32(%rdx)
        vmovsd  %xmm0, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size spark_rkupdate, .-spark_rkupdate
        .section .note.GNU-stack,"",@progbits
