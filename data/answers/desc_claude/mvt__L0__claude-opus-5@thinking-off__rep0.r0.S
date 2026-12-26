    .text
    .globl  mvt
    .type   mvt, @function

/* void mvt(long n, double *x1, double *x2,
            const double *y_1, const double *y_2, const double *A)

   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

   x1[i] += sum_j A[i*n+j]*y_1[j]      (row-wise  dot products)
   x2[i] += sum_j A[j*n+i]*y_2[j]      (column-wise, loops swapped)   */

mvt:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %r9,  (%rsp)                /* save A              */
    movq    %rdi, 8(%rsp)               /* save n              */
    movq    %rdi, %r10                  /* n                   */
    movq    %rdi, %r11
    shlq    $3, %r11                    /* row stride in bytes */
    movq    %r11, 16(%rsp)

/* ---------------- Loop 1 : row-wise dot products -------------------
   Four rows (i) at a time, one scalar accumulator per row.  The
   summation order over j is exactly the one in the C source, and the
   four independent dependency chains hide the FP-add latency.  Every
   y_1[j] value loaded is reused by all four rows.                  */

    xorq    %rax, %rax                  /* i = 0               */
    movq    %r9,  %r12                  /* A + i*rowstride     */

    movq    %r10, %r13
    andq    $-4,  %r13                  /* n & ~3              */
    testq   %r13, %r13
    je      .L1_tail

.L1_row4:
    leaq    (%r12,%r11), %r14           /* row i+1             */
    leaq    (%r14,%r11), %r15           /* row i+2             */
    leaq    (%r15,%r11), %rbx           /* row i+3             */

    leaq    (%rsi,%rax,8), %rbp         /* &x1[i]              */
    vmovsd  (%rbp),   %xmm0
    vmovsd  8(%rbp),  %xmm1
    vmovsd  16(%rbp), %xmm2
    vmovsd  24(%rbp), %xmm3

    xorq    %r9,  %r9                   /* j = 0               */
    movq    %r10, %rdi
    andq    $-2,  %rdi                  /* n & ~1              */
    testq   %rdi, %rdi
    je      .L1_j1

.L1_j2:
    vmovsd  (%rcx,%r9,8),  %xmm4        /* y_1[j]              */
    vmovsd  8(%rcx,%r9,8), %xmm5        /* y_1[j+1]            */

    vmovsd  (%r12,%r9,8),  %xmm6
    vmovsd  (%r14,%r9,8),  %xmm7
    vmovsd  (%r15,%r9,8),  %xmm8
    vmovsd  (%rbx,%r9,8),  %xmm9
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm9, %xmm3, %xmm3

    vmovsd  8(%r12,%r9,8), %xmm6
    vmovsd  8(%r14,%r9,8), %xmm7
    vmovsd  8(%r15,%r9,8), %xmm8
    vmovsd  8(%rbx,%r9,8), %xmm9
    vmulsd  %xmm5, %xmm6, %xmm6
    vmulsd  %xmm5, %xmm7, %xmm7
    vmulsd  %xmm5, %xmm8, %xmm8
    vmulsd  %xmm5, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm9, %xmm3, %xmm3

    addq    $2, %r9
    cmpq    %rdi, %r9
    jb      .L1_j2

.L1_j1:
    cmpq    %r10, %r9
    jae     .L1_rowdone
    vmovsd  (%rcx,%r9,8), %xmm4
    vmovsd  (%r12,%r9,8), %xmm6
    vmovsd  (%r14,%r9,8), %xmm7
    vmovsd  (%r15,%r9,8), %xmm8
    vmovsd  (%rbx,%r9,8), %xmm9
    vmulsd  %xmm4, %xmm6, %xmm6
    vmulsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm4, %xmm9, %xmm9
    vaddsd  %xmm6, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm9, %xmm3, %xmm3

.L1_rowdone:
    vmovsd  %xmm0, (%rbp)
    vmovsd  %xmm1, 8(%rbp)
    vmovsd  %xmm2, 16(%rbp)
    vmovsd  %xmm3, 24(%rbp)

    leaq    (%rbx,%r11), %r12           /* base of next block  */
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .L1_row4

.L1_tail:
    cmpq    %r10, %rax
    jae     .L1_end

.L1_row1:
    leaq    (%rsi,%rax,8), %rbp
    vmovsd  (%rbp), %xmm0
    xorq    %r9,  %r9
.L1_t_j:
    vmovsd  (%rcx,%r9,8), %xmm4
    vmulsd  (%r12,%r9,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %r9
    cmpq    %r10, %r9
    jb      .L1_t_j
    vmovsd  %xmm0, (%rbp)
    addq    %r11, %r12
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      .L1_row1

.L1_end:

/* ---------------- Loop 2 : column-wise, loops interchanged ---------
   for j:  x2[i] += A[j*n+i] * y_2[j]   for all i
   Each x2[i] still accumulates over j in increasing order, so the
   result is identical to the source, while the inner i-loop streams
   contiguous memory with 256-bit AVX (4 doubles), unrolled by two. */

    movq    (%rsp),   %r12              /* A = row j base      */
    movq    8(%rsp),  %r10              /* n                   */
    movq    16(%rsp), %r11              /* row stride          */

    movq    %r10, %r13
    andq    $-8,  %r13                  /* n & ~7              */
    movq    %r10, %rbx
    andq    $-4,  %rbx                  /* n & ~3              */

    xorq    %rax, %rax                  /* j = 0               */

.L2_j:
    vbroadcastsd (%r8,%rax,8), %ymm0    /* y_2[j] x4           */

    xorq    %r9, %r9                    /* i = 0               */
    testq   %r13, %r13
    je      .L2_i4

.L2_i8:
    vmovupd (%rdx,%r9,8),   %ymm1
    vmovupd 32(%rdx,%r9,8), %ymm2
    vmulpd  (%r12,%r9,8),   %ymm0, %ymm3
    vmulpd  32(%r12,%r9,8), %ymm0, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm1, (%rdx,%r9,8)
    vmovupd %ymm2, 32(%rdx,%r9,8)
    addq    $8, %r9
    cmpq    %r13, %r9
    jb      .L2_i8

.L2_i4:
    cmpq    %rbx, %r9
    jae     .L2_i1
.L2_i4_loop:
    vmovupd (%rdx,%r9,8), %ymm1
    vmulpd  (%r12,%r9,8), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r9,8)
    addq    $4, %r9
    cmpq    %rbx, %r9
    jb      .L2_i4_loop

.L2_i1:
    cmpq    %r10, %r9
    jae     .L2_jdone
.L2_i1_loop:
    vmovsd  (%rdx,%r9,8), %xmm1
    vmovsd  (%r12,%r9,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r9,8)
    addq    $1, %r9
    cmpq    %r10, %r9
    jb      .L2_i1_loop

.L2_jdone:
    addq    %r11, %r12
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      .L2_j

    vzeroupper

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
