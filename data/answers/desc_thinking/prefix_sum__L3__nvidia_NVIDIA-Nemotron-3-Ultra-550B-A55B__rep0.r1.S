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
    lea     (%rsi,%rdi,8), %r8    # R8 = end pointer of input array (a + n*8)

.Lvec_loop:
    vmovdqu (%rsi), %ymm0         # Load 4 elements (32 bytes) from a

    # Split into two 128-bit lanes
    vextracti128 $0, %ymm0, %xmm1     # XMM1 = low lane  [a0, a1]
    vextracti128 $1, %ymm0, %xmm2     # XMM2 = high lane [a2, a3]

    # Inclusive scan within each lane (2 elements per lane)
    # Low lane: [a0, a1] -> [a0, a0+a1]
    vmovdqa %xmm1, %xmm3
    vpslldq $8, %xmm3, %xmm3          # XMM3 = [0, a0]
    vpaddq  %xmm3, %xmm1, %xmm1       # XMM1 = [a0, a0+a1]

    # High lane: [a2, a3] -> [a2, a2+a3]
    vmovdqa %xmm2, %xmm3
    vpslldq $8, %xmm3, %xmm3          # XMM3 = [0, a2]
    vpaddq  %xmm3, %xmm2, %xmm2       # XMM2 = [a2, a2+a3]

    # Add global carry (sum of previous chunks) to both lanes
    vpbroadcastq %rax, %xmm3          # XMM3 = [carry, carry]
    vpaddq  %xmm3, %xmm1, %xmm1
    vpaddq  %xmm3, %xmm2, %xmm2

    # Propagate carry from low lane to high lane
    vpextrq $1, %xmm1, %r9            # R9 = a0+a1 (last element of low lane)
    vpbroadcastq %r9, %xmm3           # XMM3 = [a0+a1, a0+a1]
    vpaddq  %xmm3, %xmm2, %xmm2       # XMM2 = [a0+a1+a2, a0+a1+a2+a3]

    # Update global carry with last element of high lane
    vpextrq $1, %xmm2, %rax           # RAX = a0+a1+a2+a3 (new carry)

    # Combine lanes back into YMM0 and store
    vinserti128 $0, %xmm1, %ymm0, %ymm0   # Low lane
    vinserti128 $1, %xmm2, %ymm0, %ymm0   # High lane
    vmovdqu %ymm0, (%rdx)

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
