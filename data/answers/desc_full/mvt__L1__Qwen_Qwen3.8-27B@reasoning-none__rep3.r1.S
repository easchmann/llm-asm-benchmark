    .text
    .globl mvt
    .type mvt, @function

mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $16, %rsp

    /* Args:
       %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    */
    movq    %rdi, %r12      /* n */
    movq    %rsi, %r13      /* x1 */
    movq    %rdx, %r14      /* x2 */
    movq    %rcx, %r15      /* y_1 */
    movq    %r8,  %r11      /* y_2 */
    /* %r9 = A */

    /* ============ Part 1: x1[i] += sum_j A[i*n+j] * y_1[j] ============ */
    movq    $0, %rbx        /* row index */

.L1_loop:
    cmpq    %r12, %rbx
    jge     .L1_done
    xorpd   %xmm0, %xmm0    /* accumulator for this row */
    movq    $0, %rax        /* j */

.L1_inner:
    cmpq    %r12, %rax
    jge     .L1_inner_done

    /* Compute A[rbx*n + rax] */
    movq    %r12, %rdx
    imulq   %rbx, %rdx
    addq    %rax, %rdx
    leaq    (%r9, %rdx, 8), %rdx
    movsd   (%rdx), %xmm1

    /* Compute y_1[rax] */
    leaq    (%r15, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rax
    jmp     .L1_inner

.L1_inner_done:
    /* x1[rbx] += xmm0 */
    leaq    (%r13, %rbx, 8), %rdx
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    addq    $1, %rbx
    jmp     .L1_loop

.L1_done:
    /* ============ Part 2: x2[i] += sum_j A[j*n+i] * y_2[j] ============ */
    movq    $0, %rbx        /* column index */

.L2_loop:
    cmpq    %r12, %rbx
    jge     .L2_done
    xorpd   %xmm0, %xmm0    /* accumulator for this column */
    movq    $0, %rax        /* j */

.L2_inner:
    cmpq    %r12, %rax
    jge     .L2_inner_done

    /* Compute A[rax*n + rbx] */
    movq    %r12, %rdx
    imulq   %rax, %rdx
    addq    %rbx, %rdx
    leaq    (%r9, %rdx, 8), %rdx
    movsd   (%rdx), %xmm1

    /* Compute y_2[rax] */
    leaq    (%r11, %rax, 8), %rcx
    movsd   (%rcx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %rax
    jmp     .L2_inner

.L2_inner_done:
    /* x2[rbx] += xmm0 */
    leaq    (%r14, %rbx, 8), %rdx
    movsd   (%rdx), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    addq    $1, %rbx
    jmp     .L2_loop

.L2_done:
    addq    $16, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
