.section .text
.globl mvt
.type mvt, @function
mvt:
    .cfi_startproc
    /* System V AMD64 ABI:
     * rdi = n (long)
     * rsi = x1 (double*)
     * rdx = x2 (double*)
     * rcx = y_1 (const double*)
     * r8  = y_2 (const double*)
     * r9  = A  (const double*)
     */

    /* Save callee-saved registers we will use */
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    /* Move arguments to callee-saved registers for preservation across loops */
    movq    %rdi, %r13        /* r13 = n */
    movq    %rsi, %r14        /* r14 = x1 */
    movq    %rdx, %r15        /* r15 = x2 */
    movq    %rcx, %rbx        /* rbx = y_1 */
    movq    %r8,  %rbp        /* rbp = y_2 */
    movq    %r9,  %r12        /* r12 = A */

    testq   %r13, %r13
    jle     .Ldone            /* n >= 1 per spec, but safety check */

    /* Precompute stride = n * 8 (bytes per row) */
    movq    %r13, %rdi
    shlq    $3, %rdi          /* rdi = stride */

    /* --- Part 1: x1 = x1 + A * y_1 (row-major access) --- */
    xorl    %eax, %eax        /* i = 0 */
.Louter1:
    vxorpd  %ymm0, %ymm0, %ymm0   /* acc = 0.0 (ymm0) */
    leaq    (%r12,%rax,8), %rsi   /* rsi = &A[i*n] (row i start) */
    xorl    %edx, %edx        /* j = 0 */

    /* Vectorized inner loop (4 doubles per iteration) */
    movq    %r13, %rcx        /* rcx = n */
    shrq    $2, %rcx          /* rcx = n/4 */
    testq   %rcx, %rcx
    je      .Lscalar1

.Lvec1:
    vmovupd (%rsi,%rdx,8), %ymm1      /* load 4 A[i][j..j+3] */
    vmovupd (%rbx,%rdx,8), %ymm2      /* load 4 y_1[j..j+3] */
    vfmadd231pd %ymm2, %ymm1, %ymm0   /* acc += A * y_1 */
    addq    $4, %rdx
    decq    %rcx
    jne     .Lvec1

.Lscalar1:
    /* Remainder loop for n % 4 */
    movq    %r13, %rcx
    andq    $3, %rcx          /* rcx = n % 4 */
    testq   %rcx, %rcx
    je      .Lstore1

.Lscalar_loop1:
    vmovsd  (%rsi,%rdx,8), %xmm1      /* A[i][j] */
    vmovsd  (%rbx,%rdx,8), %xmm2      /* y_1[j] */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       /* acc[0] += ... */
    incq    %rdx
    decq    %rcx
    jne     .Lscalar_loop1

.Lstore1:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* horizontal add */
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0 /* + x1[i] */
    vmovsd  %xmm0, (%r14,%rax,8)      /* store x1[i] */

    incq    %rax
    cmpq    %r13, %rax
    jne     .Louter1

    /* --- Part 2: x2 = x2 + A^T * y_2 (column access) --- */
    /* rdi = stride (n*8), r12 = A, rbp = y_2, r15 = x2, r13 = n */
    xorl    %eax, %eax        /* j = 0 */
.Louter2:
    vxorpd  %xmm0, %xmm0, %xmm0   /* acc scalar */
    leaq    (%r12,%rax,8), %rsi   /* rsi = &A[j] (start of column j) */
    xorq    %rdx, %rdx            /* rdx = byte offset for i (i*8) */

    movq    %r13, %rcx            /* n */
    /* Unroll 4x */
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lrem2

.Lloop2_4:
    /* i */
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* i+1 */
    vmovsd  (%rsi,%rdi,1), %xmm1
    vmovsd  8(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* i+2 */
    leaq    (%rsi,%rdi,2), %r10   /* r10 = rsi + 2*stride */
    vmovsd  (%r10), %xmm1
    vmovsd  16(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* i+3 */
    leaq    (%rsi,%rdi,4), %r10   /* r10 = rsi + 4*stride? No, 3*stride. Use rdi*3 not allowed. */
    /* Use add: rsi + stride + stride + stride. Better: compute base for next iter. */
    /* Address for i+3 = rsi + 3*stride. */
    leaq    (%rsi,%rdi,2), %r10   /* r10 = rsi + 2*stride */
    addq    %rdi, %r10            /* r10 = rsi + 3*stride */
    vmovsd  (%r10), %xmm1
    vmovsd  24(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Advance pointers for next unrolled block (i += 4) */
    addq    $4, %rdx              /* rdx += 4*8 = 32 (byte offset for y_2) */
    leaq    (%rsi,%rdi,4), %rsi   /* rsi += 4*stride */
    decq    %rcx
    jne     .Lloop2_4

.Lrem2:
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Lstore2

.Lloop2_1:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %rdi, %rsi            /* rsi += stride */
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop2_1

.Lstore2:
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jne     .Louter2

.Ldone:
    /* Restore registers */
    popq    %r15
    .cfi_def_cfa_offset 48
    popq    %r14
    .cfi_def_cfa_offset 40
    popq    %r13
    .cfi_def_cfa_offset 32
    popq    %r12
    .cfi_def_cfa_offset 24
    popq    %rbp
    .cfi_def_cfa_offset 16
    popq    %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size mvt, .-mvt
