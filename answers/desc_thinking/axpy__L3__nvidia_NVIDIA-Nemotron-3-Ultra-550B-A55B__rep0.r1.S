.section .text
.globl axpy
.type axpy, @function
axpy:
    # Arguments per System V AMD64 ABI:
    # %rdi = n (long)
    # %xmm0 = a (double)
    # %rsi = x (const double*)
    # %rdx = y (double*)

    # Broadcast scalar 'a' (in %xmm0) to all 4 lanes of %ymm0
    vbroadcastsd %xmm0, %ymm0

    # Vectorized loop: process 4 doubles (32 bytes) per iteration
    movq %rdi, %rax            # %rax = n
    shrq $2, %rax              # %rax = n / 4 (vector count)
    testq %rax, %rax
    jz .Lscalar                # Jump to scalar cleanup if n < 4

.Lvector:
    vmovupd (%rsi), %ymm1      # Load 4 elements from x (unaligned)
    vmovupd (%rdx), %ymm2      # Load 4 elements from y (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1 # %ymm1 = x * a
    vaddpd %ymm1, %ymm2, %ymm2 # %ymm2 = y + x*a
    vmovupd %ymm2, (%rdx)      # Store 4 elements to y (unaligned)
    addq $32, %rsi             # Advance x pointer by 32 bytes
    addq $32, %rdx             # Advance y pointer by 32 bytes
    decq %rax                  # Decrement vector counter
    jnz .Lvector               # Loop if more vectors

.Lscalar:
    # Scalar cleanup for remaining 0-3 elements
    movq %rdi, %rcx            # %rcx = n
    andq $3, %rcx              # %rcx = n % 4 (remainder)
    testq %rcx, %rcx
    jz .Lend                   # Done if no remainder

.Lscalar_loop:
    vmovsd (%rsi), %xmm1       # Load 1 element from x (zeros upper bits of %xmm1)
    vmulsd %xmm0, %xmm1, %xmm1 # %xmm1 = x * a (scalar double)
    vaddsd (%rdx), %xmm1, %xmm1 # %xmm1 = y + x*a
    vmovsd %xmm1, (%rdx)       # Store 1 element to y
    addq $8, %rsi              # Advance x pointer by 8 bytes
    addq $8, %rdx              # Advance y pointer by 8 bytes
    decq %rcx                  # Decrement scalar counter
    jnz .Lscalar_loop          # Loop if more scalars

.Lend:
    ret

.size axpy, .-axpy
