    .text
    .globl trmm
    .type trmm, @function

/*
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * Entry:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * During the row loop:
 *   rdi = number of rows left
 *   rcx = current row of B
 *   r8  = A row stride in bytes
 *   r9  = B row stride in bytes
 *   r10 = &A[i+1][i]
 *   r11 = &B[i+1][0]
 *   rsi = byte offset just past the 16-column vector portion
 *   r13 = byte offset just past the 4-column vector portion
 *   r12 = current byte offset within the row
 */
trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    vbroadcastsd %xmm0, %ymm15          # alpha in every lane

    leaq    0(,%rdi,8), %r8
    leaq    0(,%rsi,8), %r9
    leaq    (%rdx,%r8), %r10            # initially &A[1][0]
    leaq    (%rcx,%r9), %r11            # initially &B[1][0]

    movq    %rsi, %r13
    andq    $-4, %r13
    shlq    $3, %r13                    # 8 * (n rounded down to 4)

    movq    %rsi, %rax
    andq    $-16, %rax
    shlq    $3, %rax
    movq    %rax, %rsi                  # 8 * (n rounded down to 16)

.Lrow_loop:
    xorl    %r12d, %r12d

    /* Process 16 columns at a time, keeping four accumulators. */
.Lvec16_test:
    cmpq    %rsi, %r12
    jae     .Lvec4_test

    vmovupd   0(%rcx,%r12), %ymm0
    vmovupd  32(%rcx,%r12), %ymm1
    vmovupd  64(%rcx,%r12), %ymm2
    vmovupd  96(%rcx,%r12), %ymm3

    movq    %r10, %rax                  # current A element
    leaq    (%r11,%r12), %rdx           # current B[k] block
    leaq    -1(%rdi), %rbx              # m-i-1 terms
    testq   %rbx, %rbx
    jz      .Lvec16_scale

.Lvec16_k_loop:
    vbroadcastsd (%rax), %ymm14         # A[k][i]

    vmulpd   0(%rdx), %ymm14, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  32(%rdx), %ymm14, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  64(%rdx), %ymm14, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  96(%rdx), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    %r8, %rax                   # next row of A, same column
    addq    %r9, %rdx                   # next row of B
    decq    %rbx
    jnz     .Lvec16_k_loop

.Lvec16_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3

    vmovupd %ymm0,   0(%rcx,%r12)
    vmovupd %ymm1,  32(%rcx,%r12)
    vmovupd %ymm2,  64(%rcx,%r12)
    vmovupd %ymm3,  96(%rcx,%r12)

    addq    $128, %r12
    jmp     .Lvec16_test

    /* Process four columns at a time. */
.Lvec4_test:
    cmpq    %r13, %r12
    jae     .Lscalar_test

    vmovupd (%rcx,%r12), %ymm0

    movq    %r10, %rax
    leaq    (%r11,%r12), %rdx
    leaq    -1(%rdi), %rbx
    testq   %rbx, %rbx
    jz      .Lvec4_scale

.Lvec4_k_loop:
    vbroadcastsd (%rax), %ymm14
    vmulpd  (%rdx), %ymm14, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    %r8, %rax
    addq    %r9, %rdx
    decq    %rbx
    jnz     .Lvec4_k_loop

.Lvec4_scale:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r12)

    addq    $32, %r12
    jmp     .Lvec4_test

    /* Remaining zero to three columns. */
.Lscalar_test:
    cmpq    %r9, %r12
    jae     .Lnext_row

    vmovsd  (%rcx,%r12), %xmm0

    movq    %r10, %rax
    leaq    (%r11,%r12), %rdx
    leaq    -1(%rdi), %rbx
    testq   %rbx, %rbx
    jz      .Lscalar_scale

.Lscalar_k_loop:
    vmovsd  (%rax), %xmm1               # A[k][i]
    vmulsd  (%rdx), %xmm1, %xmm1        # A[k][i] * B[k][j]
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    %r8, %rax
    addq    %r9, %rdx
    decq    %rbx
    jnz     .Lscalar_k_loop

.Lscalar_scale:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r12)

    addq    $8, %r12
    jmp     .Lscalar_test

.Lnext_row:
    /* &A[i+2][i+1] = &A[i+1][i] + (m+1) elements. */
    leaq    8(%r10,%r8,1), %r10
    addq    %r9, %r11
    addq    %r9, %rcx
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
