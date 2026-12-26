.section .text
.balign 32
.globl scal
.type scal, @function

# void scal(long n, double a, double *x)
# RDI = n (length)
# RSI = a (scalar value)
# RDX = x (pointer to vector)

scal:
    # Edge case: n <= 0 (though spec says n >= 1, handle gracefully)
    testq   %rdi, %rdi
    jle     .Lreturn

    # Broadcast scalar 'a' to all lanes of YMM0
    vbroadcastsd    %xmm1, %ymm0     # xmm1 holds 'a' (from RSI via xmm1)

    # Align destination pointer (RDX) to 32-byte boundary
    movq    %rdx, %rax
    andq    $31, %rax                # rax = offset from alignment
    testq   %rax, %rax
    jz      .Laligned_loop           # Already aligned

    # Misaligned: process 1-3 elements to reach alignment
    # Number of elements to process: (32 - rax) / 8
    shrq    $3, %rax                 # rax = bytes / 8 = elements to align
    subq    %rax, %rdi               # n -= elements_to_align
    jle     .Lscalar_tail            # n became <= 0, finish with scalar

.Lalign_loop:
    vmovsd  (%rdx), %xmm1            # Load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1      # xmm1 *= a (xmm0 has a in low 64 bits)
    vmovsd  %xmm1, (%rdx)            # Store back
    addq    $8, %rdx                 # x++
    decq    %rax
    jnz     .Lalign_loop

# Main vectorized loop: process 4 doubles per iteration (AVX 256-bit)
.Laligned_loop:
    cmpq    $4, %rdi
    jl      .Lscalar_tail            # Less than 4 elements left

    # Load 4 doubles (256 bits)
    vmovupd (%rdx), %ymm1
    # Multiply by broadcast scalar
    vmulpd  %ymm0, %ymm1, %ymm1
    # Store 4 doubles
    vmovupd %ymm1, (%rdx)

    addq    $32, %rdx                # x += 4 * 8
    subq    $4, %rdi                 # n -= 4
    jmp     .Laligned_loop

# Scalar tail: process remaining 0-3 elements
.Lscalar_tail:
    testq   %rdi, %rdi
    jle     .Lreturn

.Lscalar_loop:
    vmovsd  (%rdx), %xmm1            # Load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1      # Multiply by scalar
    vmovsd  %xmm1, (%rdx)            # Store back
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                       # Clean up AVX state for ABI
    ret

.size scal, .-scal
