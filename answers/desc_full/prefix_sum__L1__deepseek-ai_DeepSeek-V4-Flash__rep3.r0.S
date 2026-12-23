    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a
    # rdx = out

    xor   %rax, %rax              # scalar prefix sum accumulator
    xor   %ecx, %ecx              # loop counter (i)

    # Handle vector part if n >= 8
    cmp   $8, %rdi
    jl    .L_scalar_loop

    # Vectorized prefix sum using AVX2 (process 4 longs at a time)
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator (4 longs), starts at 0
    vxorpd %ymm1, %ymm1, %ymm1   # first half of vector accumulator
    vxorpd %ymm2, %ymm2, %ymm2   # second half of vector accumulator

    mov   %rdi, %r8
    and   $-4, %r8               # number of elements in vector blocks (multiple of 4)
    shr   $2, %r8                # number of quadruples

    xor   %r9, %r9               # vector block index

.L_vector_loop:
    # Load 4 longs from a
    vmovdqu (%rsi,%r9,8), %ymm3

    # Prefix sum within a 4-lane vector:
    # We have to do a sequential dependency chain, only 4 elements
    vpaddq %ymm3, %ymm0, %ymm0   # acc += a[i..i+3]
    # Now store partial results: 
    vmovdqu %ymm0, (%rdx,%r9,8)

    # For next vector group, need correct scalar prefix from previous
    # Update scalar accumulator from last element of this group
    vpermq $0b00111000, %ymm0, %ymm4   # move element 3 to position 0
    vmovq %xmm4, %rax                  # scalar = acc[3] 

    inc   %r9
    cmp   %r8, %r9
    jl    .L_vector_loop

    # Now scalar part for remaining elements (0..3 elements)
    mov   %r8, %rcx
    shl   $2, %rcx                     # i = number of elements processed in vectors

.L_scalar_loop:
    cmp   %rdi, %rcx
    jge   .L_done
    mov   (%rsi,%rcx,8), %r10
    add   %r10, %rax
    mov   %rax, (%rdx,%rcx,8)
    inc   %rcx
    jmp   .L_scalar_loop

.L_done:
    ret

    .size prefix_sum, .-prefix_sum
