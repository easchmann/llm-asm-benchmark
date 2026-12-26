    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .equ O_TINY,     0
    .equ O_HYBRID,   8
    .equ O_LRHO,    16
    .equ O_LU,      24
    .equ O_LV,      32
    .equ O_LW,      40
    .equ O_LP,      48
    .equ O_LC,      56
    .equ O_LE,      64
    .equ O_RRHO,    72
    .equ O_RU,      80
    .equ O_RV,      88
    .equ O_RW,      96
    .equ O_RP,     104
    .equ O_RC,     112
    .equ O_RE,     120
    .equ O_SL,     128
    .equ O_SR,     136
    .equ O_QS,     144
    .equ O_PS,     152
    .equ O_S,      160
    .equ O_R,      168
    .equ O_DEN,    176
    .equ O_STARRHO,184
    .equ O_UCL,    192
    .equ O_UCR,    232
    .equ O_PFL,    272
    .equ O_PFR,    312

spark_riemann:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $512, %rsp

    movsd %xmm0, O_TINY(%rsp)
    movq %r8, O_HYBRID(%rsp)

    # Left state: qp[7*f].  Right state: qm[7*(f+1)].
    movq %rdx, %r12
    leaq 56(%rsi), %r13
    movq %r9, %r14
    movq %rcx, %r15
    leaq 1(%rdi), %rbx             # n+1 faces

.Lface_loop:
    # Zero the flux if a positive density or pressure is below tiny.
    xorpd %xmm2, %xmm2

    movsd 0(%r12), %xmm1
    comisd O_TINY(%rsp), %xmm1
    jae 1f
    comisd %xmm2, %xmm1
    ja .Lzero_flux
1:
    movsd 32(%r12), %xmm1
    comisd O_TINY(%rsp), %xmm1
    jae 2f
    comisd %xmm2, %xmm1
    ja .Lzero_flux
2:
    movsd 0(%r13), %xmm1
    comisd O_TINY(%rsp), %xmm1
    jae 3f
    comisd %xmm2, %xmm1
    ja .Lzero_flux
3:
    movsd 32(%r13), %xmm1
    comisd O_TINY(%rsp), %xmm1
    jae 4f
    comisd %xmm2, %xmm1
    ja .Lzero_flux
4:

    # Left state: rho, velocity, pressure, sound speed and total energy.
    movsd 0(%r12), %xmm0
    movsd 8(%r12), %xmm1
    movsd 16(%r12), %xmm2
    movsd 24(%r12), %xmm3
    movsd 32(%r12), %xmm4
    movsd %xmm0, O_LRHO(%rsp)
    movsd %xmm1, O_LU(%rsp)
    movsd %xmm2, O_LV(%rsp)
    movsd %xmm3, O_LW(%rsp)
    movsd %xmm4, O_LP(%rsp)

    movsd 40(%r12), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5
    movsd %xmm5, O_LC(%rsp)

    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    addsd 48(%r12), %xmm5
    movsd %xmm5, O_LE(%rsp)

    # Left conserved vector.
    movsd %xmm0, O_UCL(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6             # rho*u
    movsd %xmm6, O_UCL+8(%rsp)
    movsd %xmm6, O_PFL(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, O_UCL+16(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, O_UCL+24(%rsp)
    movsd O_LE(%rsp), %xmm7
    movsd %xmm7, O_UCL+32(%rsp)

    # Left physical flux.
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, O_PFL+8(%rsp)
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, O_PFL+16(%rsp)
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, O_PFL+24(%rsp)
    movsd O_LE(%rsp), %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, O_PFL+32(%rsp)

    # Right state: rho, velocity, pressure, sound speed and total energy.
    movsd 0(%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd 16(%r13), %xmm2
    movsd 24(%r13), %xmm3
    movsd 32(%r13), %xmm4
    movsd %xmm0, O_RRHO(%rsp)
    movsd %xmm1, O_RU(%rsp)
    movsd %xmm2, O_RV(%rsp)
    movsd %xmm3, O_RW(%rsp)
    movsd %xmm4, O_RP(%rsp)

    movsd 40(%r13), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm5
    movsd %xmm5, O_RC(%rsp)

    movsd %xmm1, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm2, %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm3, %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm0, %xmm5
    mulsd .Lhalf(%rip), %xmm5
    addsd 48(%r13), %xmm5
    movsd %xmm5, O_RE(%rsp)

    # Right conserved vector.
    movsd %xmm0, O_UCR(%rsp)
    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6             # rho*u
    movsd %xmm6, O_UCR+8(%rsp)
    movsd %xmm6, O_PFR(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, O_UCR+16(%rsp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, O_UCR+24(%rsp)
    movsd O_RE(%rsp), %xmm7
    movsd %xmm7, O_UCR+32(%rsp)

    # Right physical flux.
    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, O_PFR+8(%rsp)
    movsd %xmm6, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, O_PFR+16(%rsp)
    movsd %xmm6, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, O_PFR+24(%rsp)
    movsd O_RE(%rsp), %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, O_PFR+32(%rsp)

    # Davis wave-speed estimates.
    movsd O_LU(%rsp), %xmm0
    subsd O_LC(%rsp), %xmm0
    movsd O_RU(%rsp), %xmm1
    subsd O_RC(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, O_SL(%rsp)

    movsd O_LU(%rsp), %xmm0
    addsd O_LC(%rsp), %xmm0
    movsd O_RU(%rsp), %xmm1
    addsd O_RC(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, O_SR(%rsp)

    # Select HLLE when requested and either adjacent shock flag is set.
    cmpq $0, O_HYBRID(%rsp)
    je .Luse_hllc
    movq 0(%r15), %rax
    orq 8(%r15), %rax
    testq %rax, %rax
    jne .Luse_hlle
    jmp .Luse_hllc

.Luse_hlle:
    xorpd %xmm1, %xmm1
    movsd O_SL(%rsp), %xmm0
    comisd %xmm1, %xmm0
    ja .Lcopy_fl                    # SL > 0

    movsd O_SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jb .Lcopy_fr                    # SR < 0

    # HLLE flux, component by component.
    movsd O_SR(%rsp), %xmm7
    movsd O_SL(%rsp), %xmm6
    movsd %xmm7, %xmm5
    mulsd %xmm6, %xmm5              # SR*SL
    movsd %xmm7, %xmm4
    subsd %xmm6, %xmm4              # SR-SL
    xorl %ecx, %ecx

.Lhlle_components:
    movsd O_PFL(%rsp,%rcx), %xmm0
    mulsd %xmm7, %xmm0
    movsd O_PFR(%rsp,%rcx), %xmm1
    mulsd %xmm6, %xmm1
    subsd %xmm1, %xmm0
    movsd O_UCR(%rsp,%rcx), %xmm1
    subsd O_UCL(%rsp,%rcx), %xmm1
    mulsd %xmm5, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 0(%r14,%rcx)
    addq $8, %rcx
    cmpq $40, %rcx
    jne .Lhlle_components
    jmp .Ladvance

.Luse_hllc:
    xorpd %xmm1, %xmm1
    movsd O_SL(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lcopy_fl                   # SL >= 0

    # xmm2 = SR-uR, xmm3 = SL-uL.
    movsd O_SR(%rsp), %xmm2
    subsd O_RU(%rsp), %xmm2
    movsd O_SL(%rsp), %xmm3
    subsd O_LU(%rsp), %xmm3

    # Contact speed qs.
    movsd O_UCR+8(%rsp), %xmm0
    mulsd %xmm2, %xmm0
    movsd O_UCL+8(%rsp), %xmm1
    mulsd %xmm3, %xmm1
    subsd %xmm1, %xmm0
    addsd O_LP(%rsp), %xmm0
    subsd O_RP(%rsp), %xmm0

    movsd O_RRHO(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    movsd O_LRHO(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm0
    movsd %xmm0, O_QS(%rsp)

    # Contact pressure ps.
    movsd O_LRHO(%rsp), %xmm0
    movsd O_SL(%rsp), %xmm1
    subsd O_LU(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    movsd O_QS(%rsp), %xmm1
    subsd O_LU(%rsp), %xmm1
    mulsd %xmm1, %xmm0
    addsd O_LP(%rsp), %xmm0
    movsd %xmm0, O_PS(%rsp)

    xorpd %xmm1, %xmm1
    movsd O_QS(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lstar_left                 # qs >= 0

    movsd O_SR(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lstar_right                # qs < 0 and SR >= 0
    jmp .Lcopy_fr                   # SR < 0

.Lstar_left:
    movsd O_SL(%rsp), %xmm0
    movsd %xmm0, O_S(%rsp)
    movq %r12, %rax                 # Selected original state
    leaq O_UCL(%rsp), %rcx          # Selected conserved vector
    leaq O_PFL(%rsp), %rdx          # Selected physical flux
    leaq O_LE(%rsp), %rsi           # Selected total energy
    jmp .Lstar_common

.Lstar_right:
    movsd O_SR(%rsp), %xmm0
    movsd %xmm0, O_S(%rsp)
    movq %r13, %rax
    leaq O_UCR(%rsp), %rcx
    leaq O_PFR(%rsp), %rdx
    leaq O_RE(%rsp), %rsi

.Lstar_common:
    # r = (S-u)/(S-qs), retaining S-qs for the energy star state.
    movsd O_S(%rsp), %xmm0
    subsd O_QS(%rsp), %xmm0
    movsd %xmm0, O_DEN(%rsp)
    movsd O_S(%rsp), %xmm1
    subsd 8(%rax), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, O_R(%rsp)

    # Mass component: star density is rho*r.
    movsd 0(%rax), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, O_STARRHO(%rsp)
    subsd 0(%rcx), %xmm2
    mulsd O_S(%rsp), %xmm2
    addsd 0(%rdx), %xmm2
    movsd %xmm2, 0(%r14)

    # x-momentum: star value is rho*r*qs.
    movsd O_STARRHO(%rsp), %xmm2
    mulsd O_QS(%rsp), %xmm2
    subsd 8(%rcx), %xmm2
    mulsd O_S(%rsp), %xmm2
    addsd 8(%rdx), %xmm2
    movsd %xmm2, 8(%r14)

    # y-momentum: star value is rho*v*r.
    movsd 0(%rax), %xmm2
    mulsd 16(%rax), %xmm2
    mulsd O_R(%rsp), %xmm2
    subsd 16(%rcx), %xmm2
    mulsd O_S(%rsp), %xmm2
    addsd 16(%rdx), %xmm2
    movsd %xmm2, 16(%r14)

    # z-momentum: star value is rho*w*r.
    movsd 0(%rax), %xmm2
    mulsd 24(%rax), %xmm2
    mulsd O_R(%rsp), %xmm2
    subsd 24(%rcx), %xmm2
    mulsd O_S(%rsp), %xmm2
    addsd 24(%rdx), %xmm2
    movsd %xmm2, 24(%r14)

    # Energy: E*r + (ps*qs-p*u)/(S-qs), then F+S*(star-U).
    movsd 0(%rsi), %xmm2
    mulsd O_R(%rsp), %xmm2
    movsd O_PS(%rsp), %xmm3
    mulsd O_QS(%rsp), %xmm3
    movsd 32(%rax), %xmm4
    mulsd 8(%rax), %xmm4
    subsd %xmm4, %xmm3
    divsd O_DEN(%rsp), %xmm3
    addsd %xmm3, %xmm2
    subsd 32(%rcx), %xmm2
    mulsd O_S(%rsp), %xmm2
    addsd 32(%rdx), %xmm2
    movsd %xmm2, 32(%r14)
    jmp .Ladvance

.Lcopy_fl:
    leaq O_PFL(%rsp), %rax
    jmp .Lcopy_physical

.Lcopy_fr:
    leaq O_PFR(%rsp), %rax

.Lcopy_physical:
    movsd 0(%rax), %xmm0
    movsd %xmm0, 0(%r14)
    movsd 8(%rax), %xmm0
    movsd %xmm0, 8(%r14)
    movsd 16(%rax), %xmm0
    movsd %xmm0, 16(%r14)
    movsd 24(%rax), %xmm0
    movsd %xmm0, 24(%r14)
    movsd 32(%rax), %xmm0
    movsd %xmm0, 32(%r14)
    jmp .Ladvance

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%r14)
    movsd %xmm0, 8(%r14)
    movsd %xmm0, 16(%r14)
    movsd %xmm0, 24(%r14)
    movsd %xmm0, 32(%r14)

.Ladvance:
    addq $56, %r12
    addq $56, %r13
    addq $8, %r15
    addq $40, %r14
    decq %rbx
    jnz .Lface_loop

    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
