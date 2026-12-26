    .text
    .globl prefix_sum

prefix_sum:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp

    # rdi = n (long, >= 1)
    # rsi = a (const long*)
    # rdx = out (long*)

    # Compute main vector loop bound = n & ~3
    movq    %rdi, %rbp            # rbp = n
    movq    %rdi, %rbx
    andq    $-4, %rbx             # rbx = n & ~3

    # Running prefix accumulator (broadcast of last element)
    vpxor   %ymm0, %ymm0, %ymm0   # initially 0

    # Main vector loop index
    xorq    %r8, %r8

    cmpq    %rbx, %r8
    jae     .L_scalar_tail

.L_vector_loop:
    # Load 4 longs
    vmovdqu (%rsi,%r8,8), %ymm1   # ymm1 = [e0, e1, e2, e3] (low to high)

    # Horizontal prefix within the vector (4 elements)
    # step 1: add shifted-by-1
    vmovdqa %ymm1, %ymm2
    vpalignr $8, %ymm2, %ymm2, %ymm2   # ymm2 = [0, e0, e1, e2]
    vpaddq   %ymm2, %ymm1, %ymm1       # ymm1 = [e0, e0+e1, e1+e2, e2+e3]

    # step 2: add shifted-by-2
    vmovdqa %ymm1, %ymm2
    vpalignr $16, %ymm2, %ymm2, %ymm2  # ymm2 = [0, 0, e0, e0+e1]
    vpaddq   %ymm2, %ymm1, %ymm1       # ymm1 = [e0, e0+e1, e0+e1+e2, e0+e1+e2+e3]

    # Add running prefix from previous iteration
    vpaddq   %ymm0, %ymm1, %ymm1

    # Store to out
    vmovdqu  %ymm1, (%rdx,%r8,8)

    # Extract last element (lane 3) and broadcast for next iteration
    vpermq   $0xFF, %ymm1, %ymm0

    # Advance
    addq     $4, %r8
    cmpq     %rbx, %r8
    jb       .L_vector_loop

.L_scalar_tail:
    # remaining = n - r8
    movq     %rbp, %rcx
    subq     %r8, %rcx
    jz       .L_done

    # scalar running sum
    xorq     %rax, %rax

.L_scalar_loop:
    movq     (%rsi,%r8,8), %r9
    addq     %r9, %rax
    movq     %rax, (%rdx,%r8,8)
    incq     %r8
    decq     %rcx
    jnz      .L_scalar_loop

.L_done:
    vzeroupper
    popq     %rbp
    popq     %rbx
    ret
