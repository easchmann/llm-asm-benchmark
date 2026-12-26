    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Arguments: %rdi = n, %rsi = x
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r13          # r13 = n
    movq    %rsi, %r12          # r12 = x

    # Initialize accumulator to zero
    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0

    # Handle scalar-only case or small n
    cmpq    $4, %r13
    jb      .L_all_scalar

    # Vectorized loop: process 4 doubles at a time
    movq    %r13, %r14          # r14 = n
    andq    $-4, %r14           # r14 = n & ~3 (multiple of 4)

.L_vec_loop:
    vmovupd %ymm1, (%r12)
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %r12
    subq    $4, %r14
    jg      .L_vec_loop

    # Combine 4 lanes of ymm0 into a scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [x2, x3] (upper 128 bits)
    vaddpd  %xmm0, %xmm1, %xmm1      # xmm1 = [x0+x2, x1+x3]
    movhlps %xmm1, %xmm2             # xmm2 = [x1+x3, x1+x3]
    vaddsd  %xmm1, %xmm2, %xmm2      # xmm2 = (x0+x2) + (x1+x3) = total of vector part

    # Move the combined sum to xmm0 for scalar continuation
    vmovsd  %xmm2, %xmm0

    # Calculate how many scalar elements remain
    movq    %r13, %r14
    andq    $3, %r14          # r14 = n % 4

    # Advance pointer past vectorized portion
    # We already processed (n/4)*4 elements, so r12 is already at the right position
    # Process remaining scalar elements
.L_scalar_loop:
    testq   %r14, %r14
    jle     .L_done_vec

    vmovsd  %xmm3, (%r12)
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $8, %r12
    decq    %r14
    jmp     .L_scalar_loop

.L_done_vec:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.L_all_scalar:
    # n < 4, process all as scalars
    movq    %r13, %r14
    vxorpd  %xmm0, %xmm0, %xmm0   # accumulator for sum of squares

.L_scalar_only:
    testq   %r14, %r14
    jle     .L_sqrt_scalar

    vmovsd  %xmm3, (%r12)
    vmulsd  %xmm3, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $8, %r12
    decq    %r14
    jmp     .L_scalar_only

.L_sqrt_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size nrm2, .-nrm2
