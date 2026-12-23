    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n (long)
    #   %rsi = a (double, passed in xmm0 in the standard ABI, but the problem
    #          statement says it's in %rsi as a "double a" argument. Let's re-read.
    #          
    # Wait, the problem says:
    # void axpy(long n, double a, const double *x, double *y)
    # 
    # In the System V AMD64 ABI:
    #   - %rdi = n
    #   - double a is passed in %xmm0
    #   - %rdx = x
    #   - %rcx = y
    #
    # The previous code assumed 'a' was in %rsi, which is incorrect for a double
    # argument in System V. The double 'a' is in %xmm0.
    #
    # Let's verify the calling convention again.
    # For: void axpy(long n, double a, const double *x, double *y)
    # Arg 1: long n -> %rdi
    # Arg 2: double a -> %xmm0
    # Arg 3: const double *x -> %rdx
    # Arg 4: double *y -> %rcx

    # Check if n == 0
    testq %rdi, %rdi
    je .Ldone

    # 'a' is already in %xmm0 from the caller.
    # We need to broadcast it to %ymm0 for AVX operations.
    vpbroadcastsd %xmm0, %ymm0

    # Save original n in %rax for the main loop
    movq %rdi, %rax

    # Vector loop: process 8 doubles at a time
    # Loop while n >= 8
.Lvec_loop:
    cmpq $8, %rax
    jl .Lscalar_start

    # Load 8 doubles from x
    vmovupd (%rdx), %ymm1
    # Load 8 doubles from y
    vmovupd (%rcx), %ymm2
    # Multiply x by a (vmulpd ymm1, ymm0 -> ymm1 = ymm1 * ymm0)
    vmulpd %ymm0, %ymm1
    # Add to y (vaddpd ymm2, ymm1 -> ymm2 = ymm2 + ymm1)
    vaddpd %ymm1, %ymm2
    # Store result back to y
    vmovupd %ymm2, (%rcx)

    # Advance pointers by 64 bytes (8 * 8)
    addq $64, %rdx
    addq $64, %rcx

    # Decrement count by 8
    subq $8, %rax
    jmp .Lvec_loop

.Lscalar_start:
    # Scalar loop for remaining elements (0 to 7)
    # n is in %rax, which is now < 8
    # Use %xmm1 for a*x[i], %xmm2 for y[i]
    testq %rax, %rax
    je .Ldone

.Lscalar_loop:
    # Load x[i]
    movsd (%rdx), %xmm1
    # Multiply by a (mulsd xmm1, xmm0 -> xmm1 = xmm1 * xmm0)
    mulsd %xmm0, %xmm1
    # Load y[i]
    movsd (%rcx), %xmm2
    # Add (addsd xmm2, xmm1 -> xmm2 = xmm2 + xmm1)
    addsd %xmm1, %xmm2
    # Store back to y[i]
    movsd %xmm2, (%rcx)

    # Advance pointers by 8 bytes
    addq $8, %rdx
    addq $8, %rcx

    # Decrement count
    decq %rax
    jnz .Lscalar_loop

.Ldone:
    ret

    .size axpy, .-axpy
