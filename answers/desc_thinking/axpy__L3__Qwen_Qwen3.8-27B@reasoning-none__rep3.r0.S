# axpy: y += a * x, in place
# void axpy(long n, double a, const double *x, double *y)
# System V ABI: n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
# Uses AVX2 (ymm registers, 4 doubles each)

    .file   "axpy.s"
    .globl  axpy
    .type   axpy, @function

axpy:
    # arguments:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x
    #   %rdx = y

    # We will process in chunks of 4 doubles (32 bytes) using YMM registers.
    # n >= 1, so we don't need to handle n == 0.

    # Save callee-saved registers we will use: %r12, %r13, %r14, %r15, %rbx, %rbp
    pushq   %rbp
    movq    %rbp, %rsp      # not necessary but let's keep stack aligned; actually we'll manage carefully
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load a into YMM broadcast
    # a is in %xmm0. Broadcast to all 4 lanes.
    vmovapd %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm2   # %ymm2 = [a, a, a, a]

    # Set up pointers
    # %rsi = x
    # %rdx = y
    # %rdi = n

    # We'll use:
    #   %r12 = x pointer
    #   %r13 = y pointer
    #   %r14 = n (remaining count)
    #   %r15 = loop counter or just use remaining

    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rdi, %r14

    # Compute number of full 4-element blocks
    # n / 4 = n >> 2
    movq    %r14, %r15
    shrq    $2, %r15          # %r15 = n / 4

    # Main loop: process 4 doubles at a time
.Lmain_loop:
    testq   %r15, %r15
    je      .Lmain_done

    # Load 4 doubles from x
    vmovapd (%r12), %ymm0
    # Multiply by a
    vmulpd  %ymm2, %ymm0, %ymm0
    # Load 4 doubles from y
    vmovapd (%r13), %ymm1
    # Add
    vaddpd  %ymm0, %ymm1, %ymm1
    # Store back to y
    vmovapd %ymm1, (%r13)

    # Advance pointers
    addq    $32, %r12
    addq    $32, %r13
    decq    %r15
    jmp     .Lmain_loop

.Lmain_done:
    # Handle remaining elements: n % 4 = 1, 2, or 3
    # Remaining count = original n - 4*(n/4)
    # We can compute: rem = %r14 - (4 * %r15_original). But we overwrote %r15.
    # Actually, let's recompute: rem = %r14 & 3
    movq    %r14, %r15
    andq    $3, %r15

    # Process remaining scalars
    .Lscalar_loop:
    testq   %r15, %r15
    je      .Ldone

    # Load one double from x
    movsd   (%r12), %xmm0
    # Multiply by a (broadcast of a in %ymm2, but we can use the low double)
    # We have a in %ymm2. Let's just multiply xmm0 by the low double of a.
    # Actually, we can use: vextractpd $0, %ymm2, %xmm1 then vmulsd
    # Or simpler: we saved a initially. Let me reload or keep a in a scalar register.
    # Let's extract a to %xmm1
    vextractpd $0, %ymm2, %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    # Load y element
    movsd   (%r13), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    decq    %r15
    jmp     .Lscalar_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
