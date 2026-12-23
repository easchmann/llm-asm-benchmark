    .section .rodata
    .p2align 3
.LC3:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # r10 = 8*(n-1), the exclusive limit for all interior elements.
    movq    %rsi, %r10
    shlq    $3, %r10
    subq    $8, %r10

    # r9 = 8*((n-2 & ~3) + 1), the exclusive vector limit.
    movq    %rsi, %rax
    subq    $2, %rax
    andq    $-4, %rax
    leaq    8(,%rax,8), %r9

    vbroadcastsd .LC3(%rip), %ymm3

.Ltime_loop:
    # First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movl    $8, %r8d

.Lab_vector_check:
    cmpq    %r9, %r8
    jae     .Lab_scalar_check

    vmovupd -8(%rdx,%r8), %ymm0
    vmovupd (%rdx,%r8), %ymm1
    vmovupd 8(%rdx,%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8)

    addq    $32, %r8
    jmp     .Lab_vector_check

.Lab_scalar_check:
    cmpq    %r10, %r8
    jae     .Lba_reset

    vmovsd  -8(%rdx,%r8), %xmm0
    vmovsd  (%rdx,%r8), %xmm1
    vmovsd  8(%rdx,%r8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8)

    addq    $8, %r8
    jmp     .Lab_scalar_check

.Lba_reset:
    # Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movl    $8, %r8d

.Lba_vector_check:
    cmpq    %r9, %r8
    jae     .Lba_scalar_check

    vmovupd -8(%rcx,%r8), %ymm0
    vmovupd (%rcx,%r8), %ymm1
    vmovupd 8(%rcx,%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8)

    addq    $32, %r8
    jmp     .Lba_vector_check

.Lba_scalar_check:
    cmpq    %r10, %r8
    jae     .Lsweep_done

    vmovsd  -8(%rcx,%r8), %xmm0
    vmovsd  (%rcx,%r8), %xmm1
    vmovsd  8(%rcx,%r8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8)

    addq    $8, %r8
    jmp     .Lba_scalar_check

.Lsweep_done:
    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
