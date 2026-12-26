/* mvt.S - x86-64 implementation of mvt */
.text
.globl mvt
mvt:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
       rdi = n
       rsi = x1
       rdx = x2
       rcx = y_1
       r8  = y_2
       r9  = A
    */

    movq    %rdi, %rbx          /* n */
    leaq    (,%rbx,8), %r12     /* row stride in bytes: n * 8 */
    movq    %rsi, %r13          /* x1 */
    movq    %rdx, %r14          /* x2 */
    movq    %rcx, %r15          /* y_1 */

    /* ------------------------------------------------------------
       Compute x1[i] += sum_j A[i*n+j] * y_1[j]
       ------------------------------------------------------------ */
    xorl    %ebp, %ebp          /* i = 0 */
.Lx1_i_loop:
    cmpq    %rbx, %rbp          /* i >= n ? */
    jge     .Lx1_done

    /* row_ptr = A + i * stride */
    movq    %r9, %rax
    movq    %rbp, %rcx
    imulq   %r12, %rcx
    addq    %rcx, %rax

    xorpd   %xmm0, %xmm0        /* accumulator = 0.0 (two lanes) */

    /* inner loop over j, processing 2 doubles at a time */
    xorl    %esi, %esi          /* j = 0 */
    movq    %rbx, %rdi
    andq    $-2, %rdi           /* even limit = n & ~1 */
.Lx1_j_loop:
    cmpq    %rdi, %rsi
    jge     .Lx1_rem_check

    movupd  (%rax,%rsi,8), %xmm1 /* A[i][j], A[i][j+1] */
    movupd  (%r15,%rsi,8), %xmm2 /* y_1[j], y_1[j+1] */
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $2, %rsi
    jmp     .Lx1_j_loop

.Lx1_rem_check:
    testq   $1, %rbx            /* n odd ? */
    jz      .Lx1_inner_done

    /* scalar remainder for last element */
    movsd   (%rax,%rsi,8), %xmm1
    movsd   (%r15,%rsi,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0        /* accumulate in low lane */

.Lx1_inner_done:
    /* horizontal add: xmm0[0] = xmm0[0] + xmm0[1] */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    /* x1[i] += sum */
    movsd   (%r13,%rbp,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rbp,8)

    incq    %rbp
    jmp     .Lx1_i_loop
.Lx1_done:

    /* ------------------------------------------------------------
       Compute x2[i] += sum_j A[j*n+i] * y_2[j]
       ------------------------------------------------------------ */
    xorl    %ebp, %ebp          /* j = 0 */
.Lx2_j_loop:
    cmpq    %rbx, %rbp
    jge     .Lx2_done

    /* y2[j] -> both lanes of xmm0 */
    movsd   (%r8,%rbp,8), %xmm0
    movapd  %xmm0, %xmm1
    unpcklpd %xmm1, %xmm0       /* xmm0 = (y2[j], y2[j]) */

    /* row_ptr = A + j * stride */
    movq    %r9, %rax
    movq    %rbp, %rcx
    imulq   %r12, %rcx
    addq    %rcx, %rax

    /* inner loop over i, processing 2 doubles at a time */
    xorl    %esi, %esi          /* i = 0 */
    movq    %rbx, %rdi
    andq    $-2, %rdi           /* even limit */
.Lx2_i_loop:
    cmpq    %rdi, %rsi
    jge     .Lx2_rem_check

    movupd  (%rax,%rsi,8), %xmm1 /* A[j][i], A[j][i+1] */
    mulpd   %xmm0, %xmm1        /* scale by y2[j] */
    movupd  (%r14,%rsi,8), %xmm2 /* x2[i], x2[i+1] */
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%r14,%rsi,8)
    addq    $2, %rsi
    jmp     .Lx2_i_loop

.Lx2_rem_check:
    testq   $1, %rbx            /* n odd ? */
    jz      .Lx2_i_done

    /* scalar remainder for last element */
    movsd   (%rax,%rsi,8), %xmm1
    mulsd   %xmm0, %xmm1        /* A[j][i] * y2[j] */
    movsd   (%r14,%rsi,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r14,%rsi,8)

.Lx2_i_done:
    incq    %rbp
    jmp     .Lx2_j_loop
.Lx2_done:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
