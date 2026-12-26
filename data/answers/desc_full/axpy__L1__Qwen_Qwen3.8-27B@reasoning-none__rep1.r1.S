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

    # Load scalar a into xmm1
    movsd %xmm0, %xmm1    # xmm1 = a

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

    # Multiply by a (broadcast xmm1 to ymm1 for ymm multiply)
    vcvtpd2ps %ymm0, %ymm0   # not needed, let's use vmulpd with ymm
    # Actually, vmulpd can do ymm * ymm. We need to broadcast a.
    # Let's use vbroadcastsd to get a full ymm with a, or use vmulpd with xmm.
    # vmulpd ymm, xmm, ymm is not valid. We need ymm * ymm or xmm * xmm.
    # Let's broadcast a into a ymm register.
    # Use vbroadcastsd %xmm1, %ymm1 to get ymm1 = a in all 4 lanes.
    # But we already have xmm1 = a. Let's broadcast it.
    
    # Actually, let's restructure: broadcast a into ymm1 once before the loop.
    # For now, inside the loop:
    vbroadcastsd %xmm1, %ymm1   # ymm1 = a (broadcast across all 4 double lanes)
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

.Laxpy_scalar_loop:
    testq %rax, %rax
    je .Laxpy_end

    # Scalar: y[i] = a * x[i] + y[i]
    movsd (%r12), %xmm2       # xmm2 = x[i]
    mulsd %xmm1, %xmm2        # xmm2 = a * x[i]
    movsd (%r13), %xmm0       # xmm0 = y[i]
    addsd %xmm2, %xmm0        # xmm0 = y[i] + a*x[i]
    movsd %xmm0, (%r13)       # y[i] = xmm0

    addq $8, %r12             # x += 1 double
    addq $8, %r13            # y += 1 double
    decq %rax
    jnz .Laxpy_scalar_loop

.Laxpy_end:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size axpy, .-axpy
