.globl dot
.type dot, @function
dot:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Initialize accumulator to zero
    vxorpd %ymm0, %ymm0, %ymm0

    # Compute n//4 and n%4
    movq %rdi, %r8          # r8 = n
    shrq $2, %r8            # r8 = n // 4 (number of AVX2 iterations)
    andq $3, %rdi           # rdi = n % 4 (remaining scalar elements)

    # Check if we have vector iterations
    testq %r8, %r8
    jz .L_scalar_loop

    # Main AVX2 loop: process 4 doubles at a time
    movq %r8, %rcx          # rcx = loop counter
.L_vector_loop:
    vmovupd (%rsi), %ymm1   # load 4 doubles from x
    vmovupd (%rdx), %ymm2   # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm3  # multiply element-wise
    vaddpd %ymm3, %ymm0, %ymm0  # accumulate
    addq $32, %rsi          # advance x pointer by 4*8 bytes
    addq $32, %rdx          # advance y pointer by 4*8 bytes
    decq %rcx
    jnz .L_vector_loop

    # Horizontal reduction of ymm0 (4 partial sums) to xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = low 2 + high 2 (2 doubles)
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = high double of xmm0
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 = sum of both -> final scalar

.L_scalar_loop:
    # Handle remaining elements (rdi = n % 4)
    testq %rdi, %rdi
    jz .L_done
    movq %rdi, %rcx
.L_scalar_iter:
    movsd (%rsi), %xmm1     # load 1 double from x
    movsd (%rdx), %xmm2     # load 1 double from y
    mulsd %xmm2, %xmm1      # multiply
    addsd %xmm1, %xmm0      # accumulate
    addq $8, %rsi           # advance x pointer by 8 bytes
    addq $8, %rdx           # advance y pointer by 8 bytes
    decq %rcx
    jnz .L_scalar_iter

.L_done:
    # Zero upper halves of YMM registers to avoid AVX-SSE transition penalties
    vzeroupper

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
.size dot, .-dot
