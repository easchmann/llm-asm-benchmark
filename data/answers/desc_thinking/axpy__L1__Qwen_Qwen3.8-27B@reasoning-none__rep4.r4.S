    .text
    .globl axpy
    .type axpy, @function

axpy:
    # void axpy(long n, double a, const double *x, double *y)
    # System V calling convention:
    #   rdi = n
    #   xmm0 = a (double)
    #   rdx = x
    #   rcx = y

    # Check if n <= 0
    testq   %rdi, %rdi
    jle     .Laxpy_done

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # rdi = n
    # xmm0 = a
    # rdx = x pointer
    # rcx = y pointer

    # Compute remainder = n % 8
    movq    %rdi, %r12
    andq    $7, %r12

    # Process the first (n % 8) elements with scalar operations
.Laxpy_tail:
    testq   %r12, %r12
    jz      .Laxpy_tail_done

    # y[i] = a * x[i] + y[i]
    movsd   (%rdx), %xmm1       # load x[i]
    mulsd   %xmm0, %xmm1        # xmm1 = a * x[i]
    addsd   (%rcx), %xmm1       # xmm1 = a * x[i] + y[i]
    movsd   %xmm1, (%rcx)       # store to y[i]

    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r12
    jmp     .Laxpy_tail

.Laxpy_tail_done:
    # Now process the remaining elements in chunks of 8
    # Remaining count is a multiple of 8
    andq    $~7, %rdi
    testq   %rdi, %rdi
    jz      .Laxpy_done

    # Broadcast 'a' (in xmm0) to ymm0 for AVX2 operations
    # xmm0 contains the double 'a'. We need to broadcast it to all 4 doubles in ymm0.
    # vshufpd $3, %xmm0, %xmm0, %xmm1  -> xmm1 = [a, a]
    # Then broadcast xmm1 to ymm0 using vbroadcastf128
    vshufpd $3, %xmm0, %xmm0, %xmm1
    vbroadcastf128 %xmm1, %ymm0

    # Main loop: process 4 doubles at a time (32 bytes per iteration)
.Laxpy_main:
    # Load 4 doubles from x
    vmovupd (%rdx), %ymm1
    # Load 4 doubles from y
    vmovupd (%rcx), %ymm2
    # ymm1 = ymm1 * ymm0 (a * x[i..i+3])
    vmulpd  %ymm0, %ymm1, %ymm1
    # ymm1 = ymm1 + ymm2 (a * x[i..i+3] + y[i..i+3])
    vaddpd  %ymm2, %ymm1, %ymm1
    # Store result to y
    vmovupd %ymm1, (%rcx)

    # Advance pointers
    addq    $32, %rdx           # 4 doubles * 8 bytes
    addq    $32, %rcx
    # Decrement remaining count by 4
    subq    $4, %rdi
    # Check if more to do
    testq   %rdi, %rdi
    jnz     .Laxpy_main

.Laxpy_done:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
