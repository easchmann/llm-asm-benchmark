    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    # Handle scalar path for small n
    cmp     $8, %rdi
    jl      .Lscalar_loop

    # Vectorized path

    # Initialize vector sum to zero
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = running sum (0)
    vpxor   %ymm1, %ymm1, %ymm1          # ymm1 = temp for broadcast

    # Compute number of elements processed in full vectors (4 lanes)
    mov     %rdi, %rax
    and     $-4, %rax                    # rax = n & ~3 (multiple of 4)
    xor     %ecx, %ecx                   # offset = 0

.Lvector_loop:
    # Load 4 longs from a[offset]
    vmovdqu (%rsi,%rcx,8), %ymm2

    # Add to running sum
    vpaddq  %ymm2, %ymm0, %ymm0

    # Store running sum to out[offset]
    vmovdqu %ymm0, (%rdx,%rcx,8)

    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # Handle remaining elements (n % 4)
    cmp     %rax, %rdi
    je      .Ldone

    # Process remainder scalar
    # Use scalar sum accumulator (ymm0[0])
    vmovq   %xmm0, %r8                  # r8 = running sum so far (low 64-bit)

.Lscalar_remainder:
    mov     (%rsi,%rax,8), %r9
    add     %r9, %r8
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_remainder

    jmp     .Ldone

.Lscalar_loop:
    # n < 8: pure scalar
    xor     %eax, %eax
    xor     %r8d, %r8d                   # running sum = 0

.Lscalar_loop_inner:
    mov     (%rsi,%rax,8), %r9
    add     %r9, %r8
    mov     %r8, (%rdx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lscalar_loop_inner
    jmp     .Ldone

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
