.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorq  %rax, %rax            # running sum = 0

.Lmain:
    cmpq  $4, %rdi
    jl    .Lscalar

    vmovdqu (%rsi), %ymm0       # load 4 longs: [a, b, c, d]

    # Intra-block inclusive prefix sum
    vpsrqq  $8, %ymm0, %ymm1    # [0, a, b, c]
    vpaddq  %ymm1, %ymm0, %ymm0 # [a, a+b, b+c, c+d]
    vpsrqq  $16, %ymm0, %ymm1   # [0, 0, a, a+b]
    vpaddq  %ymm1, %ymm0, %ymm0 # [a, a+b, a+b+c, a+b+c+d]

    # Add running sum to every lane
    vmovq       %rax, %xmm5
    vpbroadcastq %xmm5, %ymm1
    vpaddq      %ymm1, %ymm0, %ymm0

    # Store 4 results
    vmovdqu %ymm0, (%rdx)

    # Update running sum to the last (largest) prefix in this block
    vextracti128 %xmm5, %ymm0, 1
    pextrq  $1, %xmm5, %rax

    addq  $32, %rsi
    addq  $32, %rdx
    subq  $4, %rdi
    jmp   .Lmain

.Lscalar:
    testq %rdi, %rdi
    je    .Ldone
.Lscalar_loop:
    movq  (%rsi), %rcx
    addq  %rcx, %rax
    movq  %rax, (%rdx)
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rdi
    jne   .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
