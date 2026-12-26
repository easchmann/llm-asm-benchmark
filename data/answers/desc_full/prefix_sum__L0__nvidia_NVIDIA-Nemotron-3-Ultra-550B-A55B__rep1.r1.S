.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments: rdi = n, rsi = a, rdx = out
    mov %rdi, %rcx          # rcx = n
    xor %rax, %rax          # rax = running_total = 0

    test %rcx, %rcx
    jz .Ldone               # n >= 1 per spec, but handle gracefully

.Lvector_loop:
    cmp $4, %rcx
    jl .Lscalar_loop

    # Load 4 elements from a
    vmovdqu (%rsi), %ymm0

    # Inclusive prefix sum within 128-bit lanes (2 elements each)
    vpsrldq $8, %ymm0, %ymm1      # ymm1 = ymm0 shifted right by 8 bytes within lanes
    vpaddq %ymm1, %ymm0, %ymm0    # ymm0 = [a0, a0+a1, a2, a2+a3]

    # Propagate sum of first lane (a0+a1) to second lane
    vextracti128 $0, %ymm0, %xmm1  # xmm1 = low lane [a0, a0+a1]
    vpextrq $1, %xmm1, %r8         # r8 = a0+a1 (index 1 of low lane)
    vpbroadcastq %r8, %xmm2        # xmm2 = [a0+a1, a0+a1]
    vextracti128 $1, %ymm0, %xmm3  # xmm3 = high lane [a2, a2+a3]
    vpaddq %xmm2, %xmm3, %xmm3     # xmm3 = [a2+a0+a1, a2+a3+a0+a1]
    vinserti128 $1, %xmm3, %ymm0, %ymm0  # ymm0 = [a0, a0+a1, a2+a0+a1, a2+a3+a0+a1]

    # Add running total (rax) to all 4 elements
    vpbroadcastq %rax, %xmm1       # xmm1 = [rax, rax]
    vinserti128 $1, %xmm1, %ymm1, %ymm1  # ymm1 = [rax, rax, rax, rax]
    vpaddq %ymm1, %ymm0, %ymm0

    # Store to out
    vmovdqu %ymm0, (%rdx)

    # Update running total with last element (index 3, offset 24)
    mov 24(%rdx), %rax

    # Advance pointers
    add $32, %rsi
    add $32, %rdx
    sub $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    test %rcx, %rcx
    jz .Ldone
    mov (%rsi), %r8
    add %r8, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
