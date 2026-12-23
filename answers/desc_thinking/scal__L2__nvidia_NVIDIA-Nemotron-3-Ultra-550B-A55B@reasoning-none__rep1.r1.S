.section .text
.balign 32
.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# RDI = n (length)
# RSI = a (scalar value)
# RDX = x (pointer to vector)

scal:
    # Handle n <= 0 gracefully (spec says n >= 1)
    testq   %rdi, %rdi
    jle     .Lreturn

    # Load scalar 'a' into xmm0 (low 64 bits)
    movq    %rsi, %xmm0

    # Broadcast scalar to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

.Laligned_loop:
    # Process 4 elements per iteration while n >= 4
    cmpq    $4, %rdi
    jl      .Lscalar_tail

    # Load 4 doubles (unaligned load works for both aligned/unaligned)
    vmovupd (%rdx), %ymm1
    # Multiply
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles
    vmovupd %ymm1, (%rdx)

    # Advance pointer and counter
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Laligned_loop

.Lscalar_tail:
    # Process remaining 0-3 elements
    testq   %rdi, %rdi
    jle     .Lreturn

.Lscalar_loop:
    # Load single double
    vmovsd  (%rdx), %xmm1
    # Multiply by scalar (xmm0 has 'a' in low 64 bits)
    vmulsd  %xmm0, %xmm1, %xmm1
    # Store back
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    # Clean up AVX upper state for ABI compatibility
    vzeroupper
    ret

.size scal, .-scal
