    .text
    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # returns xmm0 = dot product

    vxorpd %ymm0, %ymm0, %ymm0    # sum = 0 (vector)

    movq    %rdi, %rax            # rax = n
    movq    %rax, %rcx
    shrq    $2, %rcx              # rcx = n/4 (number of 4‑element blocks)

    xorq    %r8, %r8              # i = 0

    testq   %rcx, %rcx
    jz      .Lremainder

.Lloop4:
    vmovupd (%rsi,%r8,8), %ymm1   # load 4 doubles from x[i..i+3]
    vmovupd (%rdx,%r8,8), %ymm2   # load 4 doubles from y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm1   # products
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $4, %r8
    decq    %rcx
    jnz     .Lloop4

    # horizontal add ymm0 -> xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0   # low + high (two doubles)
    vhaddpd  %xmm0, %xmm0, %xmm0   # sum of the two

.Lremainder:
    # r8 = #elements processed, remaining = n - r8
    movq    %rdi, %rax
    subq    %r8, %rax
    jz      .Ldone

    xorq    %rcx, %rcx            # loop counter

.Lscalar:
    movsd   (%rsi,%r8,8), %xmm1
    mulsd   (%rdx,%r8,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r8
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Lscalar

.Ldone:
    ret

.size dot, .-dot
