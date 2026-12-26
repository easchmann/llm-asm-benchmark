    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
# rdi=n rsi=s0 rdx=s rcx=flux
# xmm0=dt xmm1=dx xmm2=c1 xmm3=c2 xmm4=c3 xmm5=smalldens xmm6=smalle
spark_rkupdate:
    testq   %rdi, %rdi
    jle     .Ldone

    # q = -(dt/dx)
    divsd   %xmm1, %xmm0
    movsd   .Lsignmask(%rip), %xmm1
    xorpd   %xmm1, %xmm0
    movapd  %xmm0, %xmm7            # xmm7 = q
    movsd   .Lhalf(%rip), %xmm15    # 0.5

# Compute W[k] into xmm11. xmm8=rho0, xmm9=rho
.macro COMP k
    .if \k == 0
    movapd  %xmm8, %xmm11
    movapd  %xmm9, %xmm12
    .else
    movsd   8*\k(%rsi), %xmm11
    mulsd   %xmm8, %xmm11           # rho0*v0
    movsd   8*\k(%rdx), %xmm12
    mulsd   %xmm9, %xmm12           # rho*v
    .endif
    mulsd   %xmm2, %xmm11           # c1*U0
    mulsd   %xmm3, %xmm12           # c2*Us
    addsd   %xmm12, %xmm11
    movsd   40+8*\k(%rcx), %xmm13
    subsd   8*\k(%rcx), %xmm13      # flux[i+1]-flux[i]
    mulsd   %xmm7, %xmm13           # q*diff
    mulsd   %xmm4, %xmm13           # c3*(...)
    addsd   %xmm13, %xmm11
.endm

    .p2align 4
.Lloop:
    movsd   (%rsi), %xmm8           # rho0
    movsd   (%rdx), %xmm9           # rho

    COMP 0
    maxsd   %xmm5, %xmm11           # rho' = max(W0, smalldens)
    movapd  %xmm11, %xmm10          # xmm10 = rho'

    COMP 1
    divsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm0           # vx'

    COMP 2
    divsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm1           # vy'

    COMP 3
    divsd   %xmm10, %xmm11
    movapd  %xmm11, %xmm14          # vz'

    COMP 4
    divsd   %xmm10, %xmm11
    maxsd   %xmm6, %xmm11           # E' = max(W4/rho', smalle)

    # kinetic: 0.5*((vx^2+vy^2)+vz^2)
    movapd  %xmm0, %xmm12
    mulsd   %xmm0, %xmm12
    movapd  %xmm1, %xmm13
    mulsd   %xmm1, %xmm13
    addsd   %xmm13, %xmm12
    movapd  %xmm14, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm15, %xmm12
    movapd  %xmm11, %xmm13
    subsd   %xmm12, %xmm13
    maxsd   %xmm6, %xmm13           # e' = max(E' - ke, smalle)

    movsd   %xmm10, (%rdx)
    movsd   %xmm0, 8(%rdx)
    movsd   %xmm1, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm11, 32(%rdx)
    movsd   %xmm13, 40(%rdx)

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
    .quad 0x8000000000000000, 0
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
