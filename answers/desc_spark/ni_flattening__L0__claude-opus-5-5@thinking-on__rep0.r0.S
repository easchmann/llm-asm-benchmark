    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
# void ni_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    leaq    112(%rsi), %rax             # pointer to Q(0,0)
    xorl    %ecx, %ecx
    movapd  .Labsmask(%rip), %xmm8      # sign-clear mask
    movsd   .Ltiny(%rip), %xmm9         # 1e-99
    movsd   .Lone(%rip), %xmm10         # 1.0
    xorpd   %xmm11, %xmm11              # 0.0
    movsd   .Lc085(%rip), %xmm12
    movsd   .Lc010(%rip), %xmm13
    movsd   .Lc075(%rip), %xmm14
    movsd   .Lc050(%rip), %xmm15
.Lloop:
    # dp = |Q(i+1,PRES) - Q(i-1,PRES)|
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm8, %xmm0
    # dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm8, %xmm1
    # dp2 > 1e-99 ? dp2 : 1e-99
    maxsd   %xmm9, %xmm1
    # b = dp / dp2
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    # a = (0.85 - b) / 0.10 ; clamp
    movapd  %xmm12, %xmm3
    subsd   %xmm2, %xmm3
    divsd   %xmm13, %xmm3
    minsd   %xmm10, %xmm3               # a < 1 ? a : 1
    maxsd   %xmm11, %xmm3               # a > 0 ? a : 0
    # f = 1.0
    movapd  %xmm10, %xmm4
    # if (Q(i+1,VELX) < Q(i,VELX))
    movsd   8(%rax), %xmm5              # Q(i,VELX)
    ucomisd 64(%rax), %xmm5             # compare Q(i,VELX) vs Q(i+1,VELX)
    jbe     .Lstore                     # not (Q(i,VELX) > Q(i+1,VELX)) or unordered
    # z = dp / (Q(i,GAMC) * Q(i,PRES))
    movsd   40(%rax), %xmm6
    mulsd   32(%rax), %xmm6
    movapd  %xmm0, %xmm7
    divsd   %xmm6, %xmm7
    # fz = (0.75 - z) / 0.50 ; fz = fz < 1 ? fz : 1
    movapd  %xmm14, %xmm6
    subsd   %xmm7, %xmm6
    divsd   %xmm15, %xmm6
    minsd   %xmm10, %xmm6
    # f = a > fz ? a : fz
    movapd  %xmm3, %xmm4
    maxsd   %xmm6, %xmm4
.Lstore:
    minsd   %xmm10, %xmm4               # f < 1 ? f : 1
    movsd   %xmm4, (%rdx,%rcx,8)
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff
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
