    .text
    .globl prefix_sum

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Copy arguments to preserved registers
    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r12          # r12 = a
    movq    %rdx, %r13          # r13 = out

    # Initialize running sum to 0
    xorl    %eax, %eax          # rax = 0

    # Compute vector count: n / 4
    movq    %rbx, %r14
    shrq    $2, %r14            # r14 = n >> 2

    # If no vector blocks, skip to scalar tail
    testq   %r14, %r14
    jz      .Lscalar_tail

    # Set up pointers for vector loop
    movq    %r12, %rsi          # rsi = current a pointer
    movq    %r13, %rdx          # rdx = current out pointer

    # Vector loop counter
    movq    %r14, %rcx          # rcx = vector_count

.Lvector_loop:
    # Load 4 longs from input (unaligned)
    vmovdqu (%rsi), %ymm0       # ymm0 = a[0], a[1], a[2], a[3]

    # Compute intra-block prefix sums:
    # Start with ymm1 = ymm0 (copy)
    vmovdqa %ymm0, %ymm1

    # Shift right by 8 bytes (1 long) and add
    vpslldq $8, %ymm1, %ymm2    # ymm2 = [0, a0, a1, a2] (shifted)
    vpaddq  %ymm2, %ymm1, %ymm1 # ymm1 = [a0, a0+a1, a1+a2, a2+a3]

    # Shift right by 16 bytes (2 longs) and add
    vpslldq $16, %ymm1, %ymm2   # ymm2 = [0, 0, a0, a0+a1]
    vpaddq  %ymm2, %ymm1, %ymm1 # ymm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # Add running scalar sum to all lanes
    vpbroadcastq %rax, %ymm2     # ymm2 = [rax, rax, rax, rax]
    vpaddq  %ymm2, %ymm1, %ymm1 # add running sum

    # Store result
    vmovdqu %ymm1, (%rdx)

    # Update running sum: add all 4 input values
    # We can extract the total by summing lanes of ymm0
    # Use vpshufd + vpaddq to reduce
    vpermq  $0b11100101, %ymm0, %ymm2   # shuffle: [a0,a1, a2,a3, a0,a1] (upper needed)
    vpaddq  %ymm2, %ymm0, %ymm2         # adds lower+upper pairs
    vpermq  $0b10010010, %ymm2, %ymm3   # shuffle to combine
    vpaddq  %ymm3, %ymm2, %ymm2
    vmovq   %xmm2, %rax                 # extract low 64 bits (total sum)

    # Advance pointers by 32 bytes
    addq    $32, %rsi
    addq    $32, %rdx

    # Decrement loop counter
    decq    %rcx
    jnz     .Lvector_loop

    # Now handle scalar remainder
.Lscalar_tail:
    # Compute remainder: n % 4
    movq    %rbx, %rcx
    andq    $3, %rcx            # rcx = n & 3

    # If zero, we're done
    testq   %rcx, %rcx
    jz      .Ldone

    # Set pointers to current position
    # rsi/r12 and rdx/r13 already point past vector blocks
    movq    %r12, %rsi
    movq    %r13, %rdx
    # Add offset for vector blocks processed
    leaq    (%r12, %r14, 8), %rsi  # rsi = a + 4*vector_count*8
    leaq    (%r13, %r14, 8), %rdx  # rdx = out + 4*vector_count*8
    # Note: r14 still holds vector_count, so multiply by 4 and 8

.Lscalar_loop:
    # Load value from input
    movq    (%rsi), %r8
    # Accumulate
    addq    %r8, %rax
    # Store
    movq    %rax, (%rdx)

    # Advance
    addq    $8, %rsi
    addq    $8, %rdx

    # Decrement
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
