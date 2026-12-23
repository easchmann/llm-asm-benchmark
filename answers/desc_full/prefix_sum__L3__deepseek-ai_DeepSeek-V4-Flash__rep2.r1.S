    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    xor %rax, %rax              # running sum = 0

    # Handle scalar loop for small n or tail elements
    cmp $4, %rdi
    jl  .Lscalar_loop

    # Vectorized loop using AVX2 (4 longs per iteration)
    vpxor %ymm0, %ymm0, %ymm0   # vector sum = 0
    xor %ecx, %ecx              # index = 0

.Lvector_loop:
    # Load 4 longs from a
    vmovdqu (%rsi,%rcx,8), %ymm1
    # Add to running sum
    vpaddq %ymm1, %ymm0, %ymm0
    # Store to out
    vmovdqu %ymm0, (%rdx,%rcx,8)
    # Move to next 4 elements
    add $4, %rcx
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lvector_loop

    # If there are remaining elements (1-3), extract the last vector sum
    test %rdi, %rdi
    jz  .Ldone

    # Extract the final element of the vector sum into %rax
    vextracti128 $1, %ymm0, %xmm1
    vpaddq %xmm0, %xmm1, %xmm0
    vpshufd $0xEE, %xmm0, %xmm1
    vpaddq %xmm0, %xmm1, %xmm0
    vmovq %xmm0, %rax

    # Process remaining elements (1-3) scalarly
.Lscalar_loop:
    movq (%rsi,%rcx,8), %r8
    addq %r8, %rax
    movq %rax, (%rdx,%rcx,8)
    inc %rcx
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
