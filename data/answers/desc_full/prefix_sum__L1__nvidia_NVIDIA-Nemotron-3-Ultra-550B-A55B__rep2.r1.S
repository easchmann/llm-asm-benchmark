.section .text
.globl prefix_sum
.type prefix_sum, @function
.p2align 4
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    movq    %rdi, %rcx            # %rcx = n
    shrq    $2, %rcx              # %rcx = n / 4 (vector count)
    xorq    %rax, %rax            # running sum = 0

    testq   %rcx, %rcx
    jz      .Lremainder           # skip vector loop if n < 4

.Lvector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 elements (unaligned)
    # inclusive prefix sum within the vector
    vpsrldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrldq $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    # add running sum to all lanes
    vpbroadcastq %rax, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    # store result
    vmovdqu %ymm0, (%rdx)
    # extract last element (lane 3) to update running sum
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rax
    # advance pointers
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder:
    andq    $3, %rdi              # %rdi = n % 4
    jz      .Ldone

.Lscalar_loop:
    movq    (%rsi), %r8           # load next element
    addq    %r8, %rax             # running sum += element
    movq    %rax, (%rdx)          # store prefix sum
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                    # clean upper YMM state
    ret

.size prefix_sum, .-prefix_sum
