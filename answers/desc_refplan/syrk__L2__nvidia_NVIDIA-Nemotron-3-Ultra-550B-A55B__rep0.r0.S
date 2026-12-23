/* 
 * SYRK: C = alpha * A * A^T + beta * C  (lower triangle only)
 * C is n x n, A is n x m, both row-major.
 * Only lower triangle of C (including diagonal) is updated.
 */
.section .text
.align 16
.globl syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved register rbx */
    pushq   %rbx

    /* rbx = m rounded down to multiple of 4 */
    movq    %rsi, %rbx
    andq    $-4, %rbx

    /* r9 = current row of C (starts at C) */
    movq    %rdx, %r9
    /* r8 = row i of A (starts at A) */
    movq    %rcx, %r8
    /* rdx = i (row index), initially 0 */
    xorq    %rdx, %rdx

.outer_loop:
    /* i < n ? */
    cmpq    %rdi, %rdx
    jge     .end_outer

    /* j = 0 */
    xorq    %r11, %r11
    /* r10 = row j of A (starts at A for each i) */
    movq    %rcx, %r10

.inner_loop:
    /* j <= i ? */
    cmpq    %rdx, %r11
    jg      .end_inner

    /* Vector accumulator ymm2 = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2

    /* Vector part: k = 0 .. rbx-1 step 4 */
    testq   %rbx, %rbx
    jz      .scalar_part

    xorq    %rax, %rax
.vector_loop:
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .vector_loop

.scalar_part:
    /* Reduce ymm2 to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    /* Scalar tail: k = rbx .. m-1 */
    movq    %rbx, %rax
    cmpq    %rsi, %rax
    jge     .dot_done
.scalar_loop:
    movsd   (%r8,%rax,8), %xmm3
    mulsd   (%r10,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jl      .scalar_loop

.dot_done:
    /* xmm2 = dot product d */
    mulsd   %xmm0, %xmm2          /* alpha * d */
    movsd   (%r9,%r11,8), %xmm3   /* C[i][j] */
    mulsd   %xmm1, %xmm3          /* beta * C[i][j] */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%r11,8)   /* store back */

    /* Next j */
    incq    %r11
    leaq    (%r10,%rsi,8), %r10   /* r10 += 8*m */
    jmp     .inner_loop

.end_inner:
    /* Next i */
    incq    %rdx
    leaq    (%r9,%rdi,8), %r9     /* r9 += 8*n */
    leaq    (%r8,%rsi,8), %r8     /* r8 += 8*m */
    jmp     .outer_loop

.end_outer:
    popq    %rbx
    vzeroupper
    ret
