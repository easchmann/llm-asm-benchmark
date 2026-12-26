.section .rodata
.align 8
const_1e99:    .double 1e-99
const_085:     .double 0.85
const_010:     .double 0.1
const_075:     .double 0.75
const_050:     .double 0.5
const_100:     .double 1.0
const_000:     .double 0.0
const_025:     .double 0.25
const_060:     .double 6.0
const_050n:    .double 5.0
const_070:     .double 7.0
const_110:     .double 11.0
const_030:     .double 0.3
const_060d:    .double 0.6
const_1312:    .double 1.083333333333333
const_1e36:    .double 1e-36

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $800, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -424(%rbp)     # tiny
    movsd %xmm1, -432(%rbp)     # smalldens
    movsd %xmm2, -440(%rbp)     # smallpres
    movsd %xmm3, -448(%rbp)     # cvisc
    
    mov $-1, %r10               # c = -1
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_end
    
    # === Flattening function ===
    mov %r10, %r11              # c
    
    # dp = |Q(c+1, PRES) - Q(c-1, PRES)|
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4  # Q(c+1, PRES)
    
    mov %r11, %rax
    add $2, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5  # Q(c-1, PRES)
    
    subsd %xmm5, %xmm4          # dp_signed
    # Get absolute value
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm4
    jge .Ldp_positive
    subsd %xmm4, %xmm7
    movsd %xmm7, %xmm6
    jmp .Ldp_done
.Ldp_positive:
    movsd %xmm4, %xmm6
.Ldp_done:
    # xmm6 = |dp|
    
    # dp2 = |Q(c+2, PRES) - Q(c-2, PRES)|
    mov %r11, %rax
    add $5, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm4  # Q(c+2, PRES)
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    movsd 32(%r13, %rax), %xmm5  # Q(c-2, PRES)
    
    subsd %xmm5, %xmm4
    # Get absolute value
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm4
    jge .Ldp2_positive
    subsd %xmm4, %xmm7
    movsd %xmm7, %xmm7
    jmp .Ldp2_done
.Ldp2_positive:
    movsd %xmm4, %xmm7
.Ldp2_done:
    # xmm7 = |dp2|
    
    # b = dp / max(dp2, 1e-99)
    lea const_1e99(%rip), %rax
    movsd (%rax), %xmm8
    maxsd %xmm7, %xmm8
    movsd %xmm6, %xmm4
    divsd %xmm8, %xmm4          # b = dp/dp2
    
    # z = dp / (gamma * pressure)
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm8  # Q(c, GAMC)
    movsd 32(%r13, %rax), %xmm9  # Q(c, PRES)
    mulsd %xmm8, %xmm9
    movsd %xmm6, %xmm8
    divsd %xmm9, %xmm8          # z = dp/(gamma*pres)
    
    # a = (0.85 - b) / 0.10
    lea const_085(%rip), %rax
    movsd (%rax), %xmm9
    subsd %xmm4, %xmm9
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm9
    # Clamp a to [0, 1]
    xorpd %xmm10, %xmm10
    lea const_100(%rip), %rax
    movsd (%rax), %xmm11
    maxsd %xmm10, %xmm9
    minsd %xmm11, %xmm9         # a clamped
    
    # f = 1.0 initially
    movsd %xmm11, %xmm4         # f = 1.0
    
    # Check if Q(c+1, VELX) < Q(c, VELX)
    mov %r11, %rax
    add $4, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm10  # Q(c+1, VELX)
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm11  # Q(c, VELX)
    
    comisd %xmm10, %xmm11
    jle .Lno_steep_grad
    
    # fz = (0.75 - z) / 0.50
    lea const_075(%rip), %rax
    movsd (%rax), %xmm10
    subsd %xmm8, %xmm10
    lea const_050(%rip), %rax
    movsd (%rax), %xmm12
    divsd %xmm12, %xmm10        # fz
    
    xorpd %xmm12, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm13
    maxsd %xmm12, %xmm10
    minsd %xmm13, %xmm10        # fz clamped
    
    # f = max(a, fz)
    maxsd %xmm10, %xmm9         # max(a, fz)
    minsd %xmm13, %xmm9
    movsd %xmm9, %xmm4          # f
    
.Lno_steep_grad:
    xorpd %xmm12, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm13
    maxsd %xmm12, %xmm4
    minsd %xmm13, %xmm4         # f clamped to [0,1]
    
    # Save flattening factor
    movsd %xmm4, -456(%rbp)     # f for this cell
    
    # === Reconstruction for all 7 variables ===
    xor %r9d, %r9d              # v = 0
    
.Lrecon_loop:
    cmp $7, %r9d
    jge .Lrecon_end
    
    # Load stencil for variable v
    mov %r11, %rax
    sub $2, %rax
    imul $56, %rax
    mov %r13, %rcx
    add %rax, %rcx
    movsd (%rcx, %r9, 8), %xmm0  # s0 = Q(c-2, v)
    
    mov %r11, %rax
    sub $1, %rax
    imul $56, %rax
    mov %r13, %rcx
    add %rax, %rcx
    movsd (%rcx, %r9, 8), %xmm1  # s1
    
    mov %r11, %rax
    imul $56, %rax
    mov %r13, %rcx
    add %rax, %rcx
    movsd (%rcx, %r9, 8), %xmm2  # s2
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    mov %r13, %rcx
    add %rax, %rcx
    movsd (%rcx, %r9, 8), %xmm3  # s3
    
    mov %r11, %rax
    add $2, %rax
    imul $56, %rax
    mov %r13, %rcx
    add %rax, %rcx
    movsd (%rcx, %r9, 8), %xmm5  # s4
    
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm14
    addsd %xmm0, %xmm14
    lea const_070(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm11, %xmm14
    lea const_110(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -464(%rbp)
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    xorpd %xmm14, %xmm14
    subsd %xmm1, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    addsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -472(%rbp)
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    subsd %xmm5, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -480(%rbp)
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm14, %xmm14
    subsd %xmm0, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm1, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -488(%rbp)
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm14
    addsd %xmm1, %xmm14
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm14
    subsd %xmm3, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -496(%rbp)
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    lea const_110(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm2, %xmm14
    mulsd %xmm10, %xmm14
    lea const_070(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm10, %xmm11
    subsd %xmm11, %xmm14
    addsd %xmm5, %xmm14
    addsd %xmm5, %xmm14
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm14
    movsd %xmm14, -504(%rbp)
    
    # Compute smoothness indicators b1, b2, b3
    # b1 = (13/12)*(s0-2*s1+s2)^2 + (1/4)*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm14
    movsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    subsd %xmm10, %xmm14
    addsd %xmm2, %xmm14
    mulsd %xmm14, %xmm14
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm14, %xmm11
    mulsd %xmm10, %xmm11
    
    movsd %xmm0, %xmm14
    movsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    addsd %xmm1, %xmm10
    subsd %xmm10, %xmm14
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm10, %xmm14
    mulsd %xmm14, %xmm14
    lea const_025(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm14, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm12, %xmm11
    movsd %xmm11, -512(%rbp)
    
    # b2 = (13/12)*(s1-2*s2+s3)^2 + (1/4)*(s1-s3)^2
    movsd %xmm1, %xmm14
    movsd %xmm2, %xmm10
    addsd %xmm2, %xmm10
    subsd %xmm10, %xmm14
    addsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm14, %xmm12
    mulsd %xmm10, %xmm12
    
    movsd %xmm1, %xmm14
    subsd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    lea const_025(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm14, %xmm13
    mulsd %xmm10, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm12, -520(%rbp)
    
    # b3 = (13/12)*(s2-2*s3+s4)^2 + (1/4)*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm14
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    subsd %xmm10, %xmm14
    addsd %xmm5, %xmm14
    mulsd %xmm14, %xmm14
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm14, %xmm13
    mulsd %xmm10, %xmm13
    
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    movsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    addsd %xmm3, %xmm10
    subsd %xmm10, %xmm14
    addsd %xmm5, %xmm14
    mulsd %xmm14, %xmm14
    lea const_025(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm14, %xmm15
    mulsd %xmm10, %xmm15
    addsd %xmm15, %xmm13
    movsd %xmm13, -528(%rbp)
    
    # tau = |b1 - b3|
    movsd -512(%rbp), %xmm14
    movsd -528(%rbp), %xmm15
    subsd %xmm15, %xmm14
    xorpd %xmm15, %xmm15
    comisd %xmm15, %xmm14
    jge .Ltau_positive
    subsd %xmm14, %xmm15
    movsd %xmm15, %xmm14
.Ltau_positive:
    movsd %xmm14, -536(%rbp)
    
    # Normalize b values
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm10
    
    movsd -512(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -536(%rbp), %xmm15
    movsd %xmm15, %xmm12
    divsd %xmm14, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm14, -512(%rbp)
    
    movsd -520(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -536(%rbp), %xmm15
    movsd %xmm15, %xmm12
    divsd %xmm14, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm14, -520(%rbp)
    
    movsd -528(%rbp), %xmm14
    addsd %xmm10, %xmm14
    movsd -536(%rbp), %xmm15
    movsd %xmm15, %xmm12
    divsd %xmm14, %xmm12
    lea const_100(%rip), %rax
    movsd (%rax), %xmm14
    addsd %xmm12, %xmm14
    movsd %xmm14, -528(%rbp)
    
    # Weights for up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    movsd -512(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -544(%rbp)
    
    lea const_060d(%rip), %rax
    movsd (%rax), %xmm10
    movsd -520(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -552(%rbp)
    
    lea const_030(%rip), %rax
    movsd (%rax), %xmm10
    movsd -528(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -560(%rbp)
    
    movsd -544(%rbp), %xmm12
    movsd -552(%rbp), %xmm13
    movsd -560(%rbp), %xmm14
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    movsd %xmm12, -568(%rbp)
    
    # up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3
    movsd -544(%rbp), %xmm14
    movsd -568(%rbp), %xmm15
    divsd %xmm15, %xmm14
    movsd -464(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    
    movsd -552(%rbp), %xmm12
    movsd -568(%rbp), %xmm15
    divsd %xmm15, %xmm12
    movsd -472(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm14
    
    movsd -560(%rbp), %xmm12
    movsd -568(%rbp), %xmm15
    divsd %xmm15, %xmm12
    movsd -480(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm14
    movsd %xmm14, -576(%rbp)
    
    # Weights for um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3
    lea const_030(%rip), %rax
    movsd (%rax), %xmm10
    movsd -512(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -544(%rbp)
    
    lea const_060d(%rip), %rax
    movsd (%rax), %xmm10
    movsd -520(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -552(%rbp)
    
    lea const_010(%rip), %rax
    movsd (%rax), %xmm10
    movsd -528(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm14, -560(%rbp)
    
    movsd -544(%rbp), %xmm12
    movsd -552(%rbp), %xmm13
    movsd -560(%rbp), %xmm14
    addsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    movsd %xmm12, -568(%rbp)
    
    # um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3
    movsd -544(%rbp), %xmm14
    movsd -568(%rbp), %xmm15
    divsd %xmm15, %xmm14
    movsd -488(%rbp), %xmm12
    mulsd %xmm12, %xmm14
    
    movsd -552(%rbp), %xmm12
    movsd -568(%rbp), %xmm15
    divsd %xmm15, %xmm12
    movsd -496(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm14
    
    movsd -560(%rbp), %xmm12
    movsd -568(%rbp), %xmm15
    divsd %xmm15, %xmm12
    movsd -504(%rbp), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm12, %xmm14
    movsd %xmm14, -584(%rbp)
    
    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
    movsd -456(%rbp), %xmm10
    lea const_100(%rip), %rax
    movsd (%rax), %xmm11
    subsd %xmm10, %xmm11
    
    movsd -584(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm14
    movsd %xmm14, -584(%rbp)
    
    movsd -576(%rbp), %xmm14
    mulsd %xmm10, %xmm14
    movsd %xmm2, %xmm12
    mulsd %xmm11, %xmm12
    addsd %xmm12, %xmm14
    movsd %xmm14, -576(%rbp)
    
    # Monotonicity check: if (up-s2)*(s2-um) <= 0
    movsd -576(%rbp), %xmm14
    subsd %xmm2, %xmm14
    movsd %xmm2, %xmm12
    movsd -584(%rbp), %xmm15
    subsd %xmm15, %xmm12
    mulsd %xmm12, %xmm14
    
    xorpd %xmm12, %xmm12
    comisd %xmm12, %xmm14
    jle .Lmonotonic_ok
    movsd %xmm2, %xmm14
    movsd %xmm14, -584(%rbp)
    movsd %xmm14, -576(%rbp)
.Lmonotonic_ok:
    
    # Store qm[v] and qp[v]
    movsd -584(%rbp), %xmm14
    movsd %xmm14, 56(%rsp, %r9, 8)
    movsd -576(%rbp), %xmm14
    movsd %xmm14, 112(%rsp, %r9, 8)
    
    inc %r9d
    jmp .Lrecon_loop
    
.Lrecon_end:
    
    # Apply density and pressure thresholds
    movsd -432(%rbp), %xmm0
    movsd 56(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqm_dens_ok
    movsd %xmm0, 56(%rsp)
.Lqm_dens_ok:
    
    movsd -440(%rbp), %xmm0
    movsd 88(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqm_pres_ok
    movsd %xmm0, 88(%rsp)
.Lqm_pres_ok:
    
    movsd -432(%rbp), %xmm0
    movsd 112(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqp_dens_ok
    movsd %xmm0, 112(%rsp)
.Lqp_dens_ok:
    
    movsd -440(%rbp), %xmm0
    movsd 144(%rsp), %xmm1
    comisd %xmm1, %xmm0
    jle .Lqp_pres_ok
    movsd %xmm0, 144(%rsp)
.Lqp_pres_ok:
    
    # Skip flux computation if c < 0
    cmp $0, %r10
    jl .Lskip_flux_comp
    
    # === Cons for prevp (left) ===
    lea (%rsp), %rax
    lea 208(%rsp), %r8
    
    movsd (%rax), %xmm0
    movsd %xmm0, (%r8)
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r8)
    
    movsd (%rax), %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%r8)
    
    movsd (%rax), %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%r8)
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    lea const_050(%rip), %rcx
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%r8)
    
    # === Cons for qm (right) ===
    lea 56(%rsp), %rax
    lea 248(%rsp), %r8
    
    movsd (%rax), %xmm0
    movsd %xmm0, (%r8)
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r8)
    
    movsd (%rax), %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%r8)
    
    movsd (%rax), %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%r8)
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    lea const_050(%rip), %rcx
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%r8)
    
    # === phys for prevp ===
    lea (%rsp), %rax
    lea 208(%rsp), %r8
    lea 288(%rsp), %r9
    
    movsd 8(%rax), %xmm0
    mov $5, %ecx
.Lphys_l_loop:
    dec %ecx
    movsd (%r8, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)
    cmp $0, %ecx
    jne .Lphys_l_loop
    
    movsd 32(%rax), %xmm1
    movsd 8(%r9), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r9)
    
    movsd 32(%r8), %xmm1
    movsd 32(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%r9)
    
    # === phys for qm ===
    lea 56(%rsp), %rax
    lea 248(%rsp), %r8
    lea 328(%rsp), %r9
    
    movsd 8(%rax), %xmm0
    mov $5, %ecx
.Lphys_r_loop:
    dec %ecx
    movsd (%r8, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)
    cmp $0, %ecx
    jne .Lphys_r_loop
    
    movsd 32(%rax), %xmm1
    movsd 8(%r9), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r9)
    
    movsd 32(%r8), %xmm1
    movsd 32(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%r9)
    
    # Check minimum for riemann
    lea (%rsp), %rax
    movsd (%rax), %xmm0
    movsd 32(%rax), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 88(%rsp), %xmm3
    
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    minsd %xmm3, %xmm0
    
    movsd -424(%rbp), %xmm1
    comisd %xmm0, %xmm1
    jle .Lmin_ok
    # All flux = 0
    mov $5, %ecx
    xorpd %xmm0, %xmm0
    mov %r10, %rax
    imul $5, %rax
    add %rbx, %rax
.Lzero_flux:
    movsd %xmm0, (%rax, %rcx, 8)
    dec %ecx
    cmp $-1, %ecx
    jne .Lzero_flux
    jmp .Lskip_flux_comp
    
.Lmin_ok:
    # Compute wave speeds
    lea (%rsp), %rax
    lea 56(%rsp), %r8
    
    movsd 40(%rax), %xmm0
    movsd 32(%rax), %xmm1
    movsd (%rax), %xmm2
    mulsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1
    
    movsd 40(%r8), %xmm0
    movsd 32(%r8), %xmm2
    movsd (%r8), %xmm3
    mulsd %xmm0, %xmm2
    divsd %xmm3, %xmm2
    sqrtsd %xmm2, %xmm2
    
    movsd 8(%rax), %xmm0
    subsd %xmm1, %xmm0
    movsd 8(%r8), %xmm3
    subsd %xmm2, %xmm3
    minsd %xmm3, %xmm0
    
    movsd 8(%rax), %xmm4
    addsd %xmm1, %xmm4
    movsd 8(%r8), %xmm3
    addsd %xmm2, %xmm3
    maxsd %xmm3, %xmm4
    
    # HLL flux calculation
    lea 288(%rsp), %rax
    lea 328(%rsp), %r9
    lea 208(%rsp), %r11
    lea 248(%rsp), %r12
    lea 168(%rsp), %r13
    
    mov $5, %edx
    
.Lhll_calc:
    dec %edx
    
    movsd (%rax, %rdx, 8), %xmm2
    mulsd %xmm4, %xmm2
    
    movsd (%r9, %rdx, 8), %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm2
    
    movsd (%r12, %rdx, 8), %xmm3
    movsd (%r11, %rdx, 8), %xmm5
    subsd %xmm5, %xmm3
    mulsd %xmm0, %xmm3
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm4, %xmm3
    subsd %xmm0, %xmm3
    divsd %xmm3, %xmm2
    
    movsd %xmm2, (%r13, %rdx, 8)
    
    cmp $0, %edx
    jne .Lhll_calc
    
    # Copy F to flux output
    mov %r10, %rax
    imul $5, %rax
    mov %rbx, %rcx
    add %rax, %rcx
    mov $5, %edx
.Lcopy_flux:
    dec %edx
    movsd 168(%rsp, %rdx, 8), %xmm0
    movsd %xmm0, (%rcx, %rdx, 8)
    cmp $0, %edx
    jne .Lcopy_flux
    
.Lskip_flux_comp:
    
    # Copy qp to prevp
    lea 112(%rsp), %rax
    lea (%rsp), %r8
    mov $7, %ecx
.Lcopy_prevp:
    dec %ecx
    movsd (%rax, %rcx, 8), %xmm0
    movsd %xmm0, (%r8, %rcx, 8)
    cmp $0, %ecx
    jne .Lcopy_prevp
    
    inc %r10
    jmp .Lmain_loop
    
.Lmain_end:
    
    add $800, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
