    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r11
    movq    %rsp, %rbp

    movq    %rdi, %r15    # tsteps
    movq    %rsi, %r14    # n
    movq    %rdx, %r12    # A
    movq    %rcx, %r13    # B

    # rbx = n * 8 (stride in bytes)
    movq    %r14, %rbx
    imulq   $8, %rbx

    # r10 = n - 2 (last interior index)
    leaq    -2(%r14), %r10

    testq   %r15, %r15
    jle     .Lret

.Ltsteps:
    decq    %r15

    # Phase 1: A -> B
    movq    $1, %rcx      # i = 1
.Lp1_row:
    cmpq    %r10, %rcx    # i <= n-2
    jg      .Lphase2
    movq    $1, %rdx      # j = 1
.Lp1_col:
    cmpq    %r10, %rdx    # j <= n-2
    jg      .Lp1_next_row

    # Compute B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])

    # row pointers into A
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax), %r8      # r8 = &A[i][0]
    leaq    -%rbx(%r8), %r9        # r9 = &A[i-1][0]
    leaq    %rbx(%r8), %r10        # r10 = &A[i+1][0]

    movq    %rdx, %rax
    imulq   $8, %rax               # rax = j * 8

    vmovsd  (%r9, %rax), %xmm1     # A[i-1][j]
    vmovsd  (%r8, %rax), %xmm2     # A[i][j]
    vmovsd  (%r10, %rax), %xmm3    # A[i+1][j]

    leaq    -8(%rax), %r11
    vmovsd  (%r8, %r11), %xmm4     # A[i][j-1]
    leaq    8(%rax), %r11
    vmovsd  (%r8, %r11), %xmm5     # A[i][j+1]

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .LC0(%rip), %xmm1, %xmm1

    # Store into B[i][j]
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax), %rax
    movq    %rdx, %r11
    imulq   $8, %r11
    vmovsd  %xmm1, (%rax, %r11)

    addq    $1, %rdx
    jmp     .Lp1_col
.Lp1_next_row:
    addq    $1, %rcx
    jmp     .Lp1_row

.Lphase2:
    # Phase 2: B -> A
    movq    $1, %rcx      # i = 1
.Lp2_row:
    cmpq    %r10, %rcx    # i <= n-2
    jg      .Lcheck
    movq    $1, %rdx      # j = 1
.Lp2_col:
    cmpq    %r10, %rdx    # j <= n-2
    jg      .Lp2_next_row

    # Compute A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])

    # row pointers into B
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r13, %rax), %r8      # r8 = &B[i][0]
    leaq    -%rbx(%r8), %r9        # r9 = &B[i-1][0]
    leaq    %rbx(%r8), %r10        # r10 = &B[i+1][0]

    movq    %rdx, %rax
    imulq   $8, %rax               # rax = j * 8

    vmovsd  (%r9, %rax), %xmm1     # B[i-1][j]
    vmovsd  (%r8, %rax), %xmm2     # B[i][j]
    vmovsd  (%r10, %rax), %xmm3    # B[i+1][j]

    leaq    -8(%rax), %r11
    vmovsd  (%r8, %r11), %xmm4     # B[i][j-1]
    leaq    8(%rax), %r11
    vmovsd  (%r8, %r11), %xmm5     # B[i][j+1]

    vaddsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  .LC0(%rip), %xmm1, %xmm1

    # Store into A[i][j]
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%r12, %rax), %rax
    movq    %rdx, %r11
    imulq   $8, %r11
    vmovsd  %xmm1, (%rax, %r11)

    addq    $1, %rdx
    jmp     .Lp2_col
.Lp2_next_row:
    addq    $1, %rcx
    jmp     .Lp2_row

.Lcheck:
    testq   %r15, %r15
    jg      .Ltsteps

.Lret:
    vzeroupper
    popq    %r11
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .quad 0x3FC999999999999A    # 0.2 in double
    .section .text
    .size jacobi2d, .-jacobi2d
