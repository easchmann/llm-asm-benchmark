.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Registers:
    # rdi = n (count)
    # rsi = a (input pointer)
    # rdx = out (output pointer)
    # rcx = loop counter (copy of n)
    # r8  = scalar carry (running sum)
    # ymm0 = working vector (load/scan/store)
    # ymm1 = constant zero (for vpalignr)
    # ymm2 = temporary vector (for vpalignr results)
    # ymm3 = broadcasted vector carry

    vpxor   %ymm1, %ymm1, %ymm1      # ymm1 = 0 (zero vector for alignment)
    vpxor   %ymm3, %ymm3, %ymm3      # ymm3 = 0 (initial vector carry)
    mov     %rdi, %rcx               # rcx = n
    xor     %r8, %r8                 # r8 = 0 (initial scalar carry)

    cmp     $4, %rcx
    jl      .Lscalar_entry           # Jump to scalar if n < 4

.Lvector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Inclusive prefix sum within the vector (4 x int64)
    # Step 1: stride 1
    vpalignr $8, %ymm1, %ymm0, %ymm2     # ymm2 = [0, a0, a1, a2]
    vpaddq   %ymm2, %ymm0, %ymm0         # ymm0 = [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: stride 2
    vpalignr $16, %ymm1, %ymm0, %ymm2    # ymm2 = [0, 0, a0, a0+a1]
    vpaddq   %ymm2, %ymm0, %ymm0         # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add carry from previous iteration
    vpaddq   %ymm3, %ymm0, %ymm0

    # Store results
    vmovdqu  %ymm0, (%rdx)

    # Update carry: broadcast last element (index 3) to ymm3, save low qword to r8
    vpermq   $0xFF, %ymm0, %ymm3         # ymm3 = [sum3, sum3, sum3, sum3]
    vmovq    %xmm3, %r8                  # r8 = sum3 (scalar carry for remainder/next iter)

    # Advance pointers and counter
    add      $32, %rsi
    add      $32, %rdx
    sub      $4, %rcx
    cmp      $4, %rcx
    jge      .Lvector_loop

.Lscalar_entry:
    test     %rcx, %rcx
    jz       .Ldone

.Lscalar_loop:
    mov      (%rsi), %rax
    add      %rax, %r8
    mov      %r8, (%rdx)
    add      $8, %rsi
    add      $8, %rdx
    dec      %rcx
    jnz      .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size prefix_sum, .-prefix_sum
