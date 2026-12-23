    .text
    .globl syrk
    .type syrk, @function
syrk:
    /*
     * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
     * %rdi=n, %rsi=m, %xmm0=alpha, %xmm1=beta, %rdx=C, %rcx=A
     * C: n×n row-major, A: n×m row-major. Update lower triangle (j<=i).
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %rbx          /* rbx = n */
    movq    %rsi, %r12          /* r12 = m */
    movapd  %xmm0, %xmm2        /* xmm2 = alpha */
    movapd  %xmm1, %xmm3        /* xmm3 = beta */
    movq    %rdx, %r8           /* r8 = C */
    movq    %rcx, %r9           /* r9 = A */

    movq    $0, %r10            /* r10 = i */

.Lsyrk_i:
    cmpq    %r10, %rbx
    jge     .Lsyrk_done

    movq    $0, %r11            /* r11 = j */

.Lsyrk_j:
    cmpq    %r11, %r10
    jg      .Lsyrk_next_i

    /* Compute dot = sum_{k=0}^{m-1} A[i*m+k] * A[j*m+k] */
    /* Pointers: A_i = A + i*m, A_j = A + j*m */
    imulq   %r12, %r10
    addq    %r9, %r13           /* r13 = &A[i][0] */
    imulq   %r12, %r11
    addq    %r9, %r14           /* r14 = &A[j][0] */

    /* Scalar dot product */
    movq    $0, %r15            /* r15 = k */
    xorpd   %xmm4, %xmm4        /* accumulator */

.Ldot:
    cmpq    %r12, %r15
    jge     .Ldot_end

    /* Load A[i*m + k] and A[j*m + k] */
    movq    %r15, %rax
    salq    $3, %rax            /* rax = k*8 */
    movsd   (%r13, %rax), %xmm5
    movsd   (%r14, %rax), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm4

    addq    $1, %r15
    jmp     .Ldot

.Ldot_end:
    /* xmm4 = dot product */

    /* Update C[i*n + j] = beta * C[i*n + j] + alpha * dot */
    imulq   %rbx, %r10
    addq    %r11, %r10
    salq    $3, %r10            /* r10 = (i*n + j) * 8 */
    leaq    (%r8, %r10), %r10   /* r10 = &C[i*n + j] */

    movsd   (%r10), %xmm5
    mulsd   %xmm3, %xmm5        /* beta * C[i*n+j] */
    mulsd   %xmm2, %xmm4        /* alpha * dot */
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r10)

    addq    $1, %r11
    jmp     .Lsyrk_j

.Lsyrk_next_i:
    addq    $1, %r10
    jmp     .Lsyrk_i

.Lsyrk_done:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
