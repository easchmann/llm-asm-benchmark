# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi=n, rsi=s0, rdx=s, rcx=flux
# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

# Compute one conserved component (offset OFF = 8*v, v=1..4),
# divide by new density (xmm9), result in DST.
.macro  COMP off, dst
        movsd   \off(%rsi), %xmm10
        mulsd   %xmm12, %xmm10          # rho0 * q0
        mulsd   %xmm2, %xmm10           # c1 * ...
        movsd   \off(%rdx), %xmm11
        mulsd   %xmm13, %xmm11          # rho * q
        mulsd   %xmm3, %xmm11           # c2 * ...
        addsd   %xmm11, %xmm10
        movsd   40+\off(%rcx), %xmm11   # right face flux
        subsd   \off(%rcx), %xmm11      # minus left face flux
        mulsd   %xmm7, %xmm11           # * c3*dt/dx
        subsd   %xmm11, %xmm10
        divsd   %xmm9, %xmm10
        movapd  %xmm10, \dst
.endm

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        # k = c3 * (dt / dx)
        divsd   %xmm1, %xmm0
        movapd  %xmm4, %xmm7
        mulsd   %xmm0, %xmm7

        movabsq $0x3FE0000000000000, %rax   # 0.5
        movq    %rax, %xmm8

.Lloop:
        movsd   (%rsi), %xmm12          # rho0
        movsd   (%rdx), %xmm13          # rho

        # new density
        movapd  %xmm12, %xmm9
        mulsd   %xmm2, %xmm9
        movapd  %xmm13, %xmm10
        mulsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm9
        movsd   40(%rcx), %xmm11
        subsd   (%rcx), %xmm11
        mulsd   %xmm7, %xmm11
        subsd   %xmm11, %xmm9
        maxsd   %xmm5, %xmm9            # max(mass, smalldens)

        COMP    8,  %xmm14              # u
        COMP    16, %xmm15              # v
        COMP    24, %xmm1               # w
        COMP    32, %xmm0               # E

        maxsd   %xmm6, %xmm0            # max(E, smalle)

        # kinetic energy
        movapd  %xmm14, %xmm10
        mulsd   %xmm14, %xmm10
        movapd  %xmm15, %xmm11
        mulsd   %xmm15, %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm1, %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm8, %xmm10
        movapd  %xmm0, %xmm4
        subsd   %xmm10, %xmm4
        maxsd   %xmm6, %xmm4            # max(eint, smalle)

        movsd   %xmm9,  (%rdx)
        movsd   %xmm14, 8(%rdx)
        movsd   %xmm15, 16(%rdx)
        movsd   %xmm1,  24(%rdx)
        movsd   %xmm0,  32(%rdx)
        movsd   %xmm4,  40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_rkupdate, .-spark_rkupdate

        .section .note.GNU-stack,"",@progbits
