/*
 * syrk - Symmetric rank-k update (lower triangle)
 * C := beta*C + alpha*A*A^T, only lower triangle (j <= i) updated
 *
 * Arguments (System V AMD64 ABI):
 *   rdi = n (rows/cols of C, rows of A)
 *   rsi = m (cols of A)
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rdx = C (n x n, row-major, in/out)
 *   rcx = A (n x m, row-major, const)
 */
.section .text
.globl syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rcx, %rbx            /* A_base */
    movq    %rdx, %rbp            /* C_base */

    /* Compute row strides in bytes */
    movq    %rsi, %r12            /* m */
    imulq   $8, %r12              /* A_row_stride = m * 8 */
    movq    %rdi, %r13            /* n */
    imulq   $8, %r13              /* C_row_stride = n * 8 */

    /* Initialize current row pointers */
    movq    %rbx, %r14            /* A_i_ptr = A_base */
    movq    %rbp, %r15            /* C_i_ptr = C_base */

    xorq    %r8, %r8              /* i = 0 */

.Louter_loop:
    cmpq    %rdi, %r8             /* compare i with n */
    jge     .Louter_end           /* if i >= n, done */

    xorq    %r9, %r9              /* j = 0 */

.Linner_loop:
    cmpq    %r8, %r9              /* compare j with i */
    jg      .Linner_end           /* if j > i, inner loop done */

    /* Compute A_j_ptr = A_base + j * A_row_stride */
    movq    %r9, %r11
    imulq   %r12, %r11            /* r11 = j * A_row_stride */
    addq    %rbx, %r11            /* r11 = A_j_ptr */

    /* Vectorized dot product: ymm2 = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %r10, %r10            /* k = 0 */

.Lvector_loop:
    /* Check if at least 4 elements remain (k+4 <= m) */
    leaq    4(%r10), %rax
    cmpq    %rsi, %rax
    jg      .Lvector_end          /* not enough for a full vector */

    vmovupd (%r14,%r10,8), %ymm3  /* load A[i][k..k+3] */
    vmovupd (%r11,%r10,8), %ymm4  /* load A[j][k..k+3] */
    vmulpd  %ymm4, %ymm3, %ymm3   /* element-wise multiply */
    vaddpd  %ymm3, %ymm2, %ymm2   /* accumulate */
    addq    $4, %r10
    jmp     .Lvector_loop

.Lvector_end:
    /* Horizontal reduction of ymm2 (4 doubles) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3     /* high 128 bits -> xmm3 */
    vaddpd       %xmm3, %xmm2, %xmm2  /* add low + high */
    vhaddpd      %xmm2, %xmm2, %xmm2  /* horizontal add -> sum in low 64 bits */

    /* Remainder loop for m % 4 != 0 */
.Lremainder_loop:
    cmpq    %rsi, %r10
    jge     .Lremainder_end

    movsd   (%r14,%r10,8), %xmm3      /* A[i][k] */
    movsd   (%r11,%r10,8), %xmm4      /* A[j][k] */
    mulsd   %xmm4, %xmm3              /* A[i][k] * A[j][k] */
    addsd   %xmm3, %xmm2              /* accumulate into dot product */
    incq    %r10
    jmp     .Lremainder_loop

.Lremainder_end:
    /* Update C[i][j] = beta*C[i][j] + alpha*dot */
    movsd   (%r15,%r9,8), %xmm3       /* load C[i][j] */
    mulsd   %xmm1, %xmm3              /* beta * C[i][j] */
    mulsd   %xmm0, %xmm2              /* alpha * dot */
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r15,%r9,8)       /* store back */

    incq    %r9
    jmp     .Linner_loop

.Linner_end:
    /* Advance to next row */
    addq    %r12, %r14                /* A_i_ptr += A_row_stride */
    addq    %r13, %r15                /* C_i_ptr += C_row_stride */
    incq    %r8
    jmp     .Louter_loop

.Louter_end:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
