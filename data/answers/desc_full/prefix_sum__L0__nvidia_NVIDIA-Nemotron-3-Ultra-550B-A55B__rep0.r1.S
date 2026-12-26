.section .text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Initialize vector registers
    vxorpd  %ymm5, %ymm5, %ymm5        # ymm5 = 0 (used as zero mask)
    vxorpd  %xmm4, %xmm4, %xmm4        # xmm4 = running carry (low 64 bits)

    # Compute number of 4-element chunks
    mov     %rdi, %rcx                 # rcx = n
    shr     $2, %rcx                   # rcx = n / 4
    jz      .Lremainder                # if no full chunks, handle remainder

    .align 16
.Lvector_loop:
    # Load 4 elements (256 bits)
    vmovdqu (%rsi), %ymm0

    # Inclusive scan within each 128-bit lane (2 elements per lane)
    vpsrldq $8, %ymm0, %ymm1           # shift right by 8 bytes within each lane
    vpaddq  %ymm1, %ymm0, %ymm1        # ymm1 = [a0, a0+a1, a2, a2+a3]

    # Broadcast the second element of low lane (a0+a1) to all 4 positions
    vpermq  $0x55, %ymm1, %ymm2        # 0x55 = 01010101b -> each lane gets its element 1
    vperm2i128 $0x00, %ymm2, %ymm2, %ymm2  # duplicate low lane to high lane
    # Zero out the low 128 bits (first two elements)
    vblendpd $0x0C, %ymm2, %ymm5, %ymm2 # 0x0C = 1100b -> high 128 bits from ymm2, low from zero
    # Add the intra-chunk carry to the high 128 bits
    vpaddq  %ymm2, %ymm1, %ymm1        # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running carry from previous chunks
    vpbroadcastq %xmm4, %ymm2          # broadcast running carry to all 4 elements
    vpaddq  %ymm2, %ymm1, %ymm1

    # Store results
    vmovdqu %ymm1, (%rdx)

    # Update running carry: extract last element (index 3) of ymm1
    vextracti128 $1, %ymm1, %xmm2      # get high 128 bits [sum2, sum3]
    vshufpd $3, %xmm2, %xmm2, %xmm2    # broadcast second element (sum3) to both positions
    vmovq   %xmm2, %xmm4               # low 64 bits become new carry

    # Advance pointers
    add     $32, %rsi                  # 4 * 8 bytes
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining 1-3 elements
    mov     %rdi, %r8
    and     $3, %r8                    # r8 = n % 4
    jz      .Lend

    vmovq   %xmm4, %rax                # move running carry to scalar register

    .align 4
.Lscalar_loop:
    mov     (%rsi), %r9                # load next element
    add     %r9, %rax                  # accumulate
    mov     %rax, (%rdx)               # store prefix sum
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     .Lscalar_loop

.Lend:
    ret
.size prefix_sum, .-prefix_sum
