    .text
    .globl axpy
    .type axpy, @function
    .size axpy, . - axpy

axpy:
    # System V ABI:
    #   rdi  = n
    #   xmm0 = a
    #   rsi  = x (const double *)
    #   rdx  = y (double *)
    #
    # Clobbers: rcx, r8, r9, xmm2, ymm1, ymm2

    # Broadcast a (in xmm0) to all 4 lanes of ymm1
    vpermilpd $0, %xmm0, %xmm2      # xmm2 = [a, a]
    vinsertf128 $1, %xmm2, %ymm1    # ymm1 = [a, a, a, a]

    cmpq    $4, %rdi
    jl      .Lsmall

    # --- AVX main loop: 4 doubles per iteration ---
    movq    %rsi, %r8
    movq    %rdx, %r9
    movq    %rdi, %rcx
    shrq    $2, %rcx               # rcx = n >> 2

.Lavx_loop:
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r9), %ymm2, %ymm2
    vmovupd %ymm2, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %rcx
    jnz     .Lavx_loop

    # --- Scalar remainder (0-3 elements) ---
    movq    %rdi, %rcx
    andq    $3, %rcx               # rcx = n & 3

.Lrem:
    jz      .Lend
    vmulsd  (%r8), %xmm0, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jmp     .Lrem

.Lend:
    vzeroupper
    ret

    # --- Small-n path (n < 4) ---
.Lsmall:
    movq    %rdi, %rcx
    movq    %rsi, %r8
    movq    %rdx, %r9

.Lsmall_loop:
    jz      .Lend
    vmulsd  (%r8), %xmm0, %xmm2
    vaddsd  (%r9), %xmm2, %xmm2
    vmovsd  %xmm2, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jmp     .Lsmall_loop

    .section .note.GNU-stack,"",@progbits
