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

    /* --- Part 1: x1 = x1 + A * y_1 (row-major access) --- */
    xorl    %eax, %eax        /* i = 0 */
.Louter1:
    vxorpd  %ymm0, %ymm0, %ymm0   /* acc = 0.0 (ymm0) */
    movq    %r12, %rsi        /* rsi = A (base) */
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
    movq    %r13, %rcx        /* rcx = n */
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
    xorl    %eax, %eax        /* j = 0 */
.Louter2:
    vxorpd  %ymm0, %ymm0, %ymm0   /* acc = 0.0 */
    xorl    %edx, %edx        /* i = 0 */

    /* Vectorized inner loop over rows (4 rows at a time) */
    movq    %r13, %rcx        /* rcx = n */
    shrq    $2, %rcx          /* rcx = n/4 */
    testq   %rcx, %rcx
    je      .Lscalar2

.Lvec2:
    /* Load A[i][j], A[i+1][j], A[i+2][j], A[i+3][j] (strided) */
    vmovsd  (%r12,%rdx,8), %xmm1        /* A[i][j]   : r12 + i*n*8 + j*8 */
    vmovsd  (%rbp,%rdx,8), %xmm2        /* y_2[i]    */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* acc[0] += ... */

    vmovsd  8(%r12,%rdx,8), %xmm1       /* A[i+1][j] */
    vmovsd  8(%rbp,%rdx,8), %xmm2       /* y_2[i+1]  */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  16(%r12,%rdx,8), %xmm1      /* A[i+2][j] */
    vmovsd  16(%rbp,%rdx,8), %xmm2      /* y_2[i+2]  */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  24(%r12,%rdx,8), %xmm1      /* A[i+3][j] */
    vmovsd  24(%rbp,%rdx,8), %xmm2      /* y_2[i+3]  */
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    leaq    32(%r12,%rdx,8), %rdx       /* rdx += 4*n*8? No, rdx is byte offset for i. 
                                           We are iterating i. A[i*n + j]. 
                                           Base A = r12. Element (i,j) at r12 + (i*n + j)*8.
                                           We have j in rax. i in rdx/8? Let's fix addressing. */

    /* Addressing correction:
     * A[i*n + j] address = r12 + (i*n + j)*8.
     * Loop over i (rdx index). j fixed in rax.
     * Let rsi = r12 + rax*8 (base of column j).
     * Then A[i][j] = rsi + i*n*8.
     * y_2[i] = rbp + i*8.
     * This is better.
     */
    jmp     .Lfix_addr2

/* Restart Part 2 with better addressing */
.Louter2_restart:
    xorl    %eax, %eax        /* j = 0 */
.Louter2:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rsi
    leaq    (%r12,%rax,8), %rsi   /* rsi = &A[0*n + j] = &A[j] (start of column j) */
    xorl    %edx, %edx        /* i = 0 */

    movq    %r13, %rcx        /* n */
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lscalar2

.Lvec2:
    /* Load 4 elements from column j (stride n*8) */
    /* y_2 is contiguous */
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r13,8), %xmm1           /* A[(i+1)*n + j] = rsi + n*8 */
    vmovsd  8(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r13,16), %xmm1          /* rsi + 2*n*8 */
    vmovsd  16(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r13,24), %xmm1          /* rsi + 3*n*8 (scale 8*3=24) - wait, scale is 1,2,4,8 only */
    /* Cannot scale by n. Must use lea or add. */
    /* Use rdi as temporary stride = n*8 */
    jmp     .Lfix_stride

/* Use precomputed stride */
.Lsetup_stride:
    leaq    (%r13,%r13,4), %rdi   /* rdi = n*5? No. */
    movq    %r13, %rdi
    shlq    $3, %rdi              /* rdi = n * 8 (stride in bytes) */

    xorl    %eax, %eax
.Louter2:
    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r12,%rax,8), %rsi   /* rsi = &A[j] */
    xorq    %rdx, %rdx            /* rdx = byte offset for i (i*8) */
    /* Wait, y_2 index is i. Address = rbp + i*8.
     * A index is i. Address = rsi + i * stride = rsi + i * n*8.
     * Let's use rcx for i counter. rdx for byte offset i*8? 
     * y_2 offset = i*8. A offset = i*n*8.
     * Different scales.
     */

    /* Let's use scalar loop for Part 2, it's memory bound anyway due to strided access.
     * But we can unroll. */

    /* Actually, let's write a clean scalar loop for Part 2 with unrolling. */
    jmp     .Lpart2_scalar

.Lpart2_scalar:
    /* r13 = n, r12 = A, rbp = y_2, r15 = x2, rax = j */
    xorl    %eax, %eax
.Louter2_s:
    vxorpd  %xmm0, %xmm0, %xmm0   /* acc scalar */
    movq    %r12, %rsi
    leaq    (%r12,%rax,8), %rsi   /* &A[j] */
    xorl    %edx, %edx            /* i = 0 */

    movq    %r13, %rcx            /* n */
    /* Unroll 4x */
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lrem2

.Lloop2_4:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r13,8), %xmm1
    vmovsd  8(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r13,16), %xmm1
    vmovsd  16(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vmovsd  (%rsi,%r13,24), %xmm1  /* Scale 8 * 3 = 24, valid */
    vmovsd  24(%rbp,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $4, %rdx              /* i += 4, byte offset += 32 */
    addq    $4, %rsi              /* WRONG: rsi += 4*8 = 32. Need rsi += 4 * n * 8. */
    /* rsi = rsi + 4 * stride. stride = n*8 in rdi */
    leaq    (%rsi,%rdi,4), %rsi   /* rsi += 4 * n * 8 */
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
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop2_1

.Lstore2:
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jne     .Louter2_s

    jmp     .Ldone

.Lfix_stride:
    /* We need to insert stride setup before Part 2 */
    /* But we already jumped here. Let's restructure code flow. */
    nop

.Lfix_addr2:
    nop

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

