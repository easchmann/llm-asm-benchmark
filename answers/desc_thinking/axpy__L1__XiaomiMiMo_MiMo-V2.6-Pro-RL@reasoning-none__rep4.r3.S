    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Preserve callee-saved registers
    pushq   %rbx
    pushq   %r12

    # Arguments (System V AMD64):
    #   rdi: long n
    #   xmm0: double a
    #   rsi: const double *x
    #   rdx: double *y

    # Broadcast 'a' to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Save n counter
    movq    %rdi, %rcx

    # Check if n >= 8 for vector loop
    cmpq    $8, %rcx
    jb      .L_scalar_loop

.L_vector_loop:
    vmovupd (%rsi), %ymm2          # Load x[i..i+7]
    vmulpd  %ymm1, %ymm2, %ymm2    # ymm2 = a * x[i..i+7]
    vaddpd  (%rdx), %ymm2, %ymm2   # ymm2 = a * x + y
    vmovupd %ymm2, (%rdx)          # Store to y[i..i+7]

    addq    $-8, %rcx
    addq    $64, %rsi
    addq    $64, %rdx

    cmpq    $8, %rcx
    jae     .L_vector_loop

    # Check if any elements left
    testq   %rcx, %rcx
    jz      .L_done

.L_scalar_loop:
    vmovsd  (%rsi), %xmm2          # Load x[i]
    vmulsd  %xmm0, %xmm2, %xmm2    # xmm2 = a * x[i]
    vaddsd  (%rdx), %xmm2, %xmm2   # xmm2 += y[i]
    vmovsd  %xmm2, (%rdx)          # Store y[i]

    addq    $-1, %rcx
    addq    $8, %rsi
    addq    $8, %rdx

    testq   %rcx, %rcx
    jnz     .L_scalar_loop

.L_done:
    vzeroupper
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

    .size axpy, .-axpy
