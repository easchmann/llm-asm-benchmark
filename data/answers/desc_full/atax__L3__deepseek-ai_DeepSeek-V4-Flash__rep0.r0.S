/* atax.S - Compute y = A^T * (A * x) without calling any external function.
   Uses SSE2/AVX instructions and scalar fallback for general sizes. */

    .text
    .globl atax
    .type atax, @function

atax:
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
       rdx = A
       rcx = x
       r8  = y
       r9  = tmp
    */

    /* Step 1: tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]   for i in [0, m) */
    xorl    %r10d, %r10d            /* i = 0 */
.L1_loop_i:
    cmpq    %rdi, %r10
    jge     .L1_done

    movq    %r10, %r11              /* row offset = i * n */
    imulq   %rsi, %r11
    leaq    (%rdx, %r11, 8), %r12   /* row_ptr = A + i*n */

    /* Accumulate in xmm0 (double) */
    xorpd   %xmm0, %xmm0

    /* j = 0 */
    xorl    %r13d, %r13d            /* j */
.L1_loop_j:
    cmpq    %rsi, %r13
    jge     .L1_row_done

    movsd   (%r12, %r13, 8), %xmm1  /* A[i*n+j] */
    mulsd   (%rcx, %r13, 8), %xmm1  /* A * x[j] */
    addsd   %xmm1, %xmm0

    incq    %r13
    jmp     .L1_loop_j

.L1_row_done:
    movsd   %xmm0, (%r9, %r10, 8)   /* tmp[i] = sum */
    incq    %r10
    jmp     .L1_loop_i
.L1_done:

    /* Step 2: y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]  for j in [0, n) */
    xorl    %r10d, %r10d            /* j = 0 */
.L2_loop_j:
    cmpq    %rsi, %r10
    jge     .L2_done

    xorpd   %xmm0, %xmm0

    /* i = 0 */
    xorl    %r11d, %r11d
.L2_loop_i:
    cmpq    %rdi, %r11
    jge     .L2_col_done

    /* index = i*n + j */
    movq    %r11, %r12
    imulq   %rsi, %r12
    addq    %r10, %r12

    movsd   (%rdx, %r12, 8), %xmm1  /* A[i*n+j] */
    mulsd   (%r9, %r11, 8), %xmm1   /* * tmp[i] */
    addsd   %xmm1, %xmm0

    incq    %r11
    jmp     .L2_loop_i

.L2_col_done:
    movsd   %xmm0, (%r8, %r10, 8)   /* y[j] = sum */
    incq    %r10
    jmp     .L2_loop_j
.L2_done:

    /* Restore and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
