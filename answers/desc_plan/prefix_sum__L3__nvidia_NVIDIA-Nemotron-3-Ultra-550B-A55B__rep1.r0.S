.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Initialize zero vector and running sum
    vpxor   %ymm0, %ymm0, %ymm0      # ymm0 = 0 (used for vpalignr fill)
    xor     %rax, %rax               # rax = running prefix sum (scalar)

    # Vector loop setup: process 4 elements (32 bytes) per iteration
    mov     %rdi, %rcx               # rcx = n
    shr     $2, %rcx                 # rcx = n / 4
    test    %rcx, %rcx
    jz      .Lscalar                 # skip vector loop if n < 4

.Lvector:
    # Load 4 elements (unaligned)
    vmovdqu (%rsi), %ymm1            # ymm1 = [a0, a1, a2, a3]

    # Inclusive scan within the 4-element chunk:
    # Step 1: shift right by 1 element (8 bytes), zero-filled
    vpalignr $8, %ymm0, %ymm1, %ymm2 # ymm2 = [0, a0, a1, a2]
    vpaddq  %ymm2, %ymm1, %ymm1      # ymm1 = [a0, a0+a1, a1+a2, a2+a3]

    # Step 2: shift right by 2 elements (16 bytes), zero-filled
    vpalignr $16, %ymm0, %ymm1, %ymm2# ymm2 = [0, 0, a0, a0+a1]
    vpaddq  %ymm2, %ymm1, %ymm1      # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running sum from previous chunks
    vmovq   %rax, %xmm3              # move scalar sum to xmm
    vpbroadcastq %xmm3, %ymm3        # broadcast to all 4 lanes of ymm3
    vpaddq  %ymm3, %ymm1, %ymm1      # add running sum to each element

    # Store results (unaligned)
    vmovdqu %ymm1, (%rdx)

    # Extract last element (index 3) to update running sum
    vextracti128 $1, %ymm1, %xmm3    # xmm3 = high 128 bits (elements 2,3)
    vpextrq  $1, %xmm3, %rax         # rax = element 3 (high 64 bits of xmm3)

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
