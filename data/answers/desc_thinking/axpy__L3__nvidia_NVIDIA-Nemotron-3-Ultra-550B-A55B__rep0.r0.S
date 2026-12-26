.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in xmm0) to all lanes of ymm0
    vbroadcastsd ymm0, xmm0

    # Vectorized loop: process 4 doubles (32 bytes) per iteration
    mov     rax, rdi            # rax = n
    shr     rax, 2              # rax = n / 4
    test    rax, rax
    jz      .Lscalar            # Jump to scalar cleanup if n < 4

.Lvector:
    vmovupd ymm1, (%rsi)        # Load 4 elements from x
    vmovupd ymm2, (%rdx)        # Load 4 elements from y
    vmulpd  ymm1, ymm1, ymm0    # ymm1 = x * a
    vaddpd  ymm2, ymm2, ymm1    # ymm2 = y + x*a
    vmovupd (%rdx), ymm2        # Store 4 elements to y
    addq    $32, %rsi           # Advance x pointer
    addq    $32, %rdx           # Advance y pointer
    decq    %rax                # Decrement vector counter
    jnz     .Lvector            # Loop if more vectors

.Lscalar:
    # Scalar cleanup for remaining 0-3 elements
    mov     rcx, rdi            # rcx = n
    and     rcx, 3              # rcx = n % 4
    test    rcx, rcx
    jz      .Lend               # Done if no remainder

.Lscalar_loop:
    vmovsd  xmm1, (%rsi)        # Load 1 element from x
    vmulsd  xmm1, xmm1, xmm0    # xmm1 = x * a (scalar)
    vaddsd  xmm1, xmm1, (%rdx)  # xmm1 = y + x*a
    vmovsd  (%rdx), xmm1        # Store 1 element to y
    addq    $8, %rsi            # Advance x pointer
    addq    $8, %rdx            # Advance y pointer
    decq    %rcx                # Decrement scalar counter
    jnz     .Lscalar_loop       # Loop if more scalars

.Lend:
    ret

.size axpy, .-axpy
