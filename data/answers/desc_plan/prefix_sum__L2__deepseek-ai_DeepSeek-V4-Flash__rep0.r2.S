.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13

    # Initialize carry to 0
    xor %r13, %r13

    # rdi = n, rsi = a, rdx = out
    mov %rdi, %rax          # rax = n
    and $~3, %rax           # rax = n4 = n & ~3

    # If n4 == 0, skip vector loop
    test %rax, %rax
    jz .L_scalar_tail

    # Setup vector loop
    mov %rsi, %rbx          # rbx = a
    mov %rdx, %rcx          # rcx = out
    mov %rax, %r12          # r12 = n4 (count left for vector loop)

.L_vector_loop:
    # Load 4 longs from (%rbx) into ymm0
    vmovdqu (%rbx), %ymm0

    # In-vector prefix sum for 4 elements:
    # Step 1: Add elements shifted by 1 position
    # ymm1 = ymm0 shifted right by 8 bytes within each 128-bit lane
    vpslldq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0    # now lane0 = a0, lane1 = a0+a1, lane2 = a2, lane3 = a2+a3

    # Step 2: Add the element 2 positions back (across 128-bit boundary)
    # Need to get the lower 128 bits of ymm0 (elements 0,1) shifted left by 2 elements
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm1   # ymm1 = lower 128 bits in both halves
    vpslldq $16, %ymm1, %ymm1               # shift by 2 elements within each 128-bit lane
    vpaddq %ymm1, %ymm0, %ymm0              # now lane0 = a0, lane1 = a0+a1, lane2 = a0+a1+a2, lane3 = a0+a1+a2+a3

    # Add carry to all lanes
    movq %r13, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq %ymm3, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rcx)

    # Extract last element for carry
    vextracti128 $1, %ymm0, %xmm1
    vmovq %xmm1, %r13

    # Advance pointers and loop
    add $32, %rbx
    add $32, %rcx
    sub $4, %r12
    jnz .L_vector_loop

.L_scalar_tail:
    # remainder = n & 3
    mov %rdi, %rax
    and $3, %rax
    test %rax, %rax
    jz .L_done

    # scalar loop for remaining elements
    mov %rax, %rcx          # rcx = remainder count
    xor %r8, %r8            # index i = 0
.L_scalar_loop:
    mov (%rsi, %r8, 8), %r9
    add %r9, %r13
    mov %r13, (%rdx, %r8, 8)
    inc %r8
    dec %rcx
    jnz .L_scalar_loop

.L_done:
    # restore callee-saved
    pop %r13
    pop %r12
    pop %rbx
    ret
.size prefix_sum, .-prefix_sum
