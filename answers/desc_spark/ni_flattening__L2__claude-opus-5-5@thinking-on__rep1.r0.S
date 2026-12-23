# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat

    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    # Constants
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm8                 # abs mask
    movsd   .Leta(%rip), %xmm9          # eta = 1e-99
    movsd   .Lc085(%rip), %xmm10        # 0.85
    movapd  %xmm10, %xmm11
    subsd   .Lc075(%rip), %xmm11        # 0.85 - 0.75
    movsd   .Lone(%rip), %xmm12         # 1.0
    movsd   .Lc075(%rip), %xmm13        # 0.75
    movapd  %xmm13, %xmm14
    subsd   .Lc025(%rip), %xmm14        # 0.75 - 0.25
    xorpd   %xmm15, %xmm15              # 0.0

    leaq    112(%rsi), %rax             # pointer to cell 0 (cell index +2)*56
    xorl    %ecx, %ecx

.Lloop:
    movsd   64(%rax), %xmm0             # u_{i+1}
    ucomisd 8(%rax), %xmm0              # compare with u_i
    jb      .Lcompute
    movsd   %xmm12, (%rdx,%rcx,8)       # f = 1
    jmp     .Lnext

.Lcompute:
    # Delta p = |p_{i+1} - p_{i-1}|
    movsd   88(%rax), %xmm1
    subsd   -24(%rax), %xmm1
    andpd   %xmm8, %xmm1
    # max(eta, |p_{i+2} - p_{i-2}|)
    movsd   144(%rax), %xmm2
    subsd   -80(%rax), %xmm2
    andpd   %xmm8, %xmm2
    maxsd   %xmm9, %xmm2
    # b
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3
    # a = max(0, min(1, (0.85 - b)/(0.85-0.75)))
    movapd  %xmm10, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm11, %xmm4
    minsd   %xmm12, %xmm4
    maxsd   %xmm15, %xmm4
    # Z = Dp / (gamma * p)
    movsd   40(%rax), %xmm5
    mulsd   32(%rax), %xmm5
    movapd  %xmm1, %xmm6
    divsd   %xmm5, %xmm6
    # f = max(a, min(1, (0.75 - Z)/(0.75-0.25)))
    movapd  %xmm13, %xmm7
    subsd   %xmm6, %xmm7
    divsd   %xmm14, %xmm7
    minsd   %xmm12, %xmm7
    maxsd   %xmm4, %xmm7
    movsd   %xmm7, (%rdx,%rcx,8)

.Lnext:
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align  8
.Leta:  .double 1e-99
.Lc085: .double 0.85
.Lc075: .double 0.75
.Lc025: .double 0.25
.Lone:  .double 1.0

    .section .note.GNU-stack,"",@progbits
