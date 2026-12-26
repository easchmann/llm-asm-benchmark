.file "prefix_sum.S"
.text
.globl prefix_sum
.type prefix_sum, @function
.align 16
prefix_sum:
    # rdi = n (long)
    # rsi = a (const long*)
    # rdx = out (long*)

    # Handle n < 2 (scalar only)
    cmp $2, %rdi
    jl .L_scalar_only

    # Vectorized loop for pairs (2 elements per iteration)
    # rcx = loop counter (n / 2)
    mov %rdi, %rcx
    shr $1, %rcx          # rcx = n / 2

    # xmm2 = accumulated sum (broadcasted to both lanes), initially 0
    vxorps %xmm2, %xmm2, %xmm2

    .align 16
.L_vector_loop:
    vmovdqu (%rsi), %xmm0      # Load 2 elements from a
    vmovdqu %xmm0, %xmm1       # Copy for scan
    vpsrldq $8, %xmm0, %xmm0   # Shift right 8 bytes: [0, a0]
    vpaddq %xmm1, %xmm0, %xmm0 # Inclusive scan within pair: [a0, a0+a1]
    vpaddq %xmm2, %xmm0, %xmm0 # Add accumulated sum
    vmovdqu %xmm0, (%rdx)      # Store to out
    vpermq $0x55, %xmm0, %xmm2 # Broadcast high qword (last sum) to both lanes
    add $16, %rsi              # Advance a by 2 elements (16 bytes)
    add $16, %rdx              # Advance out by 2 elements
    dec %rcx
    jnz .L_vector_loop

    # Handle odd element if n was odd
    test $1, %dil
    jz .L_done

.L_scalar_last:
    # Accumulated sum is in xmm2 (both lanes). Extract low 64 bits.
    vmovq %xmm2, %rax
    add (%rsi), %rax           # Add last element of a
    mov %rax, (%rdx)           # Store to out
    ret

.L_scalar_only:
    # n == 1
    mov (%rsi), %rax
    mov %rax, (%rdx)
    ret

.L_done:
    ret

.size prefix_sum, .-prefix_sum
