    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax          # rax -> cell i = 0  (q + 7*2*8)
    xorl    %ecx, %ecx
    xorpd   %xmm4, %xmm4             # 0.0
    movsd   .LONE(%rip), %xmm8       # 1.0
    movapd  .LABS(%rip), %xmm9       # abs mask
.Lloop:
    # dp = |P(i+1) - P(i-1)|
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm9, %xmm0
    # dp2 = |P(i+2) - P(i-2)|, then max with 1e-99
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm9, %xmm1
    maxsd   .LTINY(%rip), %xmm1      # dp2 > 1e-99 ? dp2 : 1e-99
    # b = dp / dp2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # a = clamp((0.85 - b) / 0.10, 0, 1)
    movsd   .LC085(%rip), %xmm3
    subsd   %xmm2, %xmm3
    divsd   .LC010(%rip), %xmm3
    minsd   %xmm8, %xmm3             # a < 1 ? a : 1
    maxsd   %xmm4, %xmm3             # a > 0 ? a : 0
    # f = 1.0
    movapd  %xmm8, %xmm5
    # if (U(i+1) < U(i))  <=>  U(i) > U(i+1)
    movsd   8(%rax), %xmm6
    ucomisd 64(%rax), %xmm6
    jbe     .Lstore
    # z = dp / (gamma(i) * P(i))
    movsd   40(%rax), %xmm7
    mulsd   32(%rax), %xmm7
    movapd  %xmm0, %xmm2
    divsd   %xmm7, %xmm2
    # fz = min((0.75 - z) / 0.50, 1)
    movsd   .LC075(%rip), %xmm6
    subsd   %xmm2, %xmm6
    divsd   .LC050(%rip), %xmm6
    minsd   %xmm8, %xmm6
    # f = a > fz ? a : fz
    movapd  %xmm3, %xmm5
    maxsd   %xmm6, %xmm5
.Lstore:
    minsd   %xmm8, %xmm5             # f < 1 ? f : 1
    movsd   %xmm5, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .balign 16
.LABS:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.LONE:
    .double 1.0
.LTINY:
    .double 1e-99
.LC085:
    .double 0.85
.LC010:
    .double 0.10
.LC075:
    .double 0.75
.LC050:
    .double 0.50

    .section .note.GNU-stack,"",@progbits
