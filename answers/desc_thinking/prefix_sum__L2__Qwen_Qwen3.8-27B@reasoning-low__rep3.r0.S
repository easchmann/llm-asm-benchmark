    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    # %rcx = running carry (sum of all elements processed so far)
    # %ymm2 = zero vector for vpalignr

    xorl    %ecx, %ecx              # carry = 0
    vpxor   %ymm2, %ymm2, %ymm2    # ymm2 = 0

.Lvec_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    vmovdqu (%rsi), %ymm0           # load [a0, a1, a2, a3]

    # Add carry to the first element only: [a0+carry, a1, a2, a3]
    vmovq   %rcx, %xmm1
    vmovdqa %xmm1, %ymm1           # ymm1 = [carry, 0, 0, 0]
    vpaddq  %ymm1, %ymm0, %ymm0

    # Inclusive parallel scan of 4 elements
    # Step 1: shift right by 1 lane, add
    vpalignr $248, %ymm0, %ymm2, %ymm1   # ymm1 = [0, a0+c, a1, a2]
    vpaddq   %ymm1, %ymm0, %ymm0         # ymm0 = [a0+c, a0+a1+c, a1+a2, a2+a3]

    # Step 2: shift right by 2 lanes, add
    vpalignr $240, %ymm0, %ymm2, %ymm1   # ymm1 = [0, 0, a0+c, a0+a1+c]
    vpaddq   %ymm1, %ymm0, %ymm0         # ymm0 = [p0, p1, p2, p3] (full prefix sums)

    # Store 4 results
    vmovdqu %ymm0, (%rdx)

    # Update carry = last element (p3)
    vextracti128 $1, %ymm0, %xmm1
    vmovq      %xmm1, %rcx

    addq  $32, %rsi
    addq  $32, %rdx
    subq  $4,  %rdi
    jmp   .Lvec_loop

.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

.Lscalar_iter:
    movq    (%rsi), %rax
    addq    %rcx, %rax
    movq    %rax, (%rdx)
    movq    %rax, %rcx
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_iter

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
