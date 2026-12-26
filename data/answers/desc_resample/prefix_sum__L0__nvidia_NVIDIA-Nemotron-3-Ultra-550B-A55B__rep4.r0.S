/*
 * Prefix sum implementation using AVX2.
 * void prefix_sum(long n, const long *a, long *out)
 * System V AMD64 ABI: n=rdi, a=rsi, out=rdx
 */
.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Registers:
    # rdi = n (initially), then vector count
    # rsi = input pointer (a)
    # rdx = output pointer (out)
    # r8  = remainder count / scalar loop counter
    # r9  = running sum (scalar)
    # ymm0 = data / accumulator vector
    # ymm1 = zero vector (constant)
    # ymm2 = temporary vector for shifts
    # ymm3 = broadcasted running sum
    # ymm4 / xmm4 = temporary for extraction

    vpxor   %ymm1, %ymm1, %ymm1      # ymm1 = 0 (zero vector)
    xor     %r9, %r9                 # running sum = 0
    mov     %rdi, %r8                # r8 = n
    cmp     $3, %r8
    jbe     .L_scalar_entry          # if n <= 3, handle with scalar loop

    # Vector loop setup
    shr     $2, %rdi                 # rdi = n / 4 (number of 256-bit vectors)
    and     $3, %r8                  # r8 = n % 4 (remainder elements)
    test    %rdi, %rdi
    jz      .L_remainder             # no full vectors, jump to remainder handling

.L_vector_loop:
    vmovdqu (%rsi), %ymm0            # Load 4 elements (unaligned)

    # Inclusive horizontal scan (prefix sum) within the vector
    # Stride 1: [a0, a1, a2, a3] -> [a0, a0+a1, a1+a2, a2+a3]
    valignq $3, %ymm0, %ymm1, %ymm2  # ymm2 = [0, a0, a1, a2] (shift right 1 qword)
    vpaddq  %ymm2, %ymm0, %ymm0      # ymm0 = [a0, a0+a1, a1+a2, a2+a3]

    # Stride 2: -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
    valignq $2, %ymm0, %ymm1, %ymm2  # ymm2 = [0, 0, a0, a0+a1] (shift right 2 qwords)
    vpaddq  %ymm2, %ymm0, %ymm0      # ymm0 = inclusive scan of 4 elements

    # Add running sum from previous iterations
    vpbroadcastq %r9, %ymm3          # Broadcast scalar running sum to all lanes
    vpaddq  %ymm3, %ymm0, %ymm0      # Add running sum

    vmovdqu %ymm0, (%rdx)            # Store results

    # Extract last element (lane 3) to update running sum for next iteration
    vextracti128 $1, %ymm0, %xmm4    # xmm4 = high 128 bits (lanes 2, 3)
    vpextrq $1, %xmm4, %r9           # Extract lane 3 (high 64 bits of xmm4) -> r9

    add     $32, %rsi                # Advance input pointer (4 * 8 bytes)
    add     $32, %rdx                # Advance output pointer
    dec     %rdi
    jnz     .L_vector_loop

.L_remainder:
    test    %r8, %r8
    jz      .L_done                  # No remainder elements

.L_scalar_loop:                      # Handles both remainder and n <= 3 cases
    mov     (%rsi), %rax             # Load element
    add     %r9, %rax                # Accumulate
    mov     %rax, (%rdx)             # Store result
    mov     %rax, %r9                # Update running sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .L_scalar_loop

.L_done:
    ret

.L_scalar_entry:
    # r8 = n (1, 2, or 3), r9 = 0
    jmp     .L_scalar_loop

.size prefix_sum, .-prefix_sum
