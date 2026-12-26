#include <sys/asm.h>

.text
.globl trmm
.type trmm, @function
.align 16
trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = m
       rsi = n
       xmm0 = alpha
       rcx = A
       r8  = B
    */
    movq    %rdi, %rbx        /* rbx = m */
    movq    %rsi, %r12        /* r12 = n */
    movq    %rcx, %r13        /* r13 = A (base) */
    movq    %r8,  %r14        /* r14 = B (base) */

    /* Broadcast alpha to ymm0 (4 doubles) */
    vbroadcastsd %xmm0, %ymm0

    /* Compute strides: stride_A = m*8, stride_B = n*8 */
    movq    %rbx, %r10
    salq    $3, %r10          /* r10 = stride_A = m * 8 */
    movq    %r12, %r11
    salq    $3, %r11          /* r11 = stride_B = n * 8 */

    /* Compute n-4 for vector loop limit */
    movq    %r12, %rsi
    subq    $4, %rsi          /* rsi = n - 4 (may be negative) */

    /* Initialize base pointers for i=0 */
    movq    %r13, %r8         /* r8 = base_A_col_i = A */
    movq    %r14, %rdi        /* rdi = base_B_row_i = B */
    xorq    %r13, %r13        /* r13 = i_stride_A = 0 */
    xorq    %r15, %r15        /* r15 = i = 0 */

.L_outer_i:
    cmpq    %r15, %rbx
    jle     .L_outer_i_done   /* if i >= m, done */

    /* Vectorized loop over j (step 4) */
    xorq    %r9, %r9          /* r9 = j = 0 */
    cmpq    $0, %rsi
    jl      .L_vec_done       /* skip vector loop if n < 4 */

.L_vec_loop:
    cmpq    %r9, %rsi
    jl      .L_vec_done       /* if j > n-4, exit vector loop */

    /* Load B[i*n + j] (4 doubles) into ymm1 */
    vmovupd (%rdi, %r9, 8), %ymm1

    /* Initialize k-loop pointers and count */
    /* k_count = m - i - 1 */
    movq    %rbx, %rcx
    subq    %r15, %rcx
    subq    $1, %rcx
    jle     .L_k_loop_done_vec /* if k_count <= 0, skip k loop */

    /* ptr_A = base_A_col_i + i_stride_A + stride_A */
    leaq    (%r8, %r13), %rcx
    addq    %r10, %rcx        /* rcx = ptr_A */
    /* ptr_B_row = base_B_row_i + stride_B */
    leaq    (%rdi, %r11), %rdx /* rdx = ptr_B_row */

.L_k_loop_vec:
    /* Broadcast A[k*m + i] to ymm2 */
    vbroadcastsd (%rcx), %ymm2
    /* Load B[k*n + j .. j+3] into ymm3 */
    vmovupd (%rdx, %r9, 8), %ymm3
    /* FMA: ymm1 = ymm2 * ymm3 + ymm1 */
    vfmadd231pd %ymm3, %ymm2, %ymm1

    /* Advance pointers */
    addq    %r10, %rcx        /* ptr_A += stride_A */
    addq    %r11, %rdx        /* ptr_B_row += stride_B */

    decq    %rcx              /* decrement k_count (rcx used as counter) */
    jne     .L_k_loop_vec

.L_k_loop_done_vec:
    /* Multiply by alpha */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store result to B[i*n + j] */
    vmovupd %ymm1, (%rdi, %r9, 8)

    /* Next j block */
    addq    $4, %r9
    jmp     .L_vec_loop

.L_vec_done:
    /* Scalar remainder loop for j */
    cmpq    %r9, %r12
    jle     .L_j_done         /* if j >= n, done with j loop */

.L_scalar_loop:
    /* Load B[i*n + j] (scalar) into xmm1 */
    vmovsd  (%rdi, %r9, 8), %xmm1

    /* Initialize k-loop for scalar */
    movq    %rbx, %rcx
    subq    %r15, %rcx
    subq    $1, %rcx
    jle     .L_k_loop_done_scalar

    leaq    (%r8, %r13), %rcx
    addq    %r10, %rcx        /* rcx = ptr_A */
    leaq    (%rdi, %r11), %rdx /* rdx = ptr_B_row */

.L_k_loop_scalar:
    vmovsd  (%rcx), %xmm2          /* load A[k*m + i] */
    vmulsd  (%rdx, %r9, 8), %xmm2, %xmm3  /* xmm3 = A_val * B[k*n + j] */
    vaddsd  %xmm3, %xmm1, %xmm1    /* accumulate */

    addq    %r10, %rcx
    addq    %r11, %rdx
    decq    %rcx
    jne     .L_k_loop_scalar

.L_k_loop_done_scalar:
    /* Multiply by alpha */
    vmulsd  %xmm0, %xmm1, %xmm1
    /* Store result */
    vmovsd  %xmm1, (%rdi, %r9, 8)

    incq    %r9
    cmpq    %r9, %r12
    jg      .L_scalar_loop

.L_j_done:
    /* Update base pointers for next i */
    addq    $8, %r8             /* base_A_col_i += 8 */
    addq    %r11, %rdi          /* base_B_row_i += stride_B */
    addq    %r10, %r13          /* i_stride_A += stride_A */
    incq    %r15                /* i++ */
    jmp     .L_outer_i

.L_outer_i_done:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
