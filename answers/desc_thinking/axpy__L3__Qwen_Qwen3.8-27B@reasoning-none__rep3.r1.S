# axpy: y += a * x, in place
# void axpy(long n, double a, const double *x, double *y)
# System V ABI: n -> %rdi, a -> %xmm0, x -> %rsi, y -> %rdx
# Uses AVX (ymm registers, 4 doubles each)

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

    # Save callee-saved registers we will use: %rbx, %r12, %r13, %r14, %r15
    # We don't actually need %rbx or %rbp, so we'll just use the others.
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load a into YMM broadcast
    # a is in %xmm0. Broadcast to all 4 lanes.
    vbroadcastsd %xmm0, %ymm0   # %ymm0 = [a, a, a, a]

    # Set up pointers
    # %rsi = x
    # %rdx = y
    # %rdi = n

    # We'll use:
    #   %r12 = x pointer
    #   %r13 = y pointer
    #   %r14 = n (remaining count)
    #   %r15 = loop counter (number of full 4-element blocks)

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
    vmovapd (%r12), %ymm1
    # Multiply by a
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load 4 doubles from y
    vmovapd (%r13), %ymm2
    # Add
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store back to y
    vmovapd %ymm2, (%r13)

    # Advance pointers
    addq    $32, %r12
    addq    $32, %r13
    decq    %r15
    jmp     .Lmain_loop

.Lmain_done:
    # Handle remaining elements: n % 4 = 1, 2, or 3
    # Remaining count = original n & 3
    # %r14 still has the original n
    movq    %r14, %r15
    andq    $3, %r15

    # We need 'a' as a scalar. We have it in %ymm0.
    # We'll extract the low double into %xmm3 for scalar use.
    # But we don't want to clobber %ymm0 yet. Let's just use the low 64 bits.
    # Actually, we can use vmulsd with the low part of %ymm0 by using %xmm0 (low part of ymm0).
    # Wait, in AVX, the low 128 bits of %ymm0 are accessible via %xmm0.
    # So we can do: vmulsd %xmm0, %xmm1, %xmm1 where %xmm0 holds 'a' (low double).
    # Let's verify: %xmm0 is the low 128 bits of %ymm0. Since we broadcast a,
    # %xmm0 contains [a, a] in its 2 lanes, but the low 64 bits is 'a'.
    # So vmulsd %xmm0, %xmm1, %xmm1 will multiply by the low double of %xmm0, which is 'a'.

    # Process remaining scalars
    .Lscalar_loop:
    testq   %r15, %r15
    je      .Ldone

    # Load one double from x into %xmm1
    vmovsd  (%r12), %xmm1
    # Multiply by a (low 64 bits of %xmm0)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Load y element into %xmm2
    vmovsd  (%r13), %xmm2
    # Add
    vaddsd  %xmm1, %xmm2, %xmm2
    # Store back to y
    vmovsd  %xmm2, (%r13)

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
    ret

    .size   axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
