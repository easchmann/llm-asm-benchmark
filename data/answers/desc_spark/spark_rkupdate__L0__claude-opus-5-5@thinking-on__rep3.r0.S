    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function
# rdi=n, rsi=s0, rdx=s, rcx=flux
# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
spark_rkupdate:
    divsd   %xmm1, %xmm0            # r = dt/dx
    movabsq $0x3FE0000000000000, %rax
    movq    %rax, %xmm1             # 0.5

.macro COMP dst, voff, foff
    movsd   \voff(%rsi), \dst
    mulsd   %xmm10, \dst            # a0*a[v]
    mulsd   %xmm2, \dst             # c1*u0
    movsd   \voff(%rdx), %xmm8
    mulsd   %xmm11, %xmm8           # b0*b[v]
    mulsd   %xmm3, %xmm8            # c2*us
    addsd   %xmm8, \dst
    movsd   40+\foff(%rcx), %xmm9
    subsd   \foff(%rcx), %xmm9      # fr-fl
    mulsd   %xmm0, %xmm9            # r*(..)
    mulsd   %xmm4, %xmm9            # c3*(..)
    subsd   %xmm9, \dst
.endm

.Lloop:
    movsd   (%rsi), %xmm10          # a0
    movsd   (%rdx), %xmm11          # b0

    movapd  %xmm10, %xmm7
    mulsd   %xmm2, %xmm7            # c1*a0
    movapd  %xmm11, %xmm8
    mulsd   %xmm3, %xmm8            # c2*b0
    addsd   %xmm8, %xmm7
    movsd   40(%rcx), %xmm9
    subsd   (%rcx), %xmm9
    mulsd   %xmm0, %xmm9
    mulsd   %xmm4, %xmm9
    subsd   %xmm9, %xmm7            # u[0]

    COMP    %xmm12, 8, 8
    COMP    %xmm13, 16, 16
    COMP    %xmm14, 24, 24
    COMP    %xmm15, 32, 32

    maxsd   %xmm5, %xmm7            # rho = u0 > smalldens ? u0 : smalldens
    divsd   %xmm7, %xmm12           # vx
    divsd   %xmm7, %xmm13           # vy
    divsd   %xmm7, %xmm14           # vz
    divsd   %xmm7, %xmm15           # e
    movapd  %xmm6, %xmm8
    maxsd   %xmm15, %xmm8           # e = smalle > e ? smalle : e

    movapd  %xmm12, %xmm9
    mulsd   %xmm12, %xmm9
    movapd  %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm14, %xmm11
    mulsd   %xmm14, %xmm11
    addsd   %xmm11, %xmm9
    mulsd   %xmm1, %xmm9            # 0.5*(...)
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10           # ei
    movapd  %xmm6, %xmm11
    maxsd   %xmm10, %xmm11          # smalle > ei ? smalle : ei

    movsd   %xmm7, (%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm8, 32(%rdx)
    movsd   %xmm11, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop
    ret
    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
