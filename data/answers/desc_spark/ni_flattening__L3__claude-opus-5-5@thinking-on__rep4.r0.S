    .text
    .globl ni_flattening
    .type ni_flattening, @function
# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax          # pointer to cell 0 (index 2 in storage)
    xorl    %ecx, %ecx
    movapd  .Labsmask(%rip), %xmm15
    movsd   .Ltiny(%rip), %xmm14
    movsd   .Lone(%rip), %xmm13
    xorpd   %xmm12, %xmm12           # 0.0
.Lloop:
    # d = |P(i+1) - P(i-1)|
    movsd   88(%rax), %xmm0          # 56+32
    subsd   -24(%rax), %xmm0         # -56+32
    andpd   %xmm15, %xmm0
    # denom = max(|P(i+2) - P(i-2)|, 1e-99)
    movsd   144(%rax), %xmm1         # 112+32
    subsd   -80(%rax), %xmm1         # -112+32
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1
    # b = d / denom
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # z = d / (gamma_i * P_i)
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    # f1 = clamp((0.85 - b)/0.10, 0, 1)
    movsd   .Lc085(%rip), %xmm5
    subsd   %xmm2, %xmm5
    divsd   .Lc010(%rip), %xmm5
    minsd   %xmm13, %xmm5
    maxsd   %xmm12, %xmm5
    # f2 = min((0.75 - z)/0.50, 1)
    movsd   .Lc075(%rip), %xmm6
    subsd   %xmm4, %xmm6
    divsd   .Lc050(%rip), %xmm6
    minsd   %xmm13, %xmm6
    # f = min(max(f1, f2), 1)
    maxsd   %xmm6, %xmm5
    minsd   %xmm13, %xmm5
    # condition: vx(i+1) < vx(i)
    movsd   64(%rax), %xmm7          # 56+8
    movsd   8(%rax), %xmm8
    ucomisd %xmm7, %xmm8             # flags: vx(i) ? vx(i+1)
    ja      .Lstore                  # vx(i) > vx(i+1)
    movapd  %xmm13, %xmm5
.Lstore:
    movsd   %xmm5, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Ltiny:
    .double 1e-99
.Lone:
    .double 1.0
.Lc085:
    .double 0.85
.Lc010:
    .double 0.10
.Lc075:
    .double 0.75
.Lc050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
