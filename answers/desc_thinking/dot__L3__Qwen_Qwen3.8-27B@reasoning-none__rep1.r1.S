    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #   return in %xmm0 (low double of ymm0)

    # Check if n == 0 (though problem says n >= 1, be safe)
    test    %rdi, %rdi
    jz      .Lreturn_zero

    # Initialize accumulator to 0.0
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 0.0 (all 4 doubles)

    # Save values to callee-saved / temporary registers
    mov     %rsi, %r8      # r8 = x pointer
    mov     %rdx, %r9      # r9 = y pointer
    mov     %rdi, %r10     # r10 = n

    # Compute number of full groups of 4 and remainder
    # n_groups = n >> 2
    # n_rem = n & 3
    mov     %r10, %r11
    shr     $2, %r11       # r11 = n / 4
    and     $3, %r10       # r10 = n % 4

    # Process full groups of 4 using AVX
    test    %r11, %r11
    jz      .Lhandle_rem

.Lloop4:
    # Load 4 doubles from x (32 bytes)
    vmovupd (%r8), %ymm1
    # Load 4 doubles from y (32 bytes)
    vmovupd (%r9), %ymm2
    # Multiply element-wise: ymm1 = ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    # Accumulate: ymm0 += ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    add     $32, %r8
    add     $32, %r9
    dec     %r11
    jnz     .Lloop4

.Lhandle_rem:
    # Handle remaining 0-3 elements scalarly
    test    %r10, %r10
    jz      .Ldone

.Lscalar_loop:
    # Load one double from x
    vmovsd  (%r8), %xmm1
    # Load one double from y
    vmovsd  (%r9), %xmm2
    # Multiply
    vmulsd  %xmm2, %xmm1, %xmm1
    # Accumulate (only low double of xmm0)
    addsd   %xmm1, %xmm0, %xmm0

    # Advance pointers by 8 bytes
    add     $8, %r8
    add     $8, %r9
    dec     %r10
    jnz     .Lscalar_loop

.Ldone:
    # ymm0 contains the accumulated sum in its low double
    # The result is in %xmm0 (low 64 bits of ymm0)
    vzeroupper
    ret

.Lreturn_zero:
    vzeroupper
    ret

    .size   dot, .-dot
