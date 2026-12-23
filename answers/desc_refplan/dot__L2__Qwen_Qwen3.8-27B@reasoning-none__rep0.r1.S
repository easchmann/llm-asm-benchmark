    .section .text
    .globl dot
    .type dot, @function

dot:
    # Arguments (System V AMD64):
    #   rdi = n
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Result: xmm0 = dot product (double)

    # We'll use:
    #   rax: loop counter / temp
    #   rbx: temp pointer
    #   rcx: temp
    #   r12: n (saved)
    #   r13: x pointer (saved)
    #   r14: y pointer (saved)
    #   ymm0: vector accumulator
    #   ymm1: temp vector
    #   xmm1, xmm2: temp scalars

    # Save original arguments
    mov     r12, rdi          # r12 = n
    mov     r13, rsi          # r13 = x
    mov     r14, rdx          # r14 = y

    # Initialize vector accumulator to zero
    vpxor   ymm0, ymm0, ymm0

    # Check if n >= 4 for vectorized path
    cmp     r12, 4
    jb      .Lscalar_start    # if n < 4, skip to scalar

    # Vectorized loop: process 4 doubles at a time
    # Number of 4-element chunks: n >> 2
    mov     rax, r12
    shr     rax, 2            # rax = n / 4

    mov     rbx, r13          # rbx = current x pointer
    mov     rcx, r14          # rcx = current y pointer

.Lvec_loop:
    vmovupd ymm1, [rbx]       # load 4 doubles from x
    vmulpd  ymm1, ymm1, [rcx] # multiply by 4 doubles from y
    vaddpd  ymm0, ymm0, ymm1  # accumulate

    add     rbx, 32           # advance x pointer by 4*8 = 32 bytes
    add     rcx, 32           # advance y pointer by 4*8 = 32 bytes
    dec     rax
    jnz     .Lvec_loop

    # Reduce ymm0 to a scalar in xmm0
    # ymm0 = [a, b, c, d] (four partial sums)
    # Step 1: Add upper 128 bits to lower 128 bits
    vextractf128 xmm1, ymm0, 1   # xmm1 = [c, d]
    vaddpd   xmm1, xmm1, ymm0    # xmm1 = [a+c, b+d]

    # Step 2: Add the two halves of xmm1
    # Extract the upper double and add to the lower
    vextractf64x1 xmm2, xmm1, 1  # xmm2 = upper double of xmm1 = b+d
    vaddsd   xmm1, xmm1, xmm2    # xmm1 = (a+c) + (b+d)

    # Move result to xmm0
    vmovsd   xmm0, xmm1

.Lscalar_start:
    # Process remaining elements (n mod 4) one by one
    # Starting index for scalar part = (n / 4) * 4 = n - (n & 3)
    mov     rax, r12
    and     rax, 3            # rax = n & 3 (number of remaining elements)
    jz      .Ldone

    # Compute starting index
    mov     rcx, r12
    sub     rcx, rax          # rcx = start index = n - (n & 3)
    shl     rcx, 3            # rcx = byte offset = start_index * 8

    lea     rbx, [r13 + rcx]  # rbx = &x[start]
    lea     rcx, [r14 + rcx]  # rcx = &y[start]

.Lscalar_loop:
    vmulsd   xmm1, [rbx]
    vmulsd   xmm1, xmm1, [rcx]
    vaddsd   xmm0, xmm0, xmm1

    add     rbx, 8
    add     rcx, 8
    dec     rax
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
