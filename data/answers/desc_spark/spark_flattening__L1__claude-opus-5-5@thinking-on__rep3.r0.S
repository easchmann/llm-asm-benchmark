    .text
    .globl spark_flattening
    .type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lone(%rip), %xmm8        # 1.0
    xorpd   %xmm9, %xmm9              # 0.0
    movsd   .L085(%rip), %xmm10       # 0.85
    movsd   .L075(%rip), %xmm11       # 0.75
    movapd  %xmm10, %xmm12
    subsd   %xmm11, %xmm12            # 0.85 - 0.75
    movapd  %xmm11, %xmm13
    subsd   .L025(%rip), %xmm13       # 0.75 - 0.25
    movsd   .Ltiny(%rip), %xmm14      # 1e-99
    movapd  .Labsmask(%rip), %xmm15   # abs mask

    leaq    112(%rsi), %r9            # record of cell i-1 for i=0: q + 56*2
    xorq    %rcx, %rcx                # i = 0

.Louter:
    movapd  %xmm8, %xmm7              # m = 1
    movq    %r9, %rax
    movl    $3, %r8d

.Linner:
    # d1 = |p[j+1] - p[j-1]|
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm15, %xmm0
    # d2 = |p[j+2] - p[j-2]|
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm14, %xmm1             # max(d2, 1e-99)
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2              # beta
    movapd  %xmm10, %xmm3
    subsd   %xmm2, %xmm3              # 0.85 - beta
    divsd   %xmm12, %xmm3
    minsd   %xmm8, %xmm3              # min(.,1)
    maxsd   %xmm9, %xmm3              # max(.,0) -> f

    movsd   64(%rax), %xmm4           # u[j+1]
    movsd   -48(%rax), %xmm5          # u[j-1]
    ucomisd %xmm4, %xmm5              # u[j-1] > u[j+1] ?
    ja      .Lshock
    movapd  %xmm8, %xmm3              # f = 1
    jmp     .Lcombine
.Lshock:
    movsd   40(%rax), %xmm5           # gamma[j]
    mulsd   32(%rax), %xmm5           # gamma*p[j]
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6              # z
    movapd  %xmm11, %xmm1
    subsd   %xmm6, %xmm1              # 0.75 - z
    divsd   %xmm13, %xmm1
    minsd   %xmm8, %xmm1              # min(1, .)
    maxsd   %xmm1, %xmm3              # f = max(f, .)
.Lcombine:
    minsd   %xmm3, %xmm7              # m = min(m, f)

    addq    $56, %rax
    decl    %r8d
    jnz     .Linner

    movsd   %xmm7, (%rdx,%rcx,8)
    addq    $56, %r9
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Louter

.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lone:
    .double 1.0
.L085:
    .double 0.85
.L075:
    .double 0.75
.L025:
    .double 0.25
.Ltiny:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
