.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n (count)
    # rsi = a (input)
    # rdx = out (output)

    mov     %rdi, %rcx            # rcx = n
    shr     $2, %rcx              # rcx = n / 4 (vector iterations)
    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = broadcasted running total (carry)
    vpxor   %ymm3, %ymm3, %ymm3   # ymm3 = constant zero
    xor     %rax, %rax            # rax = scalar running total

.Lvec_loop:
    test    %rcx, %rcx
    jz      .Lvec_done

    vmovdqu (%rsi), %ymm0         # Load 4 elements

    # Inclusive scan within the 256-bit register (4 elements)
    # Step 1: shift right by 1 element (8 bytes) across lanes using zero
    valignq $24, %ymm3, %ymm0, %ymm1   # ymm1 = [0, a0, a1, a2]
    vpaddq  %ymm1, %ymm0, %ymm0        # ymm0 = [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: shift right by 2 elements (16 bytes)
    valignq $16, %ymm3, %ymm0, %ymm1   # ymm1 = [0, 0, a0, a0+a1]
    vpaddq  %ymm1, %ymm0, %ymm0        # ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running total from previous chunks
    vpaddq  %ymm2, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rdx)

    # Update running total (last element of ymm0)
    vextracti128 $1, %ymm0, %xmm1      # Extract high 128 bits [sum2, sum3]
    vpextrq      $1, %xmm1, %rax       # Extract sum3 (index 1) into rax
    vpbroadcastq %rax, %ymm2           # Broadcast new total to ymm2

    add     $32, %rsi                  # Advance input pointer (4 * 8)
    add     $32, %rdx                  # Advance output pointer
    dec     %rcx
    jnz     .Lvec_loop

.Lvec_done:
    # Handle remaining 0..3 elements scalar
    mov     %rdi, %rcx
    and     $3, %rcx                   # rcx = n % 4
    test    %rcx, %rcx
    jz      .Lend

.Lscalar_loop:
    mov     (%rsi), %r8                # Load element
    add     %r8, %rax                  # Accumulate
    mov     %rax, (%rdx)               # Store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lend:
    ret

.size prefix_sum, .-prefix_sum
