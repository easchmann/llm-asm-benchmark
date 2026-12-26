    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

# rdi = n, rsi = s0, rdx = s, rcx = flux
# xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
# xmm5 = smalldens, xmm6 = smalle

# Compute conserved component at byte offset \off (v>=1) into \dst
.macro COMP off, foff, dst
    movsd   \off(%rsi), \dst
    mulsd   %xmm7, \dst            # a[DENS]*a[v]
    mulsd   %xmm2, \dst            # c1*u0
    movsd   \off(%rdx), %xmm10
    mulsd   %xmm8, %xmm10          # b[DENS]*b[v]
    mulsd   %xmm3, %xmm10          # c2*us
    addsd   %xmm10, \dst           # c1*u0 + c2*us
    movsd   40+\foff(%rcx), %xmm10 # fr[v]
    subsd   \foff(%rcx), %xmm10    # fr - fl
    mulsd   %xmm0, %xmm10          # r*(fr-fl)
    mulsd   %xmm4, %xmm10          # c3*(r*(fr-fl))
    subsd   %xmm10, \dst           # + c3 * -(...)
.endm

spark_rkupdate:
    divsd   %xmm1, %xmm0           # r = dt/dx
    movsd   .Lhalf(%rip), %xmm1    # 0.5
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movsd   0(%rsi), %xmm7         # a[DENS]
    movsd   0(%rdx), %xmm8         # b[DENS]

    # v = 0
    movapd  %xmm7, %xmm11
    mulsd   %xmm2, %xmm11
    movapd  %xmm8, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm11
    movsd   40(%rcx), %xmm10
    subsd   0(%rcx), %xmm10
    mulsd   %xmm0, %xmm10
    mulsd   %xmm4, %xmm10
    subsd   %xmm10, %xmm11

    COMP    8, 8, %xmm12
    COMP    16, 16, %xmm13
    COMP    24, 24, %xmm14
    COMP    32, 32, %xmm15

    # rho = u0 > smalldens ? u0 : smalldens
    maxsd   %xmm5, %xmm11
    divsd   %xmm11, %xmm12         # vx
    divsd   %xmm11, %xmm13         # vy
    divsd   %xmm11, %xmm14         # vz
    divsd   %xmm11, %xmm15         # e
    movapd  %xmm6, %xmm9
    maxsd   %xmm15, %xmm9          # e = smalle > e ? smalle : e

    movapd  %xmm12, %xmm10
    mulsd   %xmm12, %xmm10
    movapd  %xmm13, %xmm7
    mulsd   %xmm13, %xmm7
    addsd   %xmm7, %xmm10
    movapd  %xmm14, %xmm7
    mulsd   %xmm14, %xmm7
    addsd   %xmm7, %xmm10
    mulsd   %xmm1, %xmm10          # 0.5*(...)
    movapd  %xmm9, %xmm7
    subsd   %xmm10, %xmm7          # ei
    movapd  %xmm6, %xmm8
    maxsd   %xmm7, %xmm8           # smalle > ei ? smalle : ei

    movsd   %xmm11, 0(%rdx)
    movsd   %xmm12, 8(%rdx)
    movsd   %xmm13, 16(%rdx)
    movsd   %xmm14, 24(%rdx)
    movsd   %xmm9, 32(%rdx)
    movsd   %xmm8, 40(%rdx)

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
