    .text
    .globl ni_flattening
    .type ni_flattening, @function
# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    addq    $112, %rsi              # rsi -> cell 0
    movsd   .Lc085(%rip), %xmm8     # 0.85
    movsd   .Lc075(%rip), %xmm9     # 0.75
    movapd  %xmm8, %xmm10
    subsd   %xmm9, %xmm10           # 0.85 - 0.75
    movapd  %xmm9, %xmm11
    subsd   .Lc025(%rip), %xmm11    # 0.75 - 0.25
    movsd   .Lone(%rip), %xmm12     # 1.0
    movsd   .Leta(%rip), %xmm13     # eta
    movsd   .Labsmask(%rip), %xmm14 # abs mask
    xorpd   %xmm15, %xmm15          # 0.0
    xorl    %eax, %eax
.Lloop:
    # dp = |p_{i+1} - p_{i-1}|
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm14, %xmm0
    # d2 = max(eta, |p_{i+2} - p_{i-2}|)
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm14, %xmm1
    maxsd   %xmm13, %xmm1
    # b = dp / d2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # a = max(0, min(1, (0.85 - b)/(0.85-0.75)))
    movapd  %xmm8, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm10, %xmm3
    minsd   %xmm12, %xmm3
    maxsd   %xmm15, %xmm3
    # Z = dp / (gamma * p)
    movsd   40(%rsi), %xmm4
    mulsd   32(%rsi), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5
    # t = min(1, (0.75 - Z)/(0.75-0.25))
    movapd  %xmm9, %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm12, %xmm6
    # f = max(a, t)
    maxsd   %xmm6, %xmm3
    # mask = (u_{i+1} < u_i)
    movsd   64(%rsi), %xmm7
    cmpltsd 8(%rsi), %xmm7
    andpd   %xmm7, %xmm3
    andnpd  %xmm12, %xmm7
    orpd    %xmm7, %xmm3
    movsd   %xmm3, (%rdx,%rax,8)
    addq    $56, %rsi
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0
.Leta:
    .double 1e-99
    .section .note.GNU-stack,"",@progbits
