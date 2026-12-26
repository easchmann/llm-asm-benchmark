/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3D heat equation update.
 * tsteps iterations; each iteration:
 *   Phase 1: B[i][j][k] = A[i][j][k] + 0.125 * (discrete Laplacian of A at (i,j,k))
 *   Phase 2: A[i][j][k] = B[i][j][k] + 0.125 * (discrete Laplacian of B at (i,j,k))
 * for 1 <= i,j,k <= n-2.
 *
 * Memory layout: (i*n + j)*n + k, last index fastest.
 *
 * x86-64 Linux, System V ABI, GNU AT&T syntax.
 */

    .globl heat3d
    .type  heat3d, @function

    /* Scalar constants */
    .p2align 4
    .local c_0125
c_0125:
    .quad 0x3FC0000000000000   /* 0.125 */

    .p2align 4
    .local c_neg175
c_neg175:
    .quad 0xC006000000000000   /* -1.75 */

heat3d:
    push   %rbp
    mov    %rsp, %rbp
    push   %r15
    push   %r14
    push   %r13
    push   %r12
    push   %r11
    push   %r10
    push   %r8
    push   %rbx
    push   %rax

    /* Save parameters */
    mov    %rdi, %r15         /* r15 = tsteps */
    mov    %rsi, %r12         /* r12 = n */
    mov    %rdx, %r13         /* r13 = A */
    mov    %rcx, %r14         /* r14 = B */

    /* Compute strides in bytes */
    /* r8 = n * 8 (j stride in bytes) */
    mov    %r12, %rax
    imul   $8, %rax
    mov    %rax, %r8

    /* r10 = n * n * 8 (i stride in bytes) */
    mov    %r12, %rax
    imul   %r12, %rax
    imul   $8, %rax
    mov    %rax, %r10

    /* r11 = n - 2 */
    mov    %r12, %r11
    sub    $2, %r11

    /* Load scalar constants */
    vmovsd c_0125(%rip), %xmm0      /* xmm0 = 0.125 */
    vmovsd c_neg175(%rip), %xmm1    /* xmm1 = -1.75 */

    /* tsteps loop */
.Ltsteps:
    test   %r15, %r15
    je     .Ldone

    /* ---- Phase 1: src = A, dst = B ---- */
    mov    %r13, %rdx              /* rdx = src base = A */
    mov    %r14, %rcx              /* rcx = dst base = B */

    mov    $1, %rax                /* i = 1 */
.Li_loop1:
    /* rax = i, from 1 to n-2 */
    /* Compute off_i = i * n*n*8 */
    mov    %rax, %r11
    imul   %r10, %r11              /* r11 = off_i */

    mov    $1, %rbx                /* j = 1 */
.Lj_loop1:
    /* rbx = j, from 1 to n-2 */
    /* Compute off_j = j * n*8 */
    mov    %rbx, %r10
    imul   %r8, %r10               /* r10 = off_j */

    /* src row base = rdx + off_i + off_j */
    lea    (%rdx,%r11), %rsi       /* rsi = rdx + off_i */
    add    %r10, %rsi              /* rsi = src base for (i,j,0) */

    /* dst row base = rcx + off_i + off_j */
    lea    (%rcx,%r11), %rdi       /* rdi = rcx + off_i */
    add    %r10, %rdi              /* rdi = dst base for (i,j,0) */

    /* k loop: k from 1 to n-2 */
    mov    $1, %rax                /* rax = k */
.Lk_loop1:
    /* rax = k */
    /* src address for (i,j,k) = rsi + k*8 */
    lea    (%rsi,%rax,8), %rdx     /* rdx = &src[i][j][k] */

    /* Load 7 doubles */
    vmovsd (%rdx), %xmm2            /* center = src[i][j][k] */
    vmovsd 8(%rdx), %xmm7           /* src[i][j][k+1] */
    vmovsd -8(%rdx), %xmm8          /* src[i][j][k-1] */

    /* Load src[i+1][j][k] and src[i-1][j][k] */
    lea    (%r10)(%rdx), %r9        /* r9 = src[i][j][k] + n*8 = src[i+1][j][k] */
    lea    -(%r10)(%rdx), %r9       /* r9 = src[i-1][j][k] */

    vmovsd (%r9), %xmm3             /* src[i+1][j][k] */
    
    /* Now reload r9 for i-1 */
    lea    -(%r10)(%rdx), %r9       /* r9 = src[i-1][j][k] */
    vmovsd (%r9), %xmm4             /* src[i-1][j][k] */

    /* Load src[i][j+1][k] and src[i][j-1][k] */
    lea    (%r8)(%rdx), %r9         /* r9 = src[i][j+1][k] */
    vmovsd (%r9), %xmm5             /* src[i][j+1][k] */

    lea    -(%r8)(%rdx), %r9        /* r9 = src[i][j-1][k] */
    vmovsd (%r9), %xmm6             /* src[i][j-1][k] */

    /* sum = xmm3 + xmm4 + xmm5 + xmm6 + xmm7 + xmm8 */
    vaddsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm5, %xmm6, %xmm10
    vaddsd %xmm7, %xmm8, %xmm11
    vaddsd %xmm9, %xmm10, %xmm9
    vaddsd %xmm9, %xmm11, %xmm9     /* xmm9 = sum of 6 neighbors */

    /* result = 0.125 * xmm9 + (-1.75) * xmm2 */
    vmulsd %xmm0, %xmm9, %xmm9      /* xmm9 = 0.125 * sum */
    vmulsd %xmm1, %xmm2, %xmm2      /* xmm2 = -1.75 * center */
    vaddsd %xmm2, %xmm9, %xmm2      /* xmm2 = result */

    /* Store to dst[i][j][k] = rdi + k*8 */
    lea    (%rdi,%rax,8), %rdx
    vmovsd %xmm2, (%rdx)

    inc    %rax
    cmp    %r11, %rax               /* compare k with n-2 */
    jle    .Lk_loop1

    /* End of k loop for phase 1 */
    /* Increment j */
    inc    %rbx
    cmp    %r11, %rbx
    jle    .Lj_loop1

    /* Increment i */
    inc    %rax
    cmp    %r11, %rax
    jle    .Li_loop1

    /* ---- Phase 2: src = B, dst = A ---- */
    mov    %r14, %rdx              /* rdx = src base = B */
    mov    %r13, %rcx              /* rcx = dst base = A */

    mov    $1, %rax                /* i = 1 */
.Li_loop2:
    /* rax = i, from 1 to n-2 */
    /* Compute off_i = i * n*n*8 */
    mov    %rax, %r11
    imul   %r10, %r11              /* r11 = off_i */

    mov    $1, %rbx                /* j = 1 */
.Lj_loop2:
    /* rbx = j, from 1 to n-2 */
    /* Compute off_j = j * n*8 */
    mov    %rbx, %r10
    imul   %r8, %r10               /* r10 = off_j */

    /* src row base = rdx + off_i + off_j */
    lea    (%rdx,%r11), %rsi       /* rsi = rdx + off_i */
    add    %r10, %rsi              /* rsi = src base for (i,j,0) */

    /* dst row base = rcx + off_i + off_j */
    lea    (%rcx,%r11), %rdi       /* rdi = rcx + off_i */
    add    %r10, %rdi              /* rdi = dst base for (i,j,0) */

    /* k loop: k from 1 to n-2 */
    mov    $1, %rax                /* rax = k */
.Lk_loop2:
    /* rax = k */
    /* src address for (i,j,k) = rsi + k*8 */
    lea    (%rsi,%rax,8), %rdx     /* rdx = &src[i][j][k] */

    /* Load 7 doubles */
    vmovsd (%rdx), %xmm2            /* center = src[i][j][k] */
    vmovsd 8(%rdx), %xmm7           /* src[i][j][k+1] */
    vmovsd -8(%rdx), %xmm8          /* src[i][j][k-1] */

    /* Load src[i+1][j][k] and src[i-1][j][k] */
    lea    (%r10)(%rdx), %r9        /* r9 = src[i][j][k] + n*8 = src[i+1][j][k] */
    lea    -(%r10)(%rdx), %r9       /* r9 = src[i-1][j][k] */

    vmovsd (%r9), %xmm3             /* src[i+1][j][k] */
    
    /* Now reload r9 for i-1 */
    lea    -(%r10)(%rdx), %r9       /* r9 = src[i-1][j][k] */
    vmovsd (%r9), %xmm4             /* src[i-1][j][k] */

    /* Load src[i][j+1][k] and src[i][j-1][k] */
    lea    (%r8)(%rdx), %r9         /* r9 = src[i][j+1][k] */
    vmovsd (%r9), %xmm5             /* src[i][j+1][k] */

    lea    -(%r8)(%rdx), %r9        /* r9 = src[i][j-1][k] */
    vmovsd (%r9), %xmm6             /* src[i][j-1][k] */

    /* sum = xmm3 + xmm4 + xmm5 + xmm6 + xmm7 + xmm8 */
    vaddsd %xmm3, %xmm4, %xmm9
    vaddsd %xmm5, %xmm6, %xmm10
    vaddsd %xmm7, %xmm8, %xmm11
    vaddsd %xmm9, %xmm10, %xmm9
    vaddsd %xmm9, %xmm11, %xmm9     /* xmm9 = sum of 6 neighbors */

    /* result = 0.125 * xmm9 + (-1.75) * xmm2 */
    vmulsd %xmm0, %xmm9, %xmm9      /* xmm9 = 0.125 * sum */
    vmulsd %xmm1, %xmm2, %xmm2      /* xmm2 = -1.75 * center */
    vaddsd %xmm2, %xmm9, %xmm2      /* xmm2 = result */

    /* Store to dst[i][j][k] = rdi + k*8 */
    lea    (%rdi,%rax,8), %rdx
    vmovsd %xmm2, (%rdx)

    inc    %rax
    cmp    %r11, %rax               /* compare k with n-2 */
    jle    .Lk_loop2

    /* End of k loop for phase 2 */
    /* Increment j */
    inc    %rbx
    cmp    %r11, %rbx
    jle    .Lj_loop2

    /* Increment i */
    inc    %rax
    cmp    %r11, %rax
    jle    .Li_loop2

    /* Decrement tsteps */
    dec    %r15
    jmp    .Ltsteps

.Ldone:
    pop    %rax
    pop    %rbx
    pop    %r8
    pop    %r10
    pop    %r11
    pop    %r12
    pop    %r13
    pop    %r14
    pop    %r15
    pop    %rbp
    ret

    .size heat3d, .-heat3d
