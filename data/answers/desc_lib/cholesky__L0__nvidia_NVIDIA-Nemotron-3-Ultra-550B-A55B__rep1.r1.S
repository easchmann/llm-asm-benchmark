.section .text
.globl cholesky
.type cholesky, @function
cholesky:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    /* rdi = n, rsi = A */
    movq    %rdi, %r12        /* r12 = n */
    movq    %rsi, %r13        /* r13 = A */
    xorq    %rbx, %rbx        /* rbx = j = 0 */

.L_j_loop:
    cmpq    %rbx, %r12
    jge     .L_done           /* if j >= n, done */

    /* row_j = A + j * n * 8 */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r15   /* r15 = row_j */

    /* d = A[j][j] */
    movsd   (%r15,%rbx,8), %xmm2

    /* If j > 0, compute dot product of row_j[0..j-1] with itself */
    testq   %rbx, %rbx
    jz      .L_d_check

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */
    xorq    %rdx, %rdx            /* k = 0 */

.L_k_loop_d:
    leaq    4(%rdx), %rax
    cmpq    %rax, %rbx
    jl      .L_k_remainder_d      /* if k+4 > j, handle remainder */

    vmovupd (%r15,%rdx,8), %ymm1  /* load 4 doubles */
    vmulpd  %ymm1, %ymm1, %ymm1   /* square */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $4, %rdx
    jmp     .L_k_loop_d

.L_k_remainder_d:
    cmpq    %rdx, %rbx
    jle     .L_reduce_d

.L_k_scalar_d:
    movsd   (%r15,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0          /* accumulate into low of ymm0 */
    addq    $1, %rdx
    cmpq    %rdx, %rbx
    jg      .L_k_scalar_d

.L_reduce_d:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    subsd   %xmm0, %xmm2          /* d -= sum */

.L_d_check:
    /* if (!(d > 0.0)) return j+1 */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm2
    jbe     .L_return_jplus1

    /* d = sqrt(d) */
    sqrtsd  %xmm2, %xmm2
    /* Store back to A[j][j] */
    movsd   %xmm2, (%r15,%rbx,8)

    /* Loop i from j+1 to n-1 */
    movq    %rbx, %r14
    addq    $1, %r14              /* i = j+1 */

.L_i_loop:
    cmpq    %r14, %r12
    jle     .L_j_next             /* if i >= n, break */

    /* row_i = A + i * n * 8 */
    movq    %r14, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %rax   /* rax = row_i */

    /* s = A[i][j] */
    movsd   (%rax,%rbx,8), %xmm3

    /* If j > 0, compute dot product of row_i[0..j-1] and row_j[0..j-1] */
    testq   %rbx, %rbx
    jz      .L_store_s

    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */
    xorq    %rdx, %rdx            /* k = 0 */

.L_k_loop_s:
    leaq    4(%rdx), %r8
    cmpq    %r8, %rbx
    jl      .L_k_remainder_s

    vmovupd (%r15,%rdx,8), %ymm1  /* row_j */
    vmovupd (%rax,%rdx,8), %ymm2  /* row_i */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rdx
    jmp     .L_k_loop_s

.L_k_remainder_s:
    cmpq    %rdx, %rbx
    jle     .L_reduce_s

.L_k_scalar_s:
    movsd   (%r15,%rdx,8), %xmm1
    movsd   (%rax,%rdx,8), %xmm4
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    addq    $1, %rdx
    cmpq    %rdx, %rbx
    jg      .L_k_scalar_s

.L_reduce_s:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    subsd   %xmm0, %xmm3          /* s -= sum */

.L_store_s:
    /* s = s / d */
    divsd   %xmm2, %xmm3
    /* Store to A[i][j] */
    movsd   %xmm3, (%rax,%rbx,8)

    addq    $1, %r14
    jmp     .L_i_loop

.L_j_next:
    addq    $1, %rbx
    jmp     .L_j_loop

.L_return_jplus1:
    movq    %rbx, %rax
    addq    $1, %rax
    jmp     .L_epilogue

.L_done:
    xorq    %rax, %rax            /* return 0 */

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size cholesky, .-cholesky
