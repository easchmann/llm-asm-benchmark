    .section .rodata
    .p2align 3
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # R10 = 8*(n-1), the exclusive end offset for scalar processing.
    leaq    -8(,%rsi,8), %r10

    # R11 = 8 + 32*floor((n-2)/4), the offset after all vector groups.
    movq    %rsi, %rax
    subq    $2, %rax
    shrq    $2, %rax
    shlq    $5, %rax
    leaq    8(%rax), %r11

    vbroadcastsd .LC3(%rip), %ymm3

.Ltime_step:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movl    $8, %r9d
    cmpq    %r11, %r9
    je      .Lfirst_scalar_test

.Lfirst_vector:
    vmovupd -8(%rdx,%r9), %ymm0
    vmovupd  (%rdx,%r9), %ymm1
    vmovupd  8(%rdx,%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9)
    addq    $32, %r9
    cmpq    %r11, %r9
    jb      .Lfirst_vector

.Lfirst_scalar_test:
    cmpq    %r10, %r9
    jae     .Lsecond_start

.Lfirst_scalar:
    vmovsd  -8(%rdx,%r9), %xmm0
    vaddsd   (%rdx,%r9), %xmm0, %xmm0
    vaddsd   8(%rdx,%r9), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9)
    addq    $8, %r9
    cmpq    %r10, %r9
    jb      .Lfirst_scalar

.Lsecond_start:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movl    $8, %r9d
    cmpq    %r11, %r9
    je      .Lsecond_scalar_test

.Lsecond_vector:
    vmovupd -8(%rcx,%r9), %ymm0
    vmovupd  (%rcx,%r9), %ymm1
    vmovupd  8(%rcx,%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r9)
    addq    $32, %r9
    cmpq    %r11, %r9
    jb      .Lsecond_vector

.Lsecond_scalar_test:
    cmpq    %r10, %r9
    jae     .Ltime_step_done

.Lsecond_scalar:
    vmovsd  -8(%rcx,%r9), %xmm0
    vaddsd   (%rcx,%r9), %xmm0, %xmm0
    vaddsd   8(%rcx,%r9), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r9)
    addq    $8, %r9
    cmpq    %r10, %r9
    jb      .Lsecond_scalar

.Ltime_step_done:
    decq    %rdi
    jnz     .Ltime_step

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
