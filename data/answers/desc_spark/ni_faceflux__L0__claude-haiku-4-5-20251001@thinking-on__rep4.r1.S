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
    sub $512, %rsp
    
    mov %rdi, %r12              # r12 = n
    mov %rsi, %r13              # r13 = q
    mov %rdx, %r14              # r14 = shock
    mov %rcx, %r15              # r15 = hybrid
    mov %r8, %rbx               # rbx = flux
    
    movsd %xmm0, -424(%rbp)     # tiny
    movsd %xmm1, -432(%rbp)     # smalldens
    movsd %xmm2, -440(%rbp)     # smallpres
    movsd %xmm3, -448(%rbp)     # cvisc
    
    # Stack layout (relative to %rsp):
    # 0-56:     prevp[7]
    # 56-112:   qm[7]
    # 112-168:  qp[7]
    # 168-208:  F[5]
    # 208-248:  ul[5]
    # 248-288:  ur[5]
    # 288-328:  fl[5]
    # 328-368:  fr[5]
    # 368-408:  us[5]
    
    mov $-1, %r10               # c = -1
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_end
    
    # === Flattening function ===
    mov %r10, %r11              # c
    
    # dp = |Q(c+1, PRES) - Q(c-1, PRES)|
    mov %r11, %rax
    add $4, %rax                # c+4 (since index is i+3, so (c+1)+3 = c+4)
    imul $56, %rax              # 56*(c+4)
    movsd (%r13, %rax), %xmm4   # Q(c+1, 0)
    
    mov %r11, %rax
    add $2, %rax                # c+2
    imul $56, %rax
    movsd (%r13, %rax), %xmm5   # Q(c-1, 0)
    
    subsd %xmm5, %xmm4          # dp_signed
    movsd %xmm4, %xmm6
    andpd %xmm6, %xmm6
    comisd %xmm6, %xmm4
    jl .Ldp_neg
    movsd %xmm4, %xmm6
    jmp .Ldp_done
.Ldp_neg:
    negsd %xmm4
    movsd %xmm4, %xmm6
.Ldp_done:
    # xmm6 = |dp|
    
    # dp2 = |Q(c+2, PRES) - Q(c-2, PRES)|
    mov %r11, %rax
    add $5, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm4
    
    mov %r11, %rax
    add $1, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm5
    
    subsd %xmm5, %xmm4
    movsd %xmm4, %xmm7
    andpd %xmm7, %xmm7
    comisd %xmm7, %xmm4
    jl .Ldp2_neg
    movsd %xmm4, %xmm7
    jmp .Ldp2_done
.Ldp2_neg:
    negsd %xmm4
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
    
    # === Reconstruction for all 7 variables ===
    xor %r9d, %r9d              # v = 0
    
.Lrecon_loop:
    cmp $7, %r9d
    jge .Lrecon_end
    
    # Load stencil for variable v
    mov %r11, %rax
    sub $2, %rax                # c-2
    imul $56, %rax
    mov %r13, %rcx
    add %rax, %rcx
    movsd (%rcx, %r9, 8), %xmm0  # s0 = Q(c-2, v)
    
    mov %r11, %rax
    sub $1, %rax                # c-1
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
    
    # Stencil stored: s0=%xmm0, s1=%xmm1, s2=%xmm2, s3=%xmm3, s4=%xmm5
    
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm6
    addsd %xmm0, %xmm6          # 2*s0
    lea const_070(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm7, %xmm8          # 7*s1
    subsd %xmm8, %xmm6
    lea const_110(%rip), %rax
    movsd (%rax), %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm7, %xmm8          # 11*s2
    addsd %xmm8, %xmm6
    lea const_060(%rip), %rax
    movsd (%rax), %xmm7
    divsd %xmm7, %xmm6          # cp1
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    xorpd %xmm7, %xmm7
    subsd %xmm1, %xmm7
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm8
    movsd %xmm2, %xmm10
    mulsd %xmm8, %xmm10         # 5*s2
    addsd %xmm10, %xmm7
    addsd %xmm3, %xmm7
    addsd %xmm3, %xmm7          # 2*s3
    lea const_060(%rip), %rax
    movsd (%rax), %xmm8
    divsd %xmm8, %xmm7          # cp2
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm8
    addsd %xmm2, %xmm8          # 2*s2
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm10
    movsd %xmm3, %xmm11
    mulsd %xmm10, %xmm11        # 5*s3
    addsd %xmm11, %xmm8
    subsd %xmm5, %xmm8
    lea const_060(%rip), %rax
    movsd (%rax), %xmm10
    divsd %xmm10, %xmm8         # cp3
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm10, %xmm10
    subsd %xmm0, %xmm10
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm11
    movsd %xmm1, %xmm12
    mulsd %xmm11, %xmm12        # 5*s1
    addsd %xmm12, %xmm10
    addsd %xmm2, %xmm10
    addsd %xmm2, %xmm10         # 2*s2
    lea const_060(%rip), %rax
    movsd (%rax), %xmm11
    divsd %xmm11, %xmm10        # cm1
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm11
    addsd %xmm1, %xmm11         # 2*s1
    lea const_050n(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # 5*s2
    addsd %xmm13, %xmm11
    subsd %xmm3, %xmm11
    lea const_060(%rip), %rax
    movsd (%rax), %xmm12
    divsd %xmm12, %xmm11        # cm2
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    lea const_110(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # 11*s2
    lea const_070(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm3, %xmm14
    mulsd %xmm12, %xmm14        # 7*s3
    subsd %xmm14, %xmm13
    addsd %xmm5, %xmm13
    addsd %xmm5, %xmm13         # 2*s4
    lea const_060(%rip), %rax
    movsd (%rax), %xmm12
    divsd %xmm12, %xmm13        # cm3
    
    # Compute smoothness indicators
    # b1 = (13/12)*(s0-2*s1+s2)^2 + (1/4)*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm12
    movsd %xmm1, %xmm14
    addsd %xmm1, %xmm14
    subsd %xmm14, %xmm12        # s0-2*s1
    addsd %xmm2, %xmm12
    mulsd %xmm12, %xmm12        # t^2
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm12, %xmm15
    mulsd %xmm14, %xmm15        # (13/12)*t^2
    
    movsd %xmm0, %xmm12
    movsd %xmm1, %xmm14
    lea const_070(%rip), %rax
    movsd (%rax), %xmm30
    movsd %xmm1, %xmm31
    mulsd %xmm30, %xmm31
    lea const_070(%rip), %rax
    movsd (%rax), %xmm30
    movsd %xmm1, %xmm31
    mulsd %xmm30, %xmm31
    lea const_070(%rip), %rax
    movsd (%rax), %xmm30
    addsd %xmm1, %xmm31
    addsd %xmm1, %xmm31         # 4*s1
    subsd %xmm31, %xmm12
    lea const_070(%rip), %rax
    movsd (%rax), %xmm31
    movsd %xmm2, %xmm30
    addsd %xmm2, %xmm30
    addsd %xmm2, %xmm30         # 3*s2
    addsd %xmm30, %xmm12        # s0-4*s1+3*s2
    mulsd %xmm12, %xmm12        # u^2
    lea const_025(%rip), %rax
    movsd (%rax), %xmm30
    movsd %xmm12, %xmm31
    mulsd %xmm30, %xmm31        # (1/4)*u^2
    addsd %xmm31, %xmm15        # b1
    
    # b2 = (13/12)*(s1-2*s2+s3)^2 + (1/4)*(s1-s3)^2
    movsd %xmm1, %xmm12
    movsd %xmm2, %xmm14
    addsd %xmm2, %xmm14
    subsd %xmm14, %xmm12        # s1-2*s2
    addsd %xmm3, %xmm12
    mulsd %xmm12, %xmm12        # t^2
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm12, %xmm30
    mulsd %xmm14, %xmm30        # (13/12)*t^2
    
    movsd %xmm1, %xmm12
    subsd %xmm3, %xmm12         # s1-s3
    mulsd %xmm12, %xmm12        # (s1-s3)^2
    lea const_025(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm12, %xmm31
    mulsd %xmm14, %xmm31        # (1/4)*(s1-s3)^2
    addsd %xmm31, %xmm30        # b2
    
    # b3 = (13/12)*(s2-2*s3+s4)^2 + (1/4)*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm12
    movsd %xmm3, %xmm14
    addsd %xmm3, %xmm14
    subsd %xmm14, %xmm12        # s2-2*s3
    addsd %xmm5, %xmm12
    mulsd %xmm12, %xmm12        # t^2
    lea const_1312(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm12, %xmm31
    mulsd %xmm14, %xmm31        # (13/12)*t^2
    
    movsd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    addsd %xmm2, %xmm12         # 3*s2
    movsd %xmm3, %xmm14
    lea const_070(%rip), %rax
    movsd (%rax), %xmm32
    movsd %xmm3, %xmm33
    mulsd %xmm32, %xmm33
    lea const_070(%rip), %rax
    movsd (%rax), %xmm32
    addsd %xmm3, %xmm33
    addsd %xmm3, %xmm33         # 4*s3
    subsd %xmm33, %xmm12
    addsd %xmm5, %xmm12         # 3*s2-4*s3+s4
    mulsd %xmm12, %xmm12        # u^2
    lea const_025(%rip), %rax
    movsd (%rax), %xmm14
    movsd %xmm12, %xmm32
    mulsd %xmm14, %xmm32        # (1/4)*u^2
    addsd %xmm32, %xmm31        # b3
    
    # tau = |b1 - b3|
    movsd %xmm15, %xmm12        # b1
    subsd %xmm31, %xmm12        # b1 - b3
    movsd %xmm12, %xmm14
    andpd %xmm14, %xmm14
    comisd %xmm14, %xmm12
    jl .Ltau_neg
    movsd %xmm12, %xmm14
    jmp .Ltau_done
.Ltau_neg:
    negsd %xmm12
    movsd %xmm12, %xmm14
.Ltau_done:
    # xmm14 = tau
    
    # Normalize b values
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm15, %xmm32        # b1
    addsd %xmm12, %xmm32
    movsd %xmm14, %xmm33
    divsd %xmm32, %xmm33
    lea const_100(%rip), %rax
    movsd (%rax), %xmm32
    addsd %xmm33, %xmm32        # b1 = 1 + tau/(b1+eps)
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm30, %xmm33        # b2
    addsd %xmm12, %xmm33
    movsd %xmm14, %xmm34
    divsd %xmm33, %xmm34
    lea const_100(%rip), %rax
    movsd (%rax), %xmm33
    addsd %xmm34, %xmm33        # b2 = 1 + tau/(b2+eps)
    
    lea const_1e36(%rip), %rax
    movsd (%rax), %xmm12
    movsd %xmm31, %xmm34        # b3
    addsd %xmm12, %xmm34
    movsd %xmm14, %xmm35
    divsd %xmm34, %xmm35
    lea const_100(%rip), %rax
    movsd (%rax), %xmm34
    addsd %xmm35, %xmm34        # b3 = 1 + tau/(b3+eps)
    
    # Weights for up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3
    lea const_010(%rip), %rax
    movsd (%rax), %xmm35
    movsd %xmm32, %xmm10
    mulsd %xmm35, %xmm10        # w1
    
    lea const_060d(%rip), %rax
    movsd (%rax), %xmm35
    movsd %xmm33, %xmm11
    mulsd %xmm35, %xmm11        # w2
    
    lea const_030(%rip), %rax
    movsd (%rax), %xmm35
    movsd %xmm34, %xmm12
    mulsd %xmm35, %xmm12        # w3
    
    movsd %xmm10, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13        # sum
    
    # up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3
    movsd %xmm10, %xmm14
    divsd %xmm13, %xmm14
    mulsd %xmm6, %xmm14         # w1/sum*cp1
    
    movsd %xmm11, %xmm15
    divsd %xmm13, %xmm15
    mulsd %xmm7, %xmm15         # w2/sum*cp2
    addsd %xmm15, %xmm14
    
    movsd %xmm12, %xmm15
    divsd %xmm13, %xmm15
    mulsd %xmm8, %xmm15         # w3/sum*cp3
    addsd %xmm15, %xmm14        # up in xmm14
    
    # Weights for um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3
    lea const_030(%rip), %rax
    movsd (%rax), %xmm35
    movsd %xmm32, %xmm15
    mulsd %xmm35, %xmm15        # w1
    
    lea const_060d(%rip), %rax
    movsd (%rax), %xmm35
    movsd %xmm33, %xmm28
    mulsd %xmm35, %xmm28        # w2
    
    lea const_010(%rip), %rax
    movsd (%rax), %xmm35
    movsd %xmm34, %xmm29
    mulsd %xmm35, %xmm29        # w3
    
    movsd %xmm15, %xmm35
    addsd %xmm28, %xmm35
    addsd %xmm29, %xmm35        # sum
    
    # um = w1/sum*cm1 + w2/sum*cm2 + w3/sum*cm3
    movsd %xmm15, %xmm27
    divsd %xmm35, %xmm27
    mulsd %xmm10, %xmm27        # w1/sum*cm1
    
    movsd %xmm28, %xmm26
    divsd %xmm35, %xmm26
    mulsd %xmm11, %xmm26        # w2/sum*cm2
    addsd %xmm26, %xmm27
    
    movsd %xmm29, %xmm25
    divsd %xmm35, %xmm25
    mulsd %xmm13, %xmm25        # w3/sum*cm3
    addsd %xmm25, %xmm27        # um in xmm27
    
    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
    lea const_100(%rip), %rax
    movsd (%rax), %xmm35
    subsd %xmm4, %xmm35         # 1-f
    
    movsd %xmm27, %xmm26
    mulsd %xmm4, %xmm26         # f*um
    movsd %xmm2, %xmm28
    mulsd %xmm35, %xmm28        # (1-f)*s2
    addsd %xmm28, %xmm26        # um final
    
    movsd %xmm14, %xmm29
    mulsd %xmm4, %xmm29         # f*up
    movsd %xmm2, %xmm30
    mulsd %xmm35, %xmm30        # (1-f)*s2
    addsd %xmm30, %xmm29        # up final
    
    # Monotonicity check: if (up-s2)*(s2-um) <= 0
    movsd %xmm29, %xmm31
    subsd %xmm2, %xmm31         # up-s2
    movsd %xmm2, %xmm32
    subsd %xmm26, %xmm32        # s2-um
    mulsd %xmm32, %xmm31        # product
    
    xorpd %xmm32, %xmm32
    comisd %xmm32, %xmm31
    jle .Lmonotonic_ok
    # Not monotonic: set um=up=s2
    movsd %xmm2, %xmm26
    movsd %xmm2, %xmm29
.Lmonotonic_ok:
    
    # Store qm[v] and qp[v]
    movsd %xmm26, 56(%rsp, %r9, 8)   # qm[v]
    movsd %xmm29, 112(%rsp, %r9, 8)  # qp[v]
    
    inc %r9d
    jmp .Lrecon_loop
    
.Lrecon_end:
    
    # Apply density and pressure thresholds
    lea const_100(%rip), %rax
    movsd -432(%rbp), %xmm0     # smalldens
    movsd 56(%rsp), %xmm1       # qm[DENS]
    comisd %xmm1, %xmm0
    jle .Lqm_dens_ok
    movsd %xmm0, 56(%rsp)
.Lqm_dens_ok:
    
    movsd -440(%rbp), %xmm0     # smallpres
    movsd 88(%rsp), %xmm1       # qm[PRES] at offset 56+32
    comisd %xmm1, %xmm0
    jle .Lqm_pres_ok
    movsd %xmm0, 88(%rsp)
.Lqm_pres_ok:
    
    movsd -432(%rbp), %xmm0     # smalldens
    movsd 112(%rsp), %xmm1      # qp[DENS]
    comisd %xmm1, %xmm0
    jle .Lqp_dens_ok
    movsd %xmm0, 112(%rsp)
.Lqp_dens_ok:
    
    movsd -440(%rbp), %xmm0     # smallpres
    movsd 144(%rsp), %xmm1      # qp[PRES]
    comisd %xmm1, %xmm0
    jle .Lqp_pres_ok
    movsd %xmm0, 144(%rsp)
.Lqp_pres_ok:
    
    # Skip flux computation if c < 0
    cmp $0, %r10
    jl .Lskip_flux_comp
    
    # === Cons and flux computations ===
    # cons(prevp, ul) - prevp at 0, ul at 208
    lea (%rsp), %rax
    lea 208(%rsp), %r8
    
    movsd (%rax), %xmm0         # prevp[DENS]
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
    
    # cons(qm, ur) - qm at 56, ur at 248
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
    
    # phys(prevp, ul, fl) - output at 288
    lea (%rsp), %rax
    lea 208(%rsp), %r8
    lea 288(%rsp), %r9
    
    movsd 8(%rax), %xmm0        # prevp[VELX]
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
    
    # phys(qm, ur, fr) - output at 328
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
    
    # Determine if HLL should be used
    mov %r10, %rax
    add $1, %rax
    mov (%r14, %rax, 8), %edx   # shock[c+1]
    mov %r10, %rax
    mov (%r14, %rax, 8), %ecx   # shock[c]
    or %edx, %ecx
    and %r15b, %cl
    
    # === Simplified Riemann solver (HLL) ===
    lea (%rsp), %rax            # prevp = L
    lea 56(%rsp), %r8           # qm = R
    
    # Check minimum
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
    # Compute wave speeds al, ar
    movsd 40(%rax), %xmm0       # L[GAMC]
    movsd 32(%rax), %xmm1       # L[PRES]
    movsd (%rax), %xmm2
    mulsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1         # al
    
    movsd 40(%r8), %xmm0
    movsd 32(%r8), %xmm2
    movsd (%r8), %xmm3
    mulsd %xmm0, %xmm2
    divsd %xmm3, %xmm2
    sqrtsd %xmm2, %xmm2         # ar
    
    # sl = min(L[VELX]-al, R[VELX]-ar)
    movsd 8(%rax), %xmm0
    subsd %xmm1, %xmm0
    movsd 8(%r8), %xmm3
    subsd %xmm2, %xmm3
    minsd %xmm3, %xmm0          # sl
    
    # sr = max(L[VELX]+al, R[VELX]+ar)
    movsd 8(%rax), %xmm4
    addsd %xmm1, %xmm4
    movsd 8(%r8), %xmm3
    addsd %xmm2, %xmm3
    maxsd %xmm3, %xmm4          # sr
    
    # Store for later
    movsd %xmm0, -456(%rbp)     # sl
    movsd %xmm4, -464(%rbp)     # sr
    
    # HLL flux
    lea 288(%rsp), %rax         # fl
    lea 328(%rsp), %rcx         # fr
    lea 208(%rsp), %r9          # ul
    lea 248(%rsp), %r11         # ur
    lea 168(%rsp), %r12         # F
    
    mov $5, %edx
    movsd -456(%rbp), %xmm0     # sl
    movsd -464(%rbp), %xmm1     # sr
    
.Lhll_calc:
    dec %edx
    
    movsd (%rax, %rdx, 8), %xmm2   # fl[v]
    mulsd %xmm1, %xmm2             # sr*fl[v]
    
    movsd (%rcx, %rdx, 8), %xmm3   # fr[v]
    mulsd %xmm0, %xmm3             # sl*fr[v]
    subsd %xmm3, %xmm2             # sr*fl[v]-sl*fr[v]
    
    movsd (%r11, %rdx, 8), %xmm3   # ur[v]
    movsd (%r9, %rdx, 8), %xmm4    # ul[v]
    subsd %xmm4, %xmm3             # ur[v]-ul[v]
    mulsd %xmm0, %xmm3             # sl*(ur-ul)
    mulsd %xmm1, %xmm3             # sr*sl*(ur-ul)
    addsd %xmm3, %xmm2
    
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3             # sr-sl
    divsd %xmm3, %xmm2             # F[v]
    
    movsd %xmm2, (%r12, %rdx, 8)
    
    cmp $0, %edx
    jne .Lhll_calc
    
    # Copy F to flux output array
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
    
    # Copy qp to prevp for next iteration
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
    
    add $512, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
