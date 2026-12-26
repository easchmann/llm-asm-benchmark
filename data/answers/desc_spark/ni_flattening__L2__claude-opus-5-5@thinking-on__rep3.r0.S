    .text
    .globl ni_flattening
    .type ni_flattening, @function
# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Labsmask(%rip), %xmm8     # abs mask (low lane used)
    movsd   .Leta(%rip), %xmm9         # eta
    movsd   .Lc085(%rip), %xmm10       # 0.85
    movapd  %xmm10, %xmm11
    subsd   .Lc075(%rip), %xmm11       # 0.85 - 0.75
    movsd   .Lc075(%rip), %xmm12       # 0.75
    movsd   .Lc075(%rip), %xmm13
    subsd   .Lc025(%rip), %xmm13       # 0.75 - 0.25
    movsd   .Lone(%rip), %xmm14        # 1.0
    xorpd   %xmm15, %xmm15             # 0.0

    leaq    112(%rsi), %rax            # pointer to cell 0
    xorl    %ecx, %ecx

.Lloop:
    # dp = |p(i+1) - p(i-1)|
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm8, %xmm0
    # d2 = max(eta, |p(i+2) - p(i-2)|)
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1
    # b = dp / d2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # Z = dp / (gamma * p)
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4
    # a = max(0, min(1, (0.85 - b)/(0.85-0.75)))
    movapd  %xmm10, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm11, %xmm5
    minsd   %xmm14, %xmm5
    maxsd   %xmm15, %xmm5
    # t = min(1, (0.75 - Z)/(0.75-0.25))
    movapd  %xmm12, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm13, %xmm6
    minsd   %xmm14, %xmm6
    # f = max(a, t)
    maxsd   %xmm6, %xmm5
    # result = 1 unless u(i+1) < u(i)
    movapd  %xmm14, %xmm7
    movsd   8(%rax), %xmm1             # u_i
    ucomisd 64(%rax), %xmm1            # compare u_i with u_{i+1}
    jbe     .Lstore                    # not (u_i > u_{i+1}) -> 1
    movapd  %xmm5, %xmm7
.Lstore:
    movsd   %xmm7, (%rdx,%rcx,8)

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
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc025:
    .double 0.25
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
