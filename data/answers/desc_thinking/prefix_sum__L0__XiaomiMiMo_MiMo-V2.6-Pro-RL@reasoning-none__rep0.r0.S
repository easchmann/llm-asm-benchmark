    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    movq    %rdx, %r8              # r8 = out
    vpxor   %xmm0, %xmm0, %xmm0    # xmm0 = scalar running sum (low 64 bit)
    vpxor   %ymm1, %ymm1, %ymm1    # ymm1 = vector running sum
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = broadcast 2 (for the 2a+b trick)
    vpaddq  %ymm2, %ymm2, %ymm2

    movq    %rdi, %rcx
    shrq    $2, %rcx               # rcx = n/4
    jne     .Lvec
    jmp     .Lscalar

.Lvloop:
    vmovdqu (%rsi), %ymm3          # load 4 longs
    addq    $32, %rsi
    vpaddq  %ymm3, %ymm3, %ymm3    # 2a
    vpaddq  %ymm1, %ymm3, %ymm3    # 2a + y
    vpaddq  %ymm1, %ymm3, %ymm3    # 2a + 2y
    vpsrlq  $32, %ymm3, %ymm3      # shift right 32 bits in each 64-bit lane
    vpaddq  %ymm2, %ymm1, %ymm1    # y += 2
    vpaddq  %ymm3, %ymm1, %ymm1    # y = (2a + 2y) >> 32 + y + 2
    vmovdqu %ymm1, (%r8)           # store 4 prefix sums
    addq    $32, %r8
    decq    %rcx
    jne     .Lvloop

    # extract last element of vector register (lane 3) as new scalar run
    vextracti128 $1, %ymm1, %xmm3
    vpextrq $1, %xmm3, %rax
    vmovq   %rax, %xmm0

    andq    $3, %rdi               # remaining = n % 4
    jz      .Ldone

.Lscalar:
    movq    (%rsi), %rax
    addq    %rax, %xmm0            # s += a[i]
    vmovq   %xmm0, %rax
    movq    %rax, (%r8)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rdi
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
