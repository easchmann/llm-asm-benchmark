    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi=n rsi=s0 rdx=s rcx=flux
# xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle

# W = c1*(rho0*s0[k]) + c2*(rho*s[k]) + c3*(a*(flux[i+1][k]-flux[i][k]))
.macro COMP k, dst
    movsd   8*\k(%rsi), %xmm0
    mulsd   %xmm13, %xmm0
    mulsd   %xmm2, %xmm0
    movsd   8*\k(%rdx), %xmm1
    mulsd   %xmm14, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   40+8*\k(%rcx), %xmm1
    subsd   8*\k(%rcx), %xmm1
    mulsd   %xmm7, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, \dst
.endm

spark_rkupdate:
    # a = -(dt/dx)
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7
    xorpd   .Lsignmask(%rip), %xmm7
    movsd   .Lhalf(%rip), %xmm15

    testq   %rdi, %rdi
    jle     .Ldone

    .p2align 4
.Lloop:
    movsd   (%rsi), %xmm13          # rho0
    movsd   (%rdx), %xmm14          # rho

    # k = 0 (density)
    movapd  %xmm13, %xmm0
    mulsd   %xmm2, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   40(%rcx), %xmm1
    subsd   (%rcx), %xmm1
    mulsd   %xmm7, %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm8

    COMP 1, %xmm9
    COMP 2, %xmm10
    COMP 3, %xmm11
    COMP 4, %xmm12

    # rho' = max(W0, smalldens)
    maxsd   %xmm5, %xmm8
    # velocities
    divsd   %xmm8, %xmm9
    divsd   %xmm8, %xmm10
    divsd   %xmm8, %xmm11
    # E' = max(W4/rho', smalle)
    divsd   %xmm8, %xmm12
    maxsd   %xmm6, %xmm12

    # ke = 0.5*((vx^2 + vy^2) + vz^2)
    movapd  %xmm9, %xmm0
    mulsd   %xmm9, %xmm0
    movapd  %xmm10, %xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm0
    movapd  %xmm11, %xmm1
    mulsd   %xmm11, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movapd  %xmm12, %xmm1
    subsd   %xmm0, %xmm1
    maxsd   %xmm6, %xmm1

    movsd   %xmm8,  (%rdx)
    movsd   %xmm9,  8(%rdx)
    movsd   %xmm10, 16(%rdx)
    movsd   %xmm11, 24(%rdx)
    movsd   %xmm12, 32(%rdx)
    movsd   %xmm1,  40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 4
.Lsignmask:
    .quad 0x8000000000000000, 0x8000000000000000
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
