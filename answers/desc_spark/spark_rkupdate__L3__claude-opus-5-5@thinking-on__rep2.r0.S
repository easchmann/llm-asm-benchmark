# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi=n rsi=s0 rdx=s rcx=flux
# xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

# Compute one momentum/energy component:
#   out = (c1*rho0*s0[off] + c2*rho*s[off] - k*(flux[off+40]-flux[off])) / rhonew
.macro COMP off, out
        movsd   \off(%rsi), \out
        mulsd   %xmm8, \out
        mulsd   %xmm2, \out
        movsd   \off(%rdx), %xmm12
        mulsd   %xmm9, %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, \out
        movsd   40+\off(%rcx), %xmm12
        subsd   \off(%rcx), %xmm12
        mulsd   %xmm4, %xmm12
        subsd   %xmm12, \out
        divsd   %xmm10, \out
.endm

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        divsd   %xmm1, %xmm0            # dt/dx
        mulsd   %xmm0, %xmm4            # k = c3*(dt/dx)
        movsd   .Lhalf(%rip), %xmm7     # 0.5

.Lloop:
        movsd   (%rsi), %xmm8           # rho0
        movsd   (%rdx), %xmm9           # rho

        # mass
        movapd  %xmm8, %xmm10
        mulsd   %xmm2, %xmm10
        movapd  %xmm9, %xmm11
        mulsd   %xmm3, %xmm11
        addsd   %xmm11, %xmm10
        movsd   40(%rcx), %xmm11
        subsd   (%rcx), %xmm11
        mulsd   %xmm4, %xmm11
        subsd   %xmm11, %xmm10
        maxsd   %xmm5, %xmm10           # rhonew = max(mass, smalldens)

        COMP    8,  %xmm13              # vx
        COMP    16, %xmm14              # vy
        COMP    24, %xmm15              # vz
        COMP    32, %xmm11              # E
        maxsd   %xmm6, %xmm11           # E = max(E, smalle)

        # kinetic energy
        movapd  %xmm13, %xmm0
        mulsd   %xmm13, %xmm0
        movapd  %xmm14, %xmm1
        mulsd   %xmm14, %xmm1
        addsd   %xmm1, %xmm0
        movapd  %xmm15, %xmm1
        mulsd   %xmm15, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   %xmm7, %xmm0
        movapd  %xmm11, %xmm1
        subsd   %xmm0, %xmm1
        maxsd   %xmm6, %xmm1            # ei = max(E - ke, smalle)

        movsd   %xmm10, (%rdx)
        movsd   %xmm13, 8(%rdx)
        movsd   %xmm14, 16(%rdx)
        movsd   %xmm15, 24(%rdx)
        movsd   %xmm11, 32(%rdx)
        movsd   %xmm1, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
