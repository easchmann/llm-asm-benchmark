    .text
    .globl trmv
    .type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack alignment: ret(8) + rbp(8) + 5 pushes = 56. 56%16 = 8. Need 8 more.
    subq    $8, %rsp

    movq    %rdi, %r8           # r8 = n
    movq    %rsi, %r9           # r9 = L
    movq    %rdx, %r10          # r10 = x
    movq    %rcx, %r11          # r11 = y

    xorq    %rax, %rax          # i = 0

.Lrow_loop:
    cmpq    %r8, %rax
    jge     .Ldone

    # row = i*n
    movq    %rax, %rbx
    imulq   %r8, %rbx           # rbx = i*n
    leaq    (%r9, %rbx, 8), %rsi  # rsi = &L[i][0] (row start)

    movq    %r10, %rdx          # rdx = x pointer (walked)

    # k = i + 1
    leaq    1(%rax), %rcx       # rcx = k

    # Initialize accumulators
    vpxor   %ymm0, %ymm0, %ymm0  # vec acc 0 (4 doubles)
    vpxor   %ymm1, %ymm1, %ymm1  # vec acc 1 (4 doubles)
    vpxor   %ymm2, %ymm2, %ymm2  # used for scalar/broadcast
    # xmm0's lower half is zeroed; we'll use separate tracking

    movq    %rcx, %r12
    shrq    $3, %r12            # r12 = k/8 (number of 8-element blocks)

    # If blocks > 0, do vectorized main loop
    testq   %r12, %r12
    jz      .Lremainder

.Lvec8:
    vmovupd (%rsi), %ymm8
    vmovupd (%rdx), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm8
    vaddpd  %ymm8, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %r12
    jnz     .Lvec8

.Lremainder:
    # remaining = k % 8
    movq    %rcx, %r12
    andq    $7, %r12
    testq   %r12, %r12
    jz      .Lreduce

    # Handle 4-element block if >= 4 remain
    # Use a scalar accumulator for any remainder after that
    vpxor   %ymm10, %ymm10, %ymm10  # scalar acc (xmm10)

    cmpq    $4, %r12
    jl      .Lscalar

    vmovupd (%rsi), %ymm8
    vmovupd (%rdx), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0

    subq    $4, %r12
    addq    $32, %rsi
    addq    $32, %rdx

.Lscalar:
    testq   %r12, %r12
    jz      .Lreduce

.Lscalar_loop:
    vmovsd  (%rsi), %xmm8
    vmulsd  (%rdx), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm10, %xmm10

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r12
    jnz     .Lscalar_loop

.Lreduce:
    # Combine all accumulators:
    # ymm0: 4 elements
    # ymm1: 4 elements  
    # xmm10: scalar remainder
    vaddpd  %ymm0, %ymm1, %ymm0       # combine two vector accs (4 doubles each)

    vhaddpd %ymm0, %ymm0, %ymm0       # horizontal add within 128-bit lanes
    vextractf128 $1, %ymm0, %xmm1     # get upper 128 bits
    vaddsd  %xmm1, %xmm0, %xmm0       # sum lower lane high pair
    vaddsd  %xmm10, %xmm0, %xmm0      # add scalar remainder part

    vmovsd  %xmm0, (%r11, %rax, 8)    # y[i] = result

    incq    %rax
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
