.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Running prefix sum (scalar accumulator)
    xor     %rax, %rax               # rax = 0

    # Zero vector for vpalignr shifting
    vpxor   %ymm0, %ymm0, %ymm0      # ymm0 = 0 (constant zero)

    # Vector loop: process 4 elements (32 bytes) per iteration
    mov     %rdi, %rcx               # rcx = n
    shr     $2, %rcx                 # rcx = n / 4
    test    %rcx, %rcx
    jz      .Lscalar                 # skip if n < 4

.Lvector:
    # Load 4 elements (unaligned)
    vmovdqu (%rsi), %ymm1            # ymm1 = [a0, a1, a2, a3]

    # Inclusive scan within the 4-element chunk using vpalignr
    # Step 1: shift right by 8 bytes (1 element) across whole 256-bit, zero-fill
    vpalignr $8, %ymm0, %ymm1, %ymm2 # ymm2 = [0, a0, a1, a2]
    vpaddq  %ymm2, %ymm1, %ymm1      # ymm1 = [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: shift right by 16 bytes (2 elements), zero-fill
    vpalignr $16, %ymm0, %ymm1, %ymm2 # ymm2 = [0, 0, a0, a0+a1]
    vpaddq  %ymm2, %ymm1, %ymm1      # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum from previous chunks to all 4 lanes
    vmovq   %rax, %xmm3              # move scalar sum to xmm
    vpbroadcastq %xmm3, %ymm3        # broadcast to all 4 lanes of ymm3
    vpaddq  %ymm3, %ymm1, %ymm1      # ymm1 += running sum

    # Store results (unaligned)
    vmovdqu %ymm1, (%rdx)

    # Extract last element (lane 3) to update running sum
    vextracti128 $1, %ymm1, %xmm3    # xmm3 = high 128 bits (elements 2, 3)
    vpextrq  $1, %xmm3, %rax         # rax = element 3 (high 64 bits) = new running sum

    # Advance pointers by 32 bytes (4 elements)
    add     $32, %rsi
    add     $32, %rdx

    dec     %rcx
    jnz     .Lvector

# Scalar cleanup loop for remaining 0-3 elements
.Lscalar:
    mov     %rdi, %rcx               # rcx = original n
    and     $3, %rcx                 # rcx = n % 4
    test    %rcx, %rcx
    jz      .Lend

.Lscalar_loop:
    mov     (%rsi), %r8              # load next element
    add     %r8, %rax                # running sum += element
    mov     %rax, (%rdx)             # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lend:
    ret
