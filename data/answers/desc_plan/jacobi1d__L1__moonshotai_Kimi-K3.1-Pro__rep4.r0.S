    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # R9 = 1 + 4 * floor((n - 2) / 4), the scalar-tail start index.
    leaq    -2(%rsi), %rax
    shrq    $2, %rax
    leaq    1(,%rax,4), %r9

    # R10 = n - 1, the exclusive limit for interior-element loops.
    leaq    -1(%rsi), %r10

    # YMM3/XMM3 contain the divisor 3.0.
    vbroadcastsd .LC3(%rip), %ymm3

.Ltime_step:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movq    $1, %r8

.Lab_vector:
    cmpq    %r9, %r8
    jge     .Lab_scalar

    vmovupd -8(%rdx,%r8,8), %ymm0
    vmovupd  (%rdx,%r8,8), %ymm1
    vmovupd  8(%rdx,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lab_vector

.Lab_scalar:
    cmpq    %r10, %r8
    jge     .Lba_start

    vmovsd  -8(%rdx,%r8,8), %xmm0
    vmovsd   (%rdx,%r8,8), %xmm1
    vmovsd   8(%rdx,%r8,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lab_scalar

    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
.Lba_start:
    movq    $1, %r8

.Lba_vector:
    cmpq    %r9, %r8
    jge     .Lba_scalar

    vmovupd -8(%rcx,%r8,8), %ymm0
    vmovupd  (%rcx,%r8,8), %ymm1
    vmovupd  8(%rcx,%r8,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    jmp     .Lba_vector

.Lba_scalar:
    cmpq    %r10, %r8
    jge     .Ltime_step_done

    vmovsd  -8(%rcx,%r8,8), %xmm0
    vmovsd   (%rcx,%r8,8), %xmm1
    vmovsd   8(%rcx,%r8,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    jmp     .Lba_scalar

.Ltime_step_done:
    decq    %rdi
    jne     .Ltime_step

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
