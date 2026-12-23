    .section .rodata
    .align 8
.Lhalf:
    .double 0.5

    .section .text
    .globl spark_riemann
    .type spark_riemann,@function
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
# rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
spark_riemann:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $256, %rsp

    mov  %rdi, %r12          # n
    mov  %rsi, %r13          # qm
    mov  %rdx, %r14          # qp
    mov  %rcx, %r15          # shock
    mov  %r9,  %rbx          # flux
    movsd %xmm0, 240(%rsp)   # save tiny

    xor  %rbp, %rbp          # f = 0

.Lloop:
    cmp  %r12, %rbp
    jg   .Lend

    mov  %rbp, %rax
    imul $56, %rax
    lea  (%r14,%rax), %r10      # L = qp + 56*f
    lea  56(%r13,%rax), %r11    # R = qm + 56*f + 56

    mov  %rbp, %rax
    imul $40, %rax
    lea  (%rbx,%rax), %rdi      # F = flux + 40*f

    lea  (%r15,%rbp,8), %rcx    # &shock[f]
    lea  8(%rcx), %rdx          # &shock[f+1]

    # ---- tiny checks ----
    movsd (%r10), %xmm0         # rL
    movsd (%r11), %xmm1         # rR
    movsd 32(%r10), %xmm2       # pL
    movsd 32(%r11), %xmm3       # pR
    movsd 240(%rsp), %xmm4      # tiny

    comisd %xmm4, %xmm0
    jae  .Lt1
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm0
    ja   .Lzero
.Lt1:
    comisd %xmm4, %xmm1
    jae  .Lt2
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm1
    ja   .Lzero
.Lt2:
    comisd %xmm4, %xmm2
    jae  .Lt3
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm2
    ja   .Lzero
.Lt3:
    comisd %xmm4, %xmm3
    jae  .Lt4
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm3
    ja   .Lzero
.Lt4:

    # ---- cL, cR, SL, SR ----
    movsd (%r10), %xmm0         # rL
    movsd 32(%r10), %xmm1       # pL
    movsd 40(%r10), %xmm2       # gammaL
    mulsd %xmm1, %xmm2
    divsd %xmm0, %xmm2
    sqrtsd %xmm2, %xmm2         # cL

    movsd (%r11), %xmm3         # rR
    movsd 32(%r11), %xmm4       # pR
    movsd 40(%r11), %xmm5       # gammaR
    mulsd %xmm4, %xmm5
    divsd %xmm3, %xmm5
    sqrtsd %xmm5, %xmm5         # cR

    movsd 8(%r10), %xmm6        # uL
    movsd 8(%r11), %xmm7        # uR

    movsd %xmm6, %xmm8
    subsd %xmm2, %xmm8          # uL-cL
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9          # uR-cR
    minsd %xmm9, %xmm8          # SL
    movsd %xmm8, 200(%rsp)

    movsd %xmm6, %xmm10
    addsd %xmm2, %xmm10         # uL+cL
    movsd %xmm7, %xmm11
    addsd %xmm5, %xmm11         # uR+cR
    maxsd %xmm11, %xmm10        # SR
    movsd %xmm10, 208(%rsp)

    # ---- UL, FL ----
    movsd (%r10), %xmm0         # rL
    movsd 8(%r10), %xmm1        # uL
    movsd 16(%r10), %xmm2       # vL
    movsd 24(%r10), %xmm3       # wL
    movsd 32(%r10), %xmm4       # pL
    movsd 48(%r10), %xmm5       # eL

    movsd %xmm0, 0(%rsp)        # UL0

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6          # UL1 = FL0
    movsd %xmm6, 8(%rsp)
    movsd %xmm6, 80(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7          # FL1
    movsd %xmm7, 88(%rsp)

    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8          # UL2
    movsd %xmm8, 16(%rsp)
    movsd %xmm6, %xmm9
    mulsd %xmm2, %xmm9          # FL2
    movsd %xmm9, 96(%rsp)

    movsd %xmm0, %xmm10
    mulsd %xmm3, %xmm10         # UL3
    movsd %xmm10, 24(%rsp)
    movsd %xmm6, %xmm11
    mulsd %xmm3, %xmm11         # FL3
    movsd %xmm11, 104(%rsp)

    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm3, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm12        # u2L
    mulsd %xmm0, %xmm12         # rL*u2L
    movsd .Lhalf(%rip), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm5, %xmm12         # UL4
    movsd %xmm12, 32(%rsp)

    movsd %xmm12, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13         # FL4
    movsd %xmm13, 112(%rsp)

    # ---- UR, FR ----
    movsd (%r11), %xmm0         # rR
    movsd 8(%r11), %xmm1        # uR
    movsd 16(%r11), %xmm2       # vR
    movsd 24(%r11), %xmm3       # wR
    movsd 32(%r11), %xmm4       # pR
    movsd 48(%r11), %xmm5       # eR

    movsd %xmm0, 40(%rsp)       # UR0

    movsd %xmm0, %xmm6
    mulsd %xmm1, %xmm6          # UR1 = FR0
    movsd %xmm6, 48(%rsp)
    movsd %xmm6, 120(%rsp)

    movsd %xmm6, %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7          # FR1
    movsd %xmm7, 128(%rsp)

    movsd %xmm0, %xmm8
    mulsd %xmm2, %xmm8          # UR2
    movsd %xmm8, 56(%rsp)
    movsd %xmm6, %xmm9
    mulsd %xmm2, %xmm9          # FR2
    movsd %xmm9, 136(%rsp)

    movsd %xmm0, %xmm10
    mulsd %xmm3, %xmm10         # UR3
    movsd %xmm10, 64(%rsp)
    movsd %xmm6, %xmm11
    mulsd %xmm3, %xmm11         # FR3
    movsd %xmm11, 144(%rsp)

    movsd %xmm1, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm2, %xmm13
    mulsd %xmm2, %xmm13
    addsd %xmm13, %xmm12
    movsd %xmm3, %xmm13
    mulsd %xmm3, %xmm13
    addsd %xmm13, %xmm12        # u2R
    mulsd %xmm0, %xmm12         # rR*u2R
    movsd .Lhalf(%rip), %xmm13
    mulsd %xmm13, %xmm12
    addsd %xmm5, %xmm12         # UR4
    movsd %xmm12, 72(%rsp)

    movsd %xmm12, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13         # FR4
    movsd %xmm13, 152(%rsp)

    # ---- hybrid check ----
    test %r8, %r8
    jz   .Lnorm
    mov  (%rcx), %r9
    or   (%rdx), %r9
    test %r9, %r9
    jz   .Lnorm

    movsd 200(%rsp), %xmm0      # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja   .LhybL
    movsd 208(%rsp), %xmm2      # SR
    comisd %xmm1, %xmm2
    jb   .LhybR

    movsd 200(%rsp), %xmm3
    movsd 208(%rsp), %xmm4
    movsd %xmm4, %xmm5
    subsd %xmm3, %xmm5          # SR-SL
    mov  $0, %rax
.LhybLoop:
    movsd 80(%rsp,%rax,8), %xmm6
    mulsd %xmm4, %xmm6
    movsd 120(%rsp,%rax,8), %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movsd 40(%rsp,%rax,8), %xmm8
    movsd 0(%rsp,%rax,8), %xmm9
    subsd %xmm9, %xmm8
    movsd %xmm4, %xmm10
    mulsd %xmm3, %xmm10
    mulsd %xmm8, %xmm10
    addsd %xmm10, %xmm6
    divsd %xmm5, %xmm6
    movsd %xmm6, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LhybLoop
    jmp  .Lcont

.LhybL:
    mov  $0, %rax
.LhybLcopy:
    movsd 80(%rsp,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LhybLcopy
    jmp  .Lcont

.LhybR:
    mov  $0, %rax
.LhybRcopy:
    movsd 120(%rsp,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LhybRcopy
    jmp  .Lcont

.Lnorm:
    movsd 200(%rsp), %xmm0      # SL
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb   .LcalcStar
    mov  $0, %rax
.LnormFL:
    movsd 80(%rsp,%rax,8), %xmm2
    movsd %xmm2, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LnormFL
    jmp  .Lcont

.LcalcStar:
    movsd (%r11), %xmm0         # rR
    movsd 8(%r11), %xmm1        # uR
    movsd 208(%rsp), %xmm2      # SR
    movsd %xmm2, %xmm3
    subsd %xmm1, %xmm3          # SR-uR
    movsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4          # rR*uR*(SR-uR)

    movsd (%r10), %xmm5         # rL
    movsd 8(%r10), %xmm6        # uL
    movsd 200(%rsp), %xmm7      # SL
    movsd %xmm7, %xmm8
    subsd %xmm6, %xmm8          # SL-uL
    movsd %xmm5, %xmm9
    mulsd %xmm6, %xmm9
    mulsd %xmm8, %xmm9          # rL*uL*(SL-uL)

    subsd %xmm9, %xmm4
    movsd 32(%r10), %xmm10      # pL
    addsd %xmm10, %xmm4
    movsd 32(%r11), %xmm11      # pR
    subsd %xmm11, %xmm4         # numerator

    movsd %xmm0, %xmm12
    mulsd %xmm3, %xmm12         # rR*(SR-uR)
    movsd %xmm5, %xmm13
    mulsd %xmm8, %xmm13         # rL*(SL-uL)
    subsd %xmm13, %xmm12        # denom

    divsd %xmm12, %xmm4         # qs
    movsd %xmm4, 216(%rsp)

    movsd 200(%rsp), %xmm0      # SL
    movsd 8(%r10), %xmm1        # uL
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2          # nL
    movsd 216(%rsp), %xmm3      # qs
    movsd %xmm3, %xmm4
    subsd %xmm1, %xmm4          # qs-uL
    movsd (%r10), %xmm5         # rL
    mulsd %xmm2, %xmm5
    mulsd %xmm4, %xmm5          # rL*nL*(qs-uL)
    movsd 32(%r10), %xmm6       # pL
    addsd %xmm6, %xmm5          # ps
    movsd %xmm5, 224(%rsp)

    movsd 216(%rsp), %xmm3
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm3
    jae  .LstarL
    movsd 208(%rsp), %xmm0
    comisd %xmm7, %xmm0
    jae  .LstarR
    mov  $0, %rax
.LelseFR:
    movsd 120(%rsp,%rax,8), %xmm1
    movsd %xmm1, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LelseFR
    jmp  .Lcont

.LstarL:
    movsd 200(%rsp), %xmm0       # SL
    movsd 8(%r10), %xmm1         # uL
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2           # nL
    movsd 216(%rsp), %xmm3       # qs
    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4           # dL

    movsd 0(%rsp), %xmm5         # UL0
    mulsd %xmm2, %xmm5
    divsd %xmm4, %xmm5           # US0
    movsd %xmm5, 160(%rsp)

    mulsd %xmm3, %xmm5           # US1
    movsd %xmm5, 168(%rsp)

    movsd 16(%rsp), %xmm6        # UL2
    mulsd %xmm2, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, 176(%rsp)

    movsd 24(%rsp), %xmm7        # UL3
    mulsd %xmm2, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)

    movsd 32(%rsp), %xmm8        # UL4
    mulsd %xmm2, %xmm8
    divsd %xmm4, %xmm8

    movsd 224(%rsp), %xmm9       # ps
    mulsd %xmm3, %xmm9
    movsd 32(%r10), %xmm10       # pL
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm9
    divsd %xmm4, %xmm9
    addsd %xmm9, %xmm8           # US4
    movsd %xmm8, 192(%rsp)

    movsd %xmm0, 232(%rsp)       # S = SL

    mov  $0, %rax
.LcombineL:
    movsd 160(%rsp,%rax,8), %xmm0
    movsd 0(%rsp,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd 232(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    movsd 80(%rsp,%rax,8), %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LcombineL
    jmp  .Lcont

.LstarR:
    movsd 208(%rsp), %xmm0       # SR
    movsd 8(%r11), %xmm1         # uR
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2           # nR
    movsd 216(%rsp), %xmm3       # qs
    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4           # dR

    movsd 40(%rsp), %xmm5        # UR0
    mulsd %xmm2, %xmm5
    divsd %xmm4, %xmm5
    movsd %xmm5, 160(%rsp)

    mulsd %xmm3, %xmm5
    movsd %xmm5, 168(%rsp)

    movsd 56(%rsp), %xmm6        # UR2
    mulsd %xmm2, %xmm6
    divsd %xmm4, %xmm6
    movsd %xmm6, 176(%rsp)

    movsd 64(%rsp), %xmm7        # UR3
    mulsd %xmm2, %xmm7
    divsd %xmm4, %xmm7
    movsd %xmm7, 184(%rsp)

    movsd 72(%rsp), %xmm8        # UR4
    mulsd %xmm2, %xmm8
    divsd %xmm4, %xmm8

    movsd 224(%rsp), %xmm9       # ps
    mulsd %xmm3, %xmm9
    movsd 32(%r11), %xmm10       # pR
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm9
    divsd %xmm4, %xmm9
    addsd %xmm9, %xmm8
    movsd %xmm8, 192(%rsp)

    movsd %xmm0, 232(%rsp)       # S = SR

    mov  $0, %rax
.LcombineR:
    movsd 160(%rsp,%rax,8), %xmm0
    movsd 40(%rsp,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd 232(%rsp), %xmm2
    mulsd %xmm2, %xmm0
    movsd 120(%rsp,%rax,8), %xmm3
    addsd %xmm3, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc  %rax
    cmp  $5, %rax
    jl   .LcombineR
    jmp  .Lcont

.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)

.Lcont:
    inc  %rbp
    jmp  .Lloop

.Lend:
    add  $256, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size spark_riemann, .-spark_riemann
