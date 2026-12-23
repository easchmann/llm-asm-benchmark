    .file   "nrm2.S"
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Return: %xmm0 = sqrt(sum of squares)

    # Use scalar accumulation with SSE2 for multiply.
    # Unroll by 4 for better performance.

    movq    %rdi, %rcx          # rcx = n
    pxor    %xmm0, %xmm0        # xmm0 = 0.0 (accumulator, use element 0)
    # We'll also use xmm1, xmm2, xmm3 as temps for unrolled iterations.

    # Main loop: process 4 elements at a time
    .Lloop4:
    cmpq    $4, %rcx
    jl      .Ltail

    # i = 0
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    # i = 1
    movsd   8(%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

    # i = 2
    movsd   16(%rsi), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0

    # i = 3
    movsd   24(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    addq    $32, %rsi
    subq    $4, %rcx
    jmp     .Lloop4

.Ltail:
    # Handle 0-3 remaining elements
    testq   %rcx, %rcx
    je      .Ldone

    # Process remaining elements one by one
    .Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    # sqrt(xmm0)
    sqrtsd  %xmm0, %xmm0

    ret

    .size   nrm2, .-nrm2
