.section .rodata
.p2align 3
.Ljacobi2d_constant:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq   %r12

    # r8  = remaining time steps
    # r9  = row size in bytes
    # r12 = negated row size in bytes
    movq    %rdi, %r8
    movq    %rsi, %r9
    shlq    $3, %r9
    movq    %r9, %r12
    negq    %r12

    vbroadcastsd .Ljacobi2d_constant(%rip), %ymm3

.Ltime_loop:
    #
    # First half-step: B[i][j] = 0.2 * stencil(A, i, j)
    #
    leaq    -2(%rsi), %rdi              # number of interior rows
    leaq    8(%rdx,%r9), %r10           # &A[1][1]
    leaq    8(%rcx,%r9), %r11           # &B[1][1]

.Lab_row:
    movq    %rsi, %rax
    subq    $2, %rax                    # remaining interior columns

.Lab_vector_test:
    cmpq    $4, %rax
    jb      .Lab_scalar_test

    vmovupd (%r10), %ymm0               # center
    vmovupd -8(%r10), %ymm1             # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10), %ymm1              # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r10,%r12), %ymm1          # up
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r10,%r9), %ymm1           # down
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lab_vector_test

.Lab_scalar_test:
    testq   %rax, %rax
    jz      .Lab_next_row

.Lab_scalar_loop:
    vmovsd  (%r10), %xmm0
    vaddsd  -8(%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vaddsd  (%r10,%r12), %xmm0, %xmm0
    vaddsd  (%r10,%r9), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lab_scalar_loop

.Lab_next_row:
    # The pointers now address column n-1; advance to column 1
    # of the following row.
    addq    $16, %r10
    addq    $16, %r11
    decq    %rdi
    jnz     .Lab_row

    #
    # Second half-step: A[i][j] = 0.2 * stencil(B, i, j)
    #
    leaq    -2(%rsi), %rdi
    leaq    8(%rcx,%r9), %r10           # &B[1][1]
    leaq    8(%rdx,%r9), %r11           # &A[1][1]

.Lba_row:
    movq    %rsi, %rax
    subq    $2, %rax

.Lba_vector_test:
    cmpq    $4, %rax
    jb      .Lba_scalar_test

    vmovupd (%r10), %ymm0
    vmovupd -8(%r10), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r10), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r10,%r12), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%r10,%r9), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    jmp     .Lba_vector_test

.Lba_scalar_test:
    testq   %rax, %rax
    jz      .Lba_next_row

.Lba_scalar_loop:
    vmovsd  (%r10), %xmm0
    vaddsd  -8(%r10), %xmm0, %xmm0
    vaddsd  8(%r10), %xmm0, %xmm0
    vaddsd  (%r10,%r12), %xmm0, %xmm0
    vaddsd  (%r10,%r9), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lba_scalar_loop

.Lba_next_row:
    addq    $16, %r10
    addq    $16, %r11
    decq    %rdi
    jnz     .Lba_row

    decq    %r8
    jnz     .Ltime_loop

    vzeroupper
    popq    %r12
    ret

.size jacobi2d, .-jacobi2d
.section .note.GNU-stack,"",@progbits
