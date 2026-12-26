.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments:
    # RDI = n (number of elements)
    # RSI = a (input array)
    # RDX = out (output array)

    mov     %rdi, %rcx            # RCX = n
    shr     $2, %rcx              # RCX = n / 4 (number of YMM vectors)
    jz      .Lscalar_loop         # If n < 4, skip vector loop

    xor     %rax, %rax            # RAX = carry (running sum) = 0
    vpxor   %ymm15, %ymm15, %ymm15  # YMM15 = 0 (zero register)
    lea     (%rsi,%rdi,8), %r8    # R8 = end pointer of input array (a + n*8)

.Lvec_loop:
    vmovdqu (%rsi), %ymm0         # Load 4 elements (32 bytes) from a

    # Inclusive scan within each 128-bit lane (2 elements per lane)
    # YMM0 = [a0, a1 | a2, a3]
    vpalignr $8, %ymm15, %ymm0, %ymm1   # YMM1 = [0, a0 | 0, a2] (shift right 8 bytes per lane)
    vpaddq   %ymm1, %ymm0, %ymm0        # YMM0 = [a0, a0+a1 | a2, a2+a3]

    # Propagate carry from low lane to high lane
    # Extract low lane [a0, a0+a1]
    vextracti128 $0, %ymm0, %xmm1       # XMM1 = [a0, a0+a1]
    # Broadcast last element of low lane (a0+a1)
    vpermq   $0x15, %xmm1, %xmm1        # XMM1 = [a0+a1, a0+a1]
    # Insert into high lane of YMM1 (low lane zero)
    vinserti128 $1, %xmm1, %ymm15, %ymm1 # YMM1 = [0, 0 | a0+a1, a0+a1]
    # Add to high lane
    vpaddq   %ymm1, %ymm0, %ymm0        # YMM0 = [a0, a0+a1 | a0+a1+a2, a0+a1+a2+a3]

    # Add global carry (sum of previous chunks)
    vpbroadcastq %rax, %ymm1            # YMM1 = [carry, carry, carry, carry]
    vpaddq   %ymm1, %ymm0, %ymm0        # YMM0 += carry

    # Store result
    vmovdqu  %ymm0, (%rdx)

    # Update carry with last element of current chunk (index 3)
    vextracti128 $1, %ymm0, %xmm1       # XMM1 = high lane [sum2, sum3]
    vpextrq  $1, %xmm1, %rax            # RAX = sum3 (new carry)

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Lscalar_loop:
    # Handle remaining 0-3 elements
    cmp     %r8, %rsi
    jae     .Ldone
    mov     (%rsi), %r9                 # Load next element
    add     %r9, %rax                   # Accumulate
    mov     %rax, (%rdx)                # Store
    add     $8, %rsi
    add     $8, %rdx
    jmp     .Lscalar_loop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
