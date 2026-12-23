    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# Compute one conserved component into xmm11:
#   xmm11 = c1*rho0*s0[off] + c2*rho*s[off] - k*(flux[5+v] - flux[v])
.macro COMP off, foff
    movsd   \off(%rsi), %xmm11
    mulsd   %xmm9, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   \off(%rdx), %xmm12
    mulsd   %xmm10, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm11
    movsd   40+\foff(%rcx), %xmm12
    subsd   \foff(%rcx), %xmm12
    mulsd   %xmm7, %xmm12
    subsd   %xmm12, %xmm11
.endm

spark_rkupdate:
    # rdi=n, rsi=s0, rdx=s, rcx=flux
    # xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle
    testq   %rdi, %rdi
    jle     .Ldone
    movapd  %xmm0, %xmm7
    divsd   %xmm1, %xmm7            # dt/dx
    mulsd   %xmm4, %xmm7            # k = c3*dt/dx
    movsd   .Lhalf(%rip), %xmm15

.Lloop:
    movsd   (%rsi), %xmm9           # rho0
    movsd   (%rdx), %xmm10          # rho
    # mass
    movapd  %xmm9, %xmm8
    mulsd   %xmm2, %xmm8
    movapd  %xmm10, %xmm12
    mulsd   %xmm3, %xmm12
    addsd   %xmm12, %xmm8
    movsd   40(%rcx), %xmm12
    subsd   (%rcx), %xmm12
    mulsd   %xmm7, %xmm12
    subsd   %xmm12, %xmm8
    maxsd   %xmm5, %xmm8            # rhonew = max(mass, smalldens)

    # x-velocity
    COMP    8, 8
    divsd   %xmm8, %xmm11
    movapd  %xmm11, %xmm13
    # y-velocity
    COMP    16, 16
    divsd   %xmm8, %xmm11
    movapd  %xmm11, %xmm14
    # z-velocity
    COMP    24, 24
    divsd   %xmm8, %xmm11
    movapd  %xmm11, %xmm1
    # energy
    COMP    32, 32
    divsd   %xmm8, %xmm11
    maxsd   %xmm6, %xmm11           # E = max(e/rho, smalle)

    # kinetic energy
    movapd  %xmm13, %xmm0
    mulsd   %xmm13, %xmm0
    movapd  %xmm14, %xmm12
    mulsd   %xmm14, %xmm12
    addsd   %xmm12, %xmm0
    movapd  %xmm1, %xmm12
    mulsd   %xmm1, %xmm12
    addsd   %xmm12, %xmm0
    mulsd   %xmm15, %xmm0
    movapd  %xmm11, %xmm12
    subsd   %xmm0, %xmm12
    maxsd   %xmm6, %xmm12           # eint = max(E - ke, smalle)

    movsd   %xmm8, (%rdx)
    movsd   %xmm13, 8(%rdx)
    movsd   %xmm14, 16(%rdx)
    movsd   %xmm1, 24(%rdx)
    movsd   %xmm11, 32(%rdx)
    movsd   %xmm12, 40(%rdx)

    addq    $48, %rsi
    addq    $48, %rdx
    addq    $40, %rcx
    decq    %rdi
    jnz     .Lloop

.Ldone:
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
