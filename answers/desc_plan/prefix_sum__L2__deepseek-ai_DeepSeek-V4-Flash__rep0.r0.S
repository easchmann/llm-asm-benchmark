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
    mov %rdi, %r12          # r12 = n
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

    # In-vector prefix sum:
    # ymm1 = ymm0 shifted left by 8 bytes (within each 128-bit half)
    vpslldq $8, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0    # now lane i = sum of a[j..i] in half

    # shift across 128-bit boundary: move upper half down
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm2   # ymm2 = low half copies of high half? We'll do manually
    # Actually do: ymm2 = high 128 bits moved to low
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm2   # ymm2 = lower 128 bits of ymm0 (elements 0,1)
    # Now add shifted-by-2 elements: want ymm2 to contain [x2,x3] in lower half
    # Better approach: use vpalignr on full 256? We'll use two steps:
    # First get upper 128 bits into lower with vperm2i128
    vperm2i128 $0x31, %ymm0, %ymm0, %ymm1   # ymm1 = upper 128 bits of ymm0 (elements 2,3)
    vpaddq %ymm1, %ymm0, %ymm0              # now lane0 = a0, lane1 = a0+a1, lane2 = a0+a1+a2, lane3 = a0+a1+a2+a3

    # Add carry to all lanes
    movq %r13, %xmm3
    vpbroadcastq %xmm3, %ymm3
    vpaddq %ymm3, %ymm0, %ymm0

    # Store result
    vmovdqu %ymm0, (%rcx)

    # Extract last element for carry
    vpextrq $3, %ymm0, %r13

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
