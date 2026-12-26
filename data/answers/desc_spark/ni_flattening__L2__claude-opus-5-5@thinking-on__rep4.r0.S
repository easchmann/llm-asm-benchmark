    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax          # pointer to cell 0
    xorq    %rcx, %rcx
    movsd   .LC085(%rip), %xmm8
    movsd   .LC075(%rip), %xmm9
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10            # 0.85 - 0.75
    movsd   .LCHALF(%rip), %xmm11    # 0.75 - 0.25 = 0.5
    movsd   .LCONE(%rip), %xmm12
    xorpd   %xmm13, %xmm13           # 0.0
    movsd   .LCETA(%rip), %xmm14
    movsd   .LCABS(%rip), %xmm15
.Lloop:
    # dp = |p_{i+1} - p_{i-1}|
    movsd   88(%rax), %xmm0          # p_{i+1}: 56+32
    subsd   -24(%rax), %xmm0         # p_{i-1}: -56+32
    andpd   %xmm15, %xmm0
    # d2 = max(eta, |p_{i+2} - p_{i-2}|)
    movsd   144(%rax), %xmm1         # p_{i+2}: 112+32
    subsd   -80(%rax), %xmm1         # p_{i-2}: -112+32
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1
    # b = dp / d2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # a = max(0, min(1, (0.85 - b)/(0.85-0.75)))
    movapd  %xmm8, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm10, %xmm3
    minsd   %xmm12, %xmm3
    maxsd   %xmm13, %xmm3
    # Z = dp / (gamma * p)
    movsd   40(%rax), %xmm4
    mulsd   32(%rax), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5
    # z = min(1, (0.75 - Z)/0.5)
    movapd  %xmm9, %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm12, %xmm6
    # f = max(a, z)
    maxsd   %xmm6, %xmm3
    # if u_{i+1} < u_i then f else 1
    movsd   8(%rax), %xmm7           # u_i
    ucomisd 64(%rax), %xmm7          # compare u_i with u_{i+1}
    ja      .Lstore
    movapd  %xmm12, %xmm3
.Lstore:
    movsd   %xmm3, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.LCABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LC085:
    .double 0.85
.LC075:
    .double 0.75
.LCHALF:
    .double 0.5
.LCONE:
    .double 1.0
.LCETA:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
