    .text
    .globl axpy
    .type axpy, @function

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V ABI: rdi = n, xmm0 = a, rsi = x, rdx = y

    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13

    # Set up working registers
    movq %rsi, %r12       # r12 = x pointer
    movq %rdx, %r13       # r13 = y pointer
    movq %rdi, %rbx       # rbx = n

    # Broadcast a into ymm1 for vector operations
    # First, a is in xmm0. Broadcast it to ymm1.
    vbroadcastsd %xmm0, %ymm1   # ymm1 = a (all 4 double lanes)

    # Check if n == 0
    testq %rbx, %rbx
    je .Laxpy_end

    # Count how many 8-element chunks we can process with AVX
    movq %rbx, %rax
    shrq $3, %rax          # rax = n / 8 (number of 8-double chunks)

.Laxpy_vec_loop:
    testq %rax, %rax
    je .Laxpy_scalar

    # Load 8 doubles from x into ymm0
    vmovupd (%r12), %ymm0

    # Multiply by a
    vmulpd  %ymm1, %ymm0, %ymm0  # ymm0 = a * x[i..i+7]

    # Load 8 doubles from y
    vmovupd (%r13), %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0  # ymm0 = a*x + y
    vmovupd %ymm0, (%r13)        # store back to y

    addq $64, %r12            # x += 8 * 8 = 64 bytes
    addq $64, %r13            # y += 64 bytes
    decq %rax
    jnz .Laxpy_vec_loop

.Laxpy_scalar:
    # Handle remainder: n % 8 elements
    movq %rbx, %rax
    andq $7, %rax             # rax = n % 8

    # For scalar, use a from xmm0 (still available)
.Laxpy_scalar_loop:
    testq %rax, %rax
    je .Laxpy_end

    # Scalar: y[i] = a * x[i] + y[i]
    movsd (%r12), %xmm2       # xmm2 = x[i]
    mulsd %xmm0, %xmm2        # xmm2 = a * x[i]
    movsd (%r13), %xmm3       # xmm3 = y[i]
    addsd %xmm2, %xmm3        # xmm3 = y[i] + a*x[i]
    movsd %xmm3, (%r13)       # y[i] = xmm3

    addq $8, %r12             # x += 1 double
    addq $8, %r13             # y += 1 double
    decq %rax
    jnz .Laxpy_scalar_loop

.Laxpy_end:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size axpy, .-axpy
