.section .text
.globl scal
.type scal, @function
scal:
    # Arguments per System V AMD64 ABI:
    # rdi = n (long)
    # rsi = x (double*)
    # xmm0 = a (double)

    movq    %rdi, %rcx            # Copy n to rcx for loop counter
    movq    %rsi, %rax            # Copy x to rax for pointer arithmetic

    vbroadcastsd %xmm0, %ymm0     # Broadcast scalar 'a' to all 4 lanes of ymm0

    cmpq    $4, %rcx
    jl      .L_scalar_cleanup     # If n < 4, skip vector loop

.L_vector_loop:
    vmovupd (%rax), %ymm1         # Load 4 doubles from x (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1   # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rax)         # Store 4 doubles to x (unaligned)

    addq    $32, %rax             # Advance pointer by 4 * sizeof(double)
    subq    $4, %rcx              # Decrease element count by 4
    cmpq    $4, %rcx
    jge     .L_vector_loop        # Loop while at least 4 elements remain

.L_scalar_cleanup:
    testq   %rcx, %rcx
    jz      .L_exit               # No remainder elements

.L_scalar_loop:
    vmovsd  (%rax), %xmm1         # Load 1 double (VEX encoded to avoid AVX-SSE transition)
    vmulsd  %xmm0, %xmm1, %xmm1   # Multiply by 'a' (still in xmm0)
    vmovsd  %xmm1, (%rax)         # Store 1 double

    addq    $8, %rax              # Advance pointer by sizeof(double)
    decq    %rcx
    jnz     .L_scalar_loop

.L_exit:
    vzeroupper                    # Clear upper YMM state for ABI compliance
    ret

.size scal, .-scal
