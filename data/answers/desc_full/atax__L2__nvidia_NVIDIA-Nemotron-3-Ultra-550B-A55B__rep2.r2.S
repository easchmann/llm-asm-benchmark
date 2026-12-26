/* atax.S - computes y = A^T * (A * x) using AVX2
 *
 * void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
 *
 * A is m x n row-major. x and y length n, tmp length m.
 * Uses System V AMD64 ABI.
 */
.section .text
.global atax
.type atax, @function
.align 16
atax:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     *   m = rdi, n = rsi
     *   A = rdx, x = rcx, y = r8, tmp = r9
     */
    movq    %rdi, %r14        /* r14 = m */
    movq    %rsi, %r15        /* r15 = n */
    movq    %rdx, %rbp        /* rbp = A */
    movq    %rcx, %r12        /* r12 = x */
    movq    %r8,  %r13        /* r13 = y */
    /* r9 = tmp (keep in r9) */

    /* ------------------------------------------------------------
     * Step 1: tmp = A * x   (tmp length m)
     *   for i in 0..m-1:
     *       tmp[i] = dot(A[i,:], x)
     * ------------------------------------------------------------ */
    xorq    %rax, %rax                /* i = 0 */
.L_step1_outer:
    cmpq    %r14, %rax
    jge     .L_step1_done

    /* Compute row pointer: A + i * n * 8 */
    movq    %rax, %r10
    imulq   %r15, %r10                /* r10 = i * n */
    leaq    (%rbp, %r10, 8), %r10     /* r10 = &A[i*n] */

    vxorpd  %ymm0, %ymm0, %ymm0       /* ymm0 = 0 (accumulator) */

    xorq    %rbx, %rbx                /* j = 0 */
.L_step1_inner:
    cmpq    %r15, %rbx
    jge     .L_step1_inner_rem

    /* Load 4 doubles from A row and x */
    vmovupd (%r10, %rbx, 8), %ymm1    /* A[i, j..j+3] */
    vmovupd (%r12, %rbx, 8), %ymm2    /* x[j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1       /* ymm1 = A * x */
    vaddpd  %ymm1, %ymm0, %ymm0       /* accumulate */
    addq    $4, %rbx
    jmp     .L_step1_inner

.L_step1_inner_rem:
    cmpq    %r15, %rbx
    jge     .L_step1_horiz_sum

    /* Scalar remainder */
    movsd   (%r10, %rbx, 8), %xmm1    /* A[i,j] */
    mulsd   (%r12, %rbx, 8), %xmm1    /* * x[j] */
    vaddsd  %xmm1, %xmm0, %xmm0       /* add to low element of accumulator */
    incq    %rbx
    jmp     .L_step1_inner_rem

.L_step1_horiz_sum:
    /* Horizontal sum of ymm0 (4 doubles) */
    vextractf128 $1, %ymm0, %xmm1     /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0       /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0       /* hadd: xmm0[0] += xmm0[1] */
    /* Low 64 bits of xmm0 hold the sum */
    movsd   %xmm0, (%r9, %rax, 8)     /* tmp[i] = sum */
    incq    %rax
    jmp     .L_step1_outer

.L_step1_done:
    /* ------------------------------------------------------------
     * Step 2: y = A^T * tmp   (y length n)
     *   for j in 0..n-1 step 4:
     *       acc = 0
     *       for i in 0..m-1:
     *           acc += A[i, j:j+3] * tmp[i]
     *       store acc to y[j:j+3]
     * ------------------------------------------------------------ */
    xorq    %rax, %rax                /* j = 0 */
.L_step2_outer:
    cmpq    %r15, %rax
    jge     .L_step2_done

    vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator for 4 columns */

    xorq    %rbx, %rbx                /* i = 0 */
.L_step2_inner:
    cmpq    %r14, %rbx
    jge     .L_step2_store

    /* Compute row pointer: A + i * n * 8 */
    movq    %rbx, %r10
    imulq   %r15, %r10                /* r10 = i * n */
    leaq    (%rbp, %r10, 8), %r10     /* r10 = &A[i*n] */

    /* Load 4 elements from columns j..j+3 of this row */
    vmovupd (%r10, %rax, 8), %ymm1    /* A[i, j..j+3] */

    /* Broadcast tmp[i] */
    vbroadcastsd (%r9, %rbx, 8), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    incq    %rbx
    jmp     .L_step2_inner

.L_step2_store:
    /* Store ymm0 to y[j..j+3] with remainder handling */
    movq    %rax, %r10                /* save j */
    movq    %r15, %r11
    subq    %rax, %r11                /* r11 = n - j */
    cmpq    $4, %r11
    jl      .L_step2_store_remainder

    /* Full 4-element store */
    vmovupd %ymm0, (%r13, %rax, 8)
    jmp     .L_step2_outer_inc

.L_step2_store_remainder:
    /* Remainder: 1, 2, or 3 elements. Use stack temporary. */
    subq    $32, %rsp
    vmovupd %ymm0, (%rsp)
    xorq    %rbx, %rbx                /* k = 0 */
.L_step2_store_rem_loop:
    cmpq    %r11, %rbx
    jge     .L_step2_store_rem_done
    movsd   (%rsp, %rbx, 8), %xmm1
    leaq    (%r10, %rbx), %r12        /* r12 = j + k */
    movsd   %xmm1, (%r13, %r12, 8)    /* y[j+k] = value */
    incq    %rbx
    jmp     .L_step2_store_rem_loop
.L_step2_store_rem_done:
    addq    $32, %rsp

.L_step2_outer_inc:
    addq    $4, %rax
    jmp     .L_step2_outer

.L_step2_done:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
