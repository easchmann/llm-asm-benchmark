.text
.globl axpy
.type axpy, @function
axpy:
    # %rdi = n, %rsi = x, %rdx = y, %xmm0 = a

    # Broadcast a to all 4 lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute n & -4 (round down to multiple of 4)
    mov %rdi, %rax
    and $-4, %rax

    # Initialize element index to 0
    xor %rcx, %rcx

    # Vector loop: process 4 doubles per iteration
    test %rax, %rax
    jz .Lscalar

.Lvector:
    # Load x[i..i+3] (unaligned)
    vmovupd (%rsi, %rcx, 8), %ymm1

    # Multiply by a
    vmulpd %ymm0, %ymm1, %ymm1

    # Add y[i..i+3]
    vaddpd (%rdx, %rcx, 8), %ymm1, %ymm1

    # Store result to y[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)

    # Advance index by 4
    add $4, %rcx
    cmp %rax, %rcx
    jl .Lvector

# Scalar loop for remaining 0..3 elements
.Lscalar:
    cmp %rdi, %rcx
    jge .Ldone

.Lscalar_loop:
    # Load x[i]
    vmovsd (%rsi, %rcx, 8), %xmm1

    # Multiply by a (low lane of %xmm0)
    vmulsd %xmm0, %xmm1, %xmm1

    # Add y[i]
    vaddsd (%rdx, %rcx, 8), %xmm1, %xmm1

    # Store result to y[i]
    vmovsd %xmm1, (%rdx, %rcx, 8)

    inc %rcx
    cmp %rdi, %rcx
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
