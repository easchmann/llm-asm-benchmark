    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx              /* rbx = n */
    movq    %rdi, %rbp              /* rbp = m */
    movq    %rdx, %r12              /* current A row */
    movq    %rcx, %r13              /* x */
    movq    %r8,  %r14              /* y */
    movq    %r9,  %r15              /* original tmp */
    leaq    0(,%rbx,8), %r10        /* row stride in bytes */
    movq    %rbx, %r11
    andq    $-2, %r11               /* nv = n rounded down to even */
    movq    %rbp, %rdi              /* pass 1 row countdown */

    /* Pass 1: tmp[i] = dot(A[i,*], x). */
.Lpass1_row:
    xorpd   %xmm0, %xmm0            /* two-lane accumulator */
    xorl    %esi, %esi              /* j = 0 */

.Lpass1_vector:
    cmpq    %r11, %rsi
    jge     .Lpass1_reduce
    movupd  (%r12,%rsi,8), %xmm1
    movupd  (%r13,%rsi,8), %xmm2
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $2, %rsi
    jmp     .Lpass1_vector

.Lpass1_reduce:
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    /* At this point j == nv; handle the possible final odd element. */
    cmpq    %rbx, %rsi
    jge     .Lpass1_store
    movsd   (%r12,%rsi,8), %xmm1
    mulsd   (%r13,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

.Lpass1_store:
    movsd   %xmm0, (%r9)
    addq    %r10, %r12
    addq    $8, %r9
    decq    %rdi
    jnz     .Lpass1_row

    /* Initialize every element of y without reading its old contents. */
    xorpd   %xmm0, %xmm0
    xorl    %esi, %esi

.Lzero_y_vector:
    cmpq    %r11, %rsi
    jge     .Lzero_y_tail
    movupd  %xmm0, (%r14,%rsi,8)
    addq    $2, %rsi
    jmp     .Lzero_y_vector

.Lzero_y_tail:
    cmpq    %rbx, %rsi
    jge     .Lpass2_setup
    movsd   %xmm0, (%r14,%rsi,8)

.Lpass2_setup:
    movq    %rdx, %r12              /* restart at A */
    movq    %r15, %r9               /* restart at tmp */
    movq    %rbp, %rdi              /* pass 2 row countdown */

    /* Pass 2: y[*] += tmp[i] * A[i,*]. */
.Lpass2_row:
    movsd   (%r9), %xmm3
    unpcklpd %xmm3, %xmm3           /* broadcast tmp[i] */
    xorl    %esi, %esi

.Lpass2_vector:
    cmpq    %r11, %rsi
    jge     .Lpass2_tail
    movupd  (%r12,%rsi,8), %xmm1
    mulpd   %xmm3, %xmm1
    movupd  (%r14,%rsi,8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%r14,%rsi,8)
    addq    $2, %rsi
    jmp     .Lpass2_vector

.Lpass2_tail:
    cmpq    %rbx, %rsi
    jge     .Lpass2_advance
    movsd   (%r12,%rsi,8), %xmm1
    mulsd   %xmm3, %xmm1
    addsd   (%r14,%rsi,8), %xmm1
    movsd   %xmm1, (%r14,%rsi,8)

.Lpass2_advance:
    addq    %r10, %r12
    addq    $8, %r9
    decq    %rdi
    jnz     .Lpass2_row

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
