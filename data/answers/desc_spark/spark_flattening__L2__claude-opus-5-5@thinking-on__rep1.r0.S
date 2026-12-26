    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq    .Labsmask(%rip), %xmm8      # abs mask (low qword)
    movsd   .Leta(%rip), %xmm9          # 1e-99
    movsd   .L085(%rip), %xmm10         # 0.85
    movapd  %xmm10, %xmm11
    subsd   .L075(%rip), %xmm11         # 0.85 - 0.75
    movsd   .Lone(%rip), %xmm12         # 1.0
    xorpd   %xmm13, %xmm13              # 0.0
    movsd   .L075(%rip), %xmm14         # 0.75
    movsd   .Lhalf(%rip), %xmm15        # 0.75 - 0.25 = 0.5

    leaq    112(%rsi), %r8              # pointer to cell j = -1
    leaq    2(%rdi), %r9                # iteration count n+2
    xorl    %ecx, %ecx
    movapd  %xmm12, %xmm6
    movapd  %xmm12, %xmm7

.Lloop:
    # dp = |p_{j+1} - p_{j-1}|
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm8, %xmm0
    # d2 = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1
    # b = dp / d2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # a = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm11, %xmm3
    minsd   %xmm12, %xmm3
    maxsd   %xmm13, %xmm3
    # Z = dp / (gamma * p)
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    divsd   %xmm4, %xmm0
    # t = max(a, min(1, (0.75 - Z) / 0.5))
    movapd  %xmm14, %xmm5
    subsd   %xmm0, %xmm5
    divsd   %xmm15, %xmm5
    minsd   %xmm12, %xmm5
    maxsd   %xmm3, %xmm5
    # f = (u_{j+1} < u_{j-1}) ? t : 1
    movsd   64(%r8), %xmm1              # u_{j+1}
    movsd   -48(%r8), %xmm2             # u_{j-1}
    movapd  %xmm12, %xmm0
    ucomisd %xmm1, %xmm2
    jbe     .Lnoshock
    movapd  %xmm5, %xmm0
.Lnoshock:
    cmpq    $2, %rcx
    jb      .Lnostore
    movapd  %xmm0, %xmm1
    minsd   %xmm7, %xmm1
    minsd   %xmm6, %xmm1
    movsd   %xmm1, -16(%rdx,%rcx,8)
.Lnostore:
    movapd  %xmm7, %xmm6
    movapd  %xmm0, %xmm7
    addq    $56, %r8
    incq    %rcx
    cmpq    %r9, %rcx
    jb      .Lloop
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Leta:
    .double 1e-99
.L085:
    .double 0.85
.L075:
    .double 0.75
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
