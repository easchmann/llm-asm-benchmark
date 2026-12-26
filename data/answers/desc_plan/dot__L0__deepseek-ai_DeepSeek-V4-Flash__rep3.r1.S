.globl dot
.text
dot:
    # rdi = n, rsi = x, rdx = y
    # compute vector count: n / 4
    movq    %rdi, %rax
    shrq    $2, %rax              # vec_count = n >> 2

    # initialize vector accumulator to zero
    vxorps  %ymm0, %ymm0, %ymm0

    # if vec_count == 0, skip main vector loop
    testq   %rax, %rax
    jz      .Lremainder

    # main vector loop counter in rcx
    xorl    %ecx, %ecx            # i = 0
.Lvector_loop:
    # load 4 doubles from x and y
    vmovupd (%rsi,%rcx,8), %ymm1   # x[4*i .. 4*i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # y[4*i .. 4*i+3]

    # ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    # increment index by 4 elements
    addq    $4, %rcx
    cmpq    %rcx, %rax
    jg      .Lvector_loop

    # horizontal reduction: sum all 4 lanes of ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    # result in low lane of ymm0

    # compute remainder: n % 4
    movq    %rdi, %rax
    andq    $3, %rax
    # if remainder == 0, finish
    testq   %rax, %rax
    jz      .Ldone

.Lremainder:
    # scalar remainder loop
    # start index = n - rem
    movq    %rdi, %rcx            # rcx = n
    subq    %rax, %rcx            # rcx = n - rem  (start index)
    vxorps  %xmm3, %xmm3, %xmm3   # scalar accumulator = 0

.Lscalar_loop:
    # load x[rcx] and y[rcx], multiply, accumulate
    vmovsd  (%rsi,%rcx,8), %xmm4
    vmulsd  (%rdx,%rcx,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

    # add scalar remainder to vector sum
    vaddsd  %xmm3, %xmm0, %xmm0

.Ldone:
    vzeroupper
    ret

