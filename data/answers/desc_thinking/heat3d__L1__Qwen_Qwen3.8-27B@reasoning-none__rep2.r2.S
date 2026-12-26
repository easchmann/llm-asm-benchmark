/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 System V calling convention:
 *   %rdi = tsteps
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 *
 * Memory layout: A and B are n x n x n arrays, last index fastest.
 * Element (i,j,k) is at offset ((i*n + j)*n + k) * 8 bytes.
 *
 * The function alternates between A and B as source/destination.
 */

    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 8
.Lconst_0125:
    .quad   0x3FC0000000000000    /* 0.125 */
.Lconst_025:
    .quad   0x3FD0000000000000    /* 0.25 */
    .text

heat3d:
    /*
     * Save callee-saved registers: rbx, rbp, r12, r13, r14, r15
     *
     * Register allocation:
     *   r12 = A pointer
     *   r13 = B pointer
     *   r14 = n
     *   r15 = tsteps (loop counter, decremented)
     *   rcx = n_sq (n*n)
     *   rsi = i loop index
     *   rdi = j loop index
     *   rbx = k loop index
     *   rax, r8, r9, r10, r11 for temporaries
     *   n_minus_2 stored at -8(%rbp)
     */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r12          /* r12 = A */
    movq    %rcx, %r13          /* r13 = B */
    movq    %rsi, %r14          /* r14 = n */
    movq    %rdi, %r15          /* r15 = tsteps */

    /* Check if tsteps == 0 (though problem says at least 1, but be safe) */
    cmpq    $0, %r15
    je      .Ldone

    /* Precompute n_sq = n * n */
    movq    %r14, %rcx
    imulq   %r14, %rcx          /* rcx = n*n */

    /* Precompute n_minus_2 = n - 2, store on stack */
    movq    %r14, %rax
    subq    $2, %rax            /* rax = n - 2 */
    movq    %rax, -8(%rbp)      /* store n_minus_2 at [rbp-8] */

    /* Load constants */
    movsd   .Lconst_0125, %xmm1 /* xmm1 = 0.125 */
    movsd   .Lconst_025, %xmm2  /* xmm2 = 0.25 */

.Ltstep_loop:
    /*
     * Each timestep consists of two phases:
     *   Phase 1: src = A (r12), dst = B (r13)
     *   Phase 2: src = B (r13), dst = A (r12)
     */

    /* ===== Phase 1: src = A (r12), dst = B (r13) ===== */
    movq    $1, %rsi            /* i = 1 */

.Lphase1_i:
    movq    -8(%rbp), %rax
    cmpq    %rsi, %rax
    jg      .Lphase1_done       /* if i > n-2, done */

    /* j loop: j from 1 to n-2 inclusive */
    movq    $1, %rdi            /* j = 1 */

.Lphase1_j:
    movq    -8(%rbp), %rax
    cmpq    %rdi, %rax
    jg      .Lphase1_next_i     /* if j > n-2, next i */

    /* Compute base offset for (i, j): offset_ij = i*n_sq + j*n */
    movq    %rsi, %rax
    imulq   %rcx, %rax          /* rax = i * n_sq */
    movq    %rdi, %r8
    imulq   %r14, %r8           /* r8 = j * n */
    addq    %r8, %rax           /* rax = offset_ij = i*n_sq + j*n */

    /* k loop: k from 1 to n-2 inclusive */
    movq    $1, %rbx            /* k = 1 */

.Lphase1_k:
    movq    -8(%rbp), %r9
    cmpq    %rbx, %r9
    jg      .Lphase1_next_j     /* if k > n-2, next j */

    /* offset = offset_ij + k */
    movq    %rax, %r8           /* save offset_ij */
    addq    %rbx, %r8           /* r8 = offset = offset_ij + k */

    /*
     * Compute:
     *   B[offset] = 0.25 * A[offset] + 0.125 * (A[offset+nsq] + A[offset-nsq]
     *                                             + A[offset+n] + A[offset-n]
     *                                             + A[offset+1] + A[offset-1])
     */

    /* r10 = &A[offset] */
    leaq    (%r12, %r8, 8), %r10
    movsd   (%r10), %xmm0            /* xmm0 = A[offset] */

    /* A[offset + n_sq] */
    movq    %r8, %r11
    addq    %rcx, %r11               /* r11 = offset + n_sq */
    leaq    (%r12, %r11, 8), %r11    /* r11 = &A[offset + n_sq] */
    movsd   (%r11), %xmm3            /* xmm3 = A[offset+nsq] */

    /* A[offset - n_sq] */
    movq    %r8, %r11
    subq    %rcx, %r11               /* r11 = offset - n_sq */
    leaq    (%r12, %r11, 8), %r11    /* r11 = &A[offset - n_sq] */
    movsd   (%r11), %xmm4            /* xmm4 = A[offset-nsq] */

    /* A[offset + n] */
    movq    %r8, %r11
    addq    %r14, %r11               /* r11 = offset + n */
    leaq    (%r12, %r11, 8), %r11    /* r11 = &A[offset + n] */
    movsd   (%r11), %xmm5            /* xmm5 = A[offset+n] */

    /* A[offset - n] */
    movq    %r8, %r11
    subq    %r14, %r11               /* r11 = offset - n */
    leaq    (%r12, %r11, 8), %r11    /* r11 = &A[offset - n] */
    movsd   (%r11), %xmm6            /* xmm6 = A[offset-n] */

    /* A[offset + 1] */
    movq    %r8, %r11
    addq    $1, %r11                 /* r11 = offset + 1 */
    leaq    (%r12, %r11, 8), %r11    /* r11 = &A[offset + 1] */
    movsd   (%r11), %xmm7            /* xmm7 = A[offset+1] */

    /* A[offset - 1] */
    movq    %r8, %r11
    subq    $1, %r11                 /* r11 = offset - 1 */
    leaq    (%r12, %r11, 8), %r11    /* r11 = &A[offset - 1] */
    movsd   (%r11), %xmm8            /* xmm8 = A[offset-1] */

    /*
     * Sum the 6 neighbors:
     *   sum = A[offset+nsq] + A[offset-nsq] + A[offset+n] + A[offset-n]
     *         + A[offset+1] + A[offset-1]
     */
    addsd   %xmm4, %xmm3             /* xmm3 = A[off+nsq] + A[off-nsq] */
    addsd   %xmm5, %xmm3             /* xmm3 += A[off+n] */
    addsd   %xmm6, %xmm3             /* xmm3 += A[off-n] */
    addsd   %xmm7, %xmm3             /* xmm3 += A[off+1] */
    addsd   %xmm8, %xmm3             /* xmm3 = sum of 6 neighbors */

    /* result = 0.25 * A[offset] + 0.125 * sum */
    mulsd   %xmm2, %xmm0             /* xmm0 = 0.25 * A[offset] */
    mulsd   %xmm1, %xmm3             /* xmm3 = 0.125 * sum */
    addsd   %xmm3, %xmm0             /* xmm0 = result */

    /* Store to B[offset] */
    leaq    (%r13, %r8, 8), %r11     /* r11 = &B[offset] */
    movsd   %xmm0, (%r11)

    /* Next k */
    addq    $1, %rbx
    jmp     .Lphase1_k

.Lphase1_next_j:
    addq    $1, %rdi
    jmp     .Lphase1_j

.Lphase1_next_i:
    addq    $1, %rsi
    jmp     .Lphase1_i

.Lphase1_done:
    /* ===== Phase 2: src = B (r13), dst = A (r12) ===== */
    movq    $1, %rsi

.Lphase2_i:
    movq    -8(%rbp), %rax
    cmpq    %rsi, %rax
    jg      .Lphase2_done

    movq    $1, %rdi

.Lphase2_j:
    movq    -8(%rbp), %rax
    cmpq    %rdi, %rax
    jg      .Lphase2_next_i

    /* Compute base offset for (i, j): offset_ij = i*n_sq + j*n */
    movq    %rsi, %rax
    imulq   %rcx, %rax          /* rax = i * n_sq */
    movq    %rdi, %r8
    imulq   %r14, %r8           /* r8 = j * n */
    addq    %r8, %rax           /* rax = offset_ij = i*n_sq + j*n */

    movq    $1, %rbx

.Lphase2_k:
    movq    -8(%rbp), %r9
    cmpq    %rbx, %r9
    jg      .Lphase2_next_j

    /* offset = offset_ij + k */
    movq    %rax, %r8           /* save offset_ij */
    addq    %rbx, %r8           /* r8 = offset = offset_ij + k */

    /* Same computation but src=r13 (B), dst=r12 (A) */

    /* r10 = &B[offset] */
    leaq    (%r13, %r8, 8), %r10
    movsd   (%r10), %xmm0            /* xmm0 = B[offset] */

    /* B[offset + n_sq] */
    movq    %r8, %r11
    addq    %rcx, %r11               /* r11 = offset + n_sq */
    leaq    (%r13, %r11, 8), %r11    /* r11 = &B[offset + n_sq] */
    movsd   (%r11), %xmm3            /* xmm3 = B[offset+nsq] */

    /* B[offset - n_sq] */
    movq    %r8, %r11
    subq    %rcx, %r11               /* r11 = offset - n_sq */
    leaq    (%r13, %r11, 8), %r11    /* r11 = &B[offset - n_sq] */
    movsd   (%r11), %xmm4            /* xmm4 = B[offset-nsq] */

    /* B[offset + n] */
    movq    %r8, %r11
    addq    %r14, %r11               /* r11 = offset + n */
    leaq    (%r13, %r11, 8), %r11    /* r11 = &B[offset + n] */
    movsd   (%r11), %xmm5            /* xmm5 = B[offset+n] */

    /* B[offset - n] */
    movq    %r8, %r11
    subq    %r14, %r11               /* r11 = offset - n */
    leaq    (%r13, %r11, 8), %r11    /* r11 = &B[offset - n] */
    movsd   (%r11), %xmm6            /* xmm6 = B[offset-n] */

    /* B[offset + 1] */
    movq    %r8, %r11
    addq    $1, %r11                 /* r11 = offset + 1 */
    leaq    (%r13, %r11, 8), %r11    /* r11 = &B[offset + 1] */
    movsd   (%r11), %xmm7            /* xmm7 = B[offset+1] */

    /* B[offset - 1] */
    movq    %r8, %r11
    subq    $1, %r11                 /* r11 = offset - 1 */
    leaq    (%r13, %r11, 8), %r11    /* r11 = &B[offset - 1] */
    movsd   (%r11), %xmm8            /* xmm8 = B[offset-1] */

    /* Sum the 6 neighbors */
    addsd   %xmm4, %xmm3             /* xmm3 = B[off+nsq] + B[off-nsq] */
    addsd   %xmm5, %xmm3             /* xmm3 += B[off+n] */
    addsd   %xmm6, %xmm3             /* xmm3 += B[off-n] */
    addsd   %xmm7, %xmm3             /* xmm3 += B[off+1] */
    addsd   %xmm8, %xmm3             /* xmm3 = sum of 6 neighbors */

    /* result = 0.25 * B[offset] + 0.125 * sum */
    mulsd   %xmm2, %xmm0             /* xmm0 = 0.25 * B[offset] */
    mulsd   %xmm1, %xmm3             /* xmm3 = 0.125 * sum */
    addsd   %xmm3, %xmm0             /* xmm0 = result */

    /* Store to A[offset] */
    leaq    (%r12, %r8, 8), %r11     /* r11 = &A[offset] */
    movsd   %xmm0, (%r11)

    /* Next k */
    addq    $1, %rbx
    jmp     .Lphase2_k

.Lphase2_next_j:
    addq    $1, %rdi
    jmp     .Lphase2_j

.Lphase2_next_i:
    addq    $1, %rsi
    jmp     .Lphase2_i

.Lphase2_done:
    /* Next timestep */
    decq    %r15
    jnz     .Ltstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size heat3d, .-heat3d
