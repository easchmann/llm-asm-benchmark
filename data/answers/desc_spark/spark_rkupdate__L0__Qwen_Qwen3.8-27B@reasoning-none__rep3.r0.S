    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# ABI: rdi=n, rsi=s0, rdx=s, rcx=flux
#      xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

spark_rkupdate:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r10
    push    %r11

    divsd   %xmm1, %xmm0            # xmm0 = r = dt/dx
    movapd  %xmm0, %xmm8            # xmm8 = r
    movapd  %xmm2, %xmm9            # xmm9 = c1
    movapd  %xmm3, %xmm10           # xmm10 = c2
    movapd  %xmm4, %xmm11           # xmm11 = c3
    movapd  %xmm5, %xmm12           # xmm12 = smalldens
    movapd  %xmm6, %xmm13           # xmm13 = smalle

    movq    %rdi, %r15
    xorl    %r12d, %r12d
    cmpq    %r15, %r12
    je      .Lend

.Lloop:
    leaq    (%rsi,%r12,6), %rbx
    leaq    (%rdx,%r12,6), %r10
    leaq    (%rcx,%r12,5), %r11
    leaq    40(%rcx,%r12,5), %r14

    # u0: xmm16=rho0, xmm17=rho0*vx, xmm15=rho0*vy, xmm14=rho0*vz, xmm7=rho0*e
    movsd   0(%rbx),  %xmm16
    movsd   8(%rbx),  %xmm17
    movsd   16(%rbx), %xmm15
    movsd   24(%rbx), %xmm14
    movsd   32(%rbx), %xmm7
    mulsd   %xmm16, %xmm17
    mulsd   %xmm16, %xmm15
    mulsd   %xmm16, %xmm14
    mulsd   %xmm16, %xmm7

    # us: xmm1=rho_s, xmm0=rho_s*vx, xmm2=rho_s*vy, xmm3=rho_s*vz, xmm4=rho_s*e
    movsd   0(%r10),  %xmm1
    movsd   8(%r10),  %xmm0
    movsd   16(%r10), %xmm2
    movsd   24(%r10), %xmm3
    movsd   32(%r10), %xmm4
    mulsd   %xmm1, %xmm0
    mulsd   %xmm1, %xmm2
    mulsd   %xmm1, %xmm3
    mulsd   %xmm1, %xmm4

    # u[0]
    movsd   0(%r11), %xmm5
    movsd   0(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    negsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm16
    addsd   %xmm10, %xmm16    # c2*us[0] = xmm10*xmm1, not xmm16!
    # FIX: need c2*us[0] = xmm10 * xmm1
    mulsd   %xmm10, %xmm1
    addsd   %xmm1, %xmm16
    addsd   %xmm6, %xmm16     # u[0]

    # u[1]
    movsd   8(%r11), %xmm5
    movsd   8(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    negsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm17
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm17
    addsd   %xmm6, %xmm17     # u[1]

    # u[2]
    movsd   16(%r11), %xmm5
    movsd   16(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    negsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm15
    mulsd   %xmm10, %xmm2
    addsd   %xmm2, %xmm15
    addsd   %xmm6, %xmm15     # u[2]

    # u[3]
    movsd   24(%r11), %xmm5
    movsd   24(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    negsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm14
    mulsd   %xmm10, %xmm3
    addsd   %xmm3, %xmm14
    addsd   %xmm6, %xmm14     # u[3]

    # u[4]
    movsd   32(%r11), %xmm5
    movsd   32(%r14), %xmm6
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    negsd   %xmm6, %xmm6
    mulsd   %xmm9, %xmm7
    mulsd   %xmm10, %xmm4
    addsd   %xmm4, %xmm7
    addsd   %xmm6, %xmm7      # u[4]

    # rho
    maxsd   %xmm12, %xmm16    # xmm16 = rho

    # Save u[1],u[2],u[3] for velocity computation
    movapd  %xmm17, %xmm5
    movapd  %xmm15, %xmm6
    movapd  %xmm14, %xmm3

    divsd   %xmm16, %xmm5     # vx
    divsd   %xmm16, %xmm6     # vy
    divsd   %xmm16, %xmm3     # vz

    divsd   %xmm16, %xmm7     # e
    maxsd   %xmm13, %xmm7     # e = max(smalle,e)

    # kinetic energy
    mulsd   %xmm5, %xmm0
    mulsd   %xmm6, %xmm2
    mulsd   %xmm3, %xmm1
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0
    mulsd   .Lhalf(%rip), %xmm0

    subsd   %xmm0, %xmm7      # ei = e - ke
    maxsd   %xmm13, %xmm7     # eint

    movsd   %xmm16, 0(%r10)
    movsd   %xmm5,  8(%r10)
    movsd   %xmm6,  16(%r10)
    movsd   %xmm3,  24(%r10)
    movsd   %xmm7,  40(%r10)

    incq    %r12
    cmpq    %r15, %r12
    jl      .Lloop

.Lend:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.Lhalf:
    .quad   0x3FE0000000000000
    .size spark_rkupdate, .-spark_rkupdate
