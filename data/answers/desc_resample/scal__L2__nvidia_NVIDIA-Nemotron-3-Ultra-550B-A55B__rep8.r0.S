.section .text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x

    testq   %rdi, %rdi          # Check if n <= 0
    jle     .Lend               # If n <= 0, return (though n >= 1 per spec)

    # Broadcast scalar 'a' (in xmm0) to all 4 lanes of ymm0
    vbroadcastsd  %xmm0, %ymm0

    # Setup vector loop counter: n / 4
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    je      .Lscalar_cleanup    # If n < 4, skip vector loop

    # Vector loop: process 4 doubles (32 bytes) per iteration
    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1       # Load 4 doubles from x (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1 # Multiply by broadcasted 'a'
    vmovupd %ymm1, (%rsi)       # Store 4 doubles back to x (unaligned)
    addq    $32, %rsi           # Advance pointer by 4 * 8 bytes
    decq    %rcx
    jne     .Lvector_loop

# Scalar cleanup for remaining 1-3 elements
.Lscalar_cleanup:
    andq    $3, %rdi            # rdi = n % 4
    je      .Lend

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1       # Load 1 double
    vmulsd  %xmm0, %xmm1, %xmm1 # Multiply by scalar 'a' (low 64 bits of xmm0/ymm0)
    vmovsd  %xmm1, (%rsi)       # Store 1 double
    addq    $8, %rsi            # Advance pointer by 8 bytes
    decq    %rdi
    jne     .Lscalar_loop

.Lend:
    ret

.size scal, .-scal
