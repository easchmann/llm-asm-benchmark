.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483
    .double 0.33333333333333331483
    .double 0.33333333333333331483
    .double 0.33333333333333331483

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Load broadcasted 1/3 constant into YMM0 (kept for entire function)
    vmovupd one_third(%rip), %ymm0

    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    # Precompute constants
    mov     %rsi, %r10            # R10 = n
    sub     $2, %r10              # R10 = n_minus_2 (number of interior points)

    mov     %r10, %r11
    and     $-4, %r11             # R11 = (n-2) & ~3 (multiple of 4)
    shl     $3, %r11              # R11 = vector_bytes_limit = ((n-2)&~3) * 8

    # Initialize source/destination pointers for first half-step: src=A, dst=B
    mov     %rdx, %r8             # R8 = src
    mov     %rcx, %r9             # R9 = dst

.outer_loop:
    # ============================================================
    # Half-step 1: compute dst from src (vector + scalar)
    # ============================================================
    xor     %rax, %rax            # RAX = byte offset (starts at 0)

.vector_loop:
    # Load three consecutive vectors: vA = src[offset], vB = src[offset+8], vC = src[offset+16]
    vmovupd (%r8, %rax), %ymm1
    vmovupd 8(%r8, %rax), %ymm2
    vmovupd 16(%r8, %rax), %ymm3

    # vA += vB; vA += vC
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    # vA *= 1/3
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to dst[offset+8] (interior points)
    vmovupd %ymm1, 8(%r9, %rax)

    add     $32, %rax             # Advance by 4 elements (32 bytes)
    cmp     %r11, %rax
    jne     .vector_loop

    # ------------------------------------------------------------
    # Scalar remainder loop
    # RAX now holds vector_bytes_limit; convert to element index
    # ------------------------------------------------------------
    shr     $3, %rax              # RAX = elements processed by vector loop = (n-2) & ~3
    mov     %r10, %r11
    sub     %rax, %r11            # R11 = remainder count = (n-2) - ((n-2)&~3)
    jz      .half_step_done       # No remainder

.scalar_loop:
    # Load three consecutive doubles: src[j], src[j+1], src[j+2]
    vmovsd  (%r8, %rax, 8), %xmm1
    vmovsd  8(%r8, %rax, 8), %xmm2
    vmovsd  16(%r8, %rax, 8), %xmm3

    # Sum them
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    # Multiply by 1/3 (low 64 bits of YMM0)
    vmulsd  %xmm0, %xmm1, %xmm1

    # Store to dst[j+1]
    vmovsd  %xmm1, 8(%r9, %rax, 8)

    inc     %rax
    dec     %r11
    jnz     .scalar_loop

.half_step_done:
    # ============================================================
    # Swap source and destination pointers for second half-step
    # ============================================================
    mov     %r8, %rax
    mov     %r9, %r8
    mov     %rax, %r9

    # ============================================================
    # Half-step 2: compute dst from src (vector + scalar)
    # ============================================================
    xor     %rax, %rax            # RAX = byte offset

.vector_loop2:
    vmovupd (%r8, %rax), %ymm1
    vmovupd 8(%r8, %rax), %ymm2
    vmovupd 16(%r8, %rax), %ymm3

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, 8(%r9, %rax)

    add     $32, %rax
    cmp     %r11, %rax            # R11 still holds vector_bytes_limit
    jne     .vector_loop2

    shr     $3, %rax              # Convert to element index
    mov     %r10, %r11
    sub     %rax, %r11            # Remainder count
    jz      .half_step_done2

.scalar_loop2:
    vmovsd  (%r8, %rax, 8), %xmm1
    vmovsd  8(%r8, %rax, 8), %xmm2
    vmovsd  16(%r8, %rax, 8), %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, 8(%r9, %rax, 8)

    inc     %rax
    dec     %r11
    jnz     .scalar_loop2

.half_step_done2:
    # ============================================================
    # Outer loop decrement
    # ============================================================
    dec     %rdi                  # tsteps--
    jnz     .outer_loop

    ret

.size jacobi1d, .-jacobi1d
