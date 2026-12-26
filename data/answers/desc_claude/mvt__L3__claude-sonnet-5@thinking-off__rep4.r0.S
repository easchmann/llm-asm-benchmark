/* call-id: 423321 */
/*
 * void mvt(long n, double *x1, double *x2, const double *y_1,
 *          const double *y_2, const double *A)
 *
 * x1[i] += sum_j A[i*n+j] * y_1[j]
 * x2[j] += sum_i A[i*n+j] * y_2[i]
 *
 * Args (SysV):
 *   rdi = n
 *   rsi = x1
 *   rdx = x2
 *   rcx = y_1
 *   r8  = y_2
 *   r9  = A
 */

    .text
    .globl mvt
    .type mvt, @function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15      /* n */
    movq    %rsi, %r14      /* x1 */
    movq    %rdx, %r13      /* x2 */
    movq    %rcx, %r12      /* y_1 */
    movq    %r8,  %rbx      /* y_2 */
    movq    %r9,  %rbp      /* A */

    /* ---- Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ---- */
    xorq    %rax, %rax      /* i = 0 */
    movq    %r15, %r10
    andq    $-4, %r10       /* n rounded down to multiple of 4 */

.Lrow_loop:
    cmpq    %r15, %rax
    jge     .Lpart1_done

    movq    %rax, %r8       /* row base index = i*n */
    imulq   %r15, %r8
    leaq    (%rbp, %r8, 8), %r9   /* pointer to A[i*n + 0] */

    xorq    %rcx, %rcx      /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator vector */
    vxorpd  %xmm1, %xmm1, %xmm1   /* scalar accumulator */

    cmpq    $4, %r15
    jl      .Lrow_scalar_tail

.Lrow_vec_loop:
    cmpq    %r10, %rcx
    jge     .Lrow_vec_done
    vmovupd (%r9, %rcx, 8), %ymm2
    vmovupd (%r12, %rcx, 8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0
    addq    $4, %rcx
    jmp     .Lrow_vec_loop

.Lrow_vec_done:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1

.Lrow_scalar_tail:
    cmpq    %r15, %rcx
    jge     .Lrow_tail_done
    vmovsd  (%r9, %rcx, 8), %xmm4
    vmovsd  (%r12, %rcx, 8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    incq    %rcx
    jmp     .Lrow_scalar_tail

.Lrow_tail_done:
    vmovsd  (%r14, %rax, 8), %xmm6
    vaddsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14, %rax, 8)

    incq    %rax
    jmp     .Lrow_loop

.Lpart1_done:

    /* ---- Part 2: x2[j] += sum_i A[i*n+j] * y_2[i] ---- */
    /* Process in column blocks of 4 using vector accumulators across rows */
    xorq    %rsi, %rsi      /* col block start = 0 */
    movq    %r15, %r10
    andq    $-4, %r10       /* n rounded down to multiple of 4 */

.Lcol_block_loop:
    cmpq    %r10, %rsi
    jge     .Lcol_tail_start

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator for 4 columns */
    xorq    %rdi, %rdi            /* i = 0 */

.Lcol_block_row_loop:
    cmpq    %r15, %rdi
    jge     .Lcol_block_row_done

    movq    %rdi, %r8
    imulq   %r15, %r8
    addq    %rsi, %r8
    leaq    (%rbp, %r8, 8), %r9   /* &A[i*n + colstart] */

    vmovupd (%r9), %ymm2
    vmovsd  (%rbx, %rdi, 8), %xmm3
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   /* broadcast y_2[i] to all 4 lanes */
    vfmadd231pd %ymm2, %ymm3, %ymm0

    incq    %rdi
    jmp     .Lcol_block_row_loop

.Lcol_block_row_done:
    vmovupd (%r13, %rsi, 8), %ymm4
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r13, %rsi, 8)

    addq    $4, %rsi
    jmp     .Lcol_block_loop

.Lcol_tail_start:
    cmpq    %r15, %rsi
    jge     .Lpart2_done

    /* scalar tail columns */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rdi, %rdi

.Lcol_tail_row_loop:
    cmpq    %r15, %rdi
    jge     .Lcol_tail_row_done

    movq    %rdi, %r8
    imulq   %r15, %r8
    addq    %rsi, %r8
    vmovsd  (%rbp, %r8, 8), %xmm2
    vmovsd  (%rbx, %rdi, 8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdi
    jmp     .Lcol_tail_row_loop

.Lcol_tail_row_done:
    vmovsd  (%r13, %rsi, 8), %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13, %rsi, 8)

    incq    %rsi
    jmp     .Lcol_tail_start

.Lpart2_done:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

    .size mvt, .-mvt
