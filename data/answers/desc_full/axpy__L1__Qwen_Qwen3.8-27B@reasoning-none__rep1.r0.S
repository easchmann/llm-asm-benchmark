    .text
    .globl axpy
    .type axpy, @function

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13

    # r12 = x
    # r13 = y
    # rbx = n (loop counter for scalar remainder)
    # r14 or use rax for chunk counter

    movq %rsi, %r12       # r12 = x
    movq %rdx, %r13       # r13 = y
    movq %rdi, %rbx       # rbx = n

    # Load a into xmm1
    movsd %xmm0, %xmm1    # xmm1 = a

    # Check if n == 0
    testq %rbx, %rbx
    je .Laxpy_end

    # Process full 8-double chunks with AVX
    # chunks = n >> 3
    movq %rbx, %rax
    shrq $3, %rax          # rax = number of 8-element chunks

    # Pointer tracking: r12 = x, r13 = y (both advance)
    # rax = remaining chunks

.Laxpy_vec_loop:
    testq %rax, %rax
    je .Laxpy_scalar

    vmovupd (%r12), %ymm0     # ymm0 = x[i..i+7]
    vmulpd  %xmm1, %ymm0, %ymm0  # ymm0 = a * x[i..i+7]
    vmovupd (%r13), %ymm1     # ymm1 = y[i..i+7]
    vaddpd  %ymm0, %ymm1, %ymm0  # ymm0 = a*x + y
    vmovupd %ymm0, (%r13)     # y[i..i+7] = ymm0

    addq $64, %r12            # x += 8 doubles = 64 bytes
    addq $64, %r13            # y += 8 doubles = 64 bytes
    decq %rax
    jnz .Laxpy_vec_loop

.Laxpy_scalar:
    # Handle remainder: n % 8 elements
    # Original n was in rbx, we processed (n>>3)*8 elements
    # Remaining = n & 7
    movq %rbx, %rax
    andq $7, %rax             # rax = n % 8

.Laxpy_scalar_loop:
    testq %rax, %rax
    je .Laxpy_end

    # Scalar: y[i] = a * x[i] + y[i]
    movsd (%r12), %xmm0       # xmm0 = x[i]
    movsd %xmm1, %xmm0        # xmm0 = a (wait, that overwrites)
    # Let me fix:
    # xmm1 holds a
    # Load x[i] into xmm2, multiply by a, add y[i]

    movsd (%r12), %xmm2       # xmm2 = x[i]
    mulsd %xmm1, %xmm2        # xmm2 = a * x[i]
    movsd (%r13), %xmm0       # xmm0 = y[i]
    addsd %xmm2, %xmm0        # xmm0 = y[i] + a*x[i]
    movsd %xmm0, (%r13)       # y[i] = xmm0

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
