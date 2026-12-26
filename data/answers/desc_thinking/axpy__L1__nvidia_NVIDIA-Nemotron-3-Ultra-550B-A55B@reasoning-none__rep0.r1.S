.section .text
.align 16
.globl axpy
.type axpy, @function

axpy:
    # Registers (System V AMD64 ABI):
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    movq    %rdi, %r8             # r8 = n (remaining count)
    testq   %r8, %r8
    jle     .Lreturn

    vbroadcastsd    %xmm0, %ymm0  # ymm0 = [a, a, a, a]

    # Align y (rdx) to 32 bytes
    movq    %rdx, %rcx
    andq    $31, %rcx             # rcx = misalignment offset (0-31)
    jz      .Lvector_loop         # Already aligned

    # Calculate elements to process for alignment
    negq    %rcx
    addq    $32, %rcx
    shrq    $3, %rcx              # rcx = elements to align (1, 2, or 3)
    cmpq    %r8, %rcx
    cmova   %r8, %rcx             # rcx = min(rcx, r8)
    testq   %rcx, %rcx
    jz      .Lvector_loop

.Lscalar_align_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %r8
    subq    $1, %rcx
    jnz     .Lscalar_align_loop

.Lvector_loop:
    cmpq    $4, %r8
    jl      .Lscalar_cleanup

    # Process 4 doubles (32 bytes) per iteration
    # Use unaligned load for x (rsi may be unaligned), aligned store for y (rdx is aligned)
    vmovupd (%rsi), %ymm1         # Load 4 x elements
    vmulpd  %ymm0, %ymm1, %ymm1   # a * x
    vaddpd  (%rdx), %ymm1, %ymm1  # + y
    vmovapd %ymm1, (%rdx)         # Store y (aligned)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8
    jmp     .Lvector_loop

.Lscalar_cleanup:
    testq   %r8, %r8
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                    # Good practice before returning to legacy SSE code
    ret

.size axpy, .-axpy
