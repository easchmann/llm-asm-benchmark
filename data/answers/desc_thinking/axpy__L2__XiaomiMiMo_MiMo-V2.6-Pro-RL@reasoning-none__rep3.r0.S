    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi : long n
    #   xmm0: double a
    #   rsi : const double *x
    #   rdx : double *y

    # --- Prologue and Setup ---
    # Set the loop counter to n.
    movq    %rdi, %rcx
    # Zero-extend 'a' and broadcast it to the 4 doubles of a YMM register.
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    vshufpd $0, %ymm0, %ymm0, %ymm0

    # If there are fewer than 4 elements, the SIMD loop cannot run.
    # Ternary operator in C compiler output: (n >= 4) ? n - 4 : -1
    leaq    -4(%rdi), %rax      # rax = n - 4
    cmpq    $4, %rdi            # Compare n with 4
    movq    $-1, %r8            # Prepare constant -1
    cmovle  %r8, %rax           # If n <= 4, rax = -1. Else, rax = n-4.
                                # The instruction is cmov-not-above-or-equal (CF|ZF),
                                # so cmovle is correct.

    cmpq    $4, %rdi
    jl      .Lremainder_loop    # If n < 4, skip the vectorized part.

    # Normalize rax to be a multiple of 4 for the loop condition.
    shrq    $2, %rax
    shlq    $2, %rax

    # --- Vectorized Loop ---
    # This loop processes 4 doubles at a time.
.Lvector_loop:
    # Load 4 doubles from x
    vmovupd (%rsi, %rcx, 8), %ymm1
    # Multiply x by the broadcasted 'a'
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load 4 doubles from y
    vmovupd (%rdx, %rcx, 8), %ymm2
    # Add the product to y
    vaddpd  %ymm2, %ymm1, %ymm2
    # Store the result back to y
    vmovupd %ymm2, (%rdx, %rcx, 8)

    # Update the counter and loop
    subq    $4, %rcx
    cmpq    %rcx, %rax
    jne     .Lvector_loop

    # The VZEROUPPER instruction is used to avoid performance penalties
    # when transitioning between AVX and legacy SSE instructions.
    vzeroupper

.Lremainder_loop:
    # This loop handles any remaining elements (n % 4).
    # The counter 'rcx' holds the current number of elements left.
.Lremainder_loop:
    testq   %rcx, %rcx
    jz      .Ldone              # If rcx is 0, we are finished.

    # Decrement the counter to use it as an index.
    decq    %rcx
    
    # Load the i-th doubles from x and y using the 'a' scalar in xmm0.
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rdx, %rcx, 8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx, %rcx, 8)

    # Loop back
    jmp     .Lremainder_loop

.Ldone:
    # The function has no return value, so we just return.
    ret
    .size axpy, .-axpy
