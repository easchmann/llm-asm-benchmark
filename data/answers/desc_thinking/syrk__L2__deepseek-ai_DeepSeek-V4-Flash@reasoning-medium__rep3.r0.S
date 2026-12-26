/* x86-64 AT&T syntax, GNU assembler
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * C = alpha A A^T + beta C (lower triangle only)
 */
    .text
    .globl syrk
    .type syrk, @function
syrk:
    /* Save callee-saved registers */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp           /* allocate space for alpha and beta */

    /* Save alpha and beta on stack */
    movsd   %xmm0, (%rsp)       /* alpha */
    movsd   %xmm1, 8(%rsp)      /* beta */

    /* Move arguments to callee-saved registers */
    mov     %rdi, %r12          /* r12 = n */
    mov     %rsi, %r13          /* r13 = m */
    mov     %rdx, %r14          /* r14 = C */
    mov     %rcx, %r15          /* r15 = A */

    xor     %r8, %r8            /* i = 0 */

.L_outer_i:
    cmp     %r12, %r8
    jge     .L_done

    /* Compute i*m and base pointer for row i of A */
    mov     %r8, %rax
    imul    %r13, %rax
    mov     %rax, %rbx          /* rbx = i*m */
    lea     (%r15,%rbx,8), %r11 /* r11 = &A[i][0] */

    xor     %r9, %r9            /* j = 0 */
.L_inner_j:
    cmp     %r8, %r9
    jg      .L_next_i

    /* Compute j*m and base pointer for row j of A */
    mov     %r9, %rax
    imul    %r13, %rax
    mov     %rax, %rbp          /* rbp = j*m */
    lea     (%r15,%rbp,8), %rcx /* rcx = &A[j][0] */

    /* Compute dot product sum = sum_{k=0}^{m-1} A[i][k] * A[j][k] */
    vxorpd  %ymm0, %ymm0, %ymm0 /* acc = 0 */

    /* If m >= 4, use vector loop */
    mov     %r13, %rax
    cmp     $4, %rax
    jl      .L_skip_vector

    xor     %r10, %r10          /* k = 0 */
    mov     %r13, %rdx
    sub     $4, %rdx            /* rdx = m-4 */

.L_vector_loop:
    vmovupd (%r11,%r10,8), %ymm1   /* 4 doubles from A[i][k..k+3] */
    vmovupd (%rcx,%r10,8), %ymm2   /* 4 doubles from A[j][k..k+3] */
    vmulpd  %ymm2, %ymm1, %ymm1    /* elementwise multiplication */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate */
    add     $4, %r10
    cmp     %r10, %rdx
    jge     .L_vector_loop

    /* Reduce the four partial sums in YMM0 to a scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    jmp     .L_tail_entry

.L_skip_vector:
    xor     %r10, %r10          /* k = 0 */

.L_tail_entry:
    /* Scalar tail loop for remaining k (0 to 3 values) */
    cmp     %r13, %r10
    jge     .L_after_dot

.L_tail_loop:
    movsd   (%r11,%r10,8), %xmm1
    movsd   (%rcx,%r10,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r10
    cmp     %r13, %r10
    jl      .L_tail_loop

.L_after_dot:
    /* xmm0[0] = dot product */

    /* Compute pointer to C[i][j] = C + (i*n + j)*8 */
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r9, %rax
    lea     (%r14,%rax,8), %rax   /* rax = &C[i][j] */

    /* Load alpha and beta */
    movsd   (%rsp), %xmm2         /* alpha */
    movsd   8(%rsp), %xmm3        /* beta */

    /* Load current C[i][j] */
    movsd   (%rax), %xmm4

    /* result = alpha*dot + beta*C[i][j] */
    mulsd   %xmm2, %xmm0          /* alpha * dot */
    mulsd   %xmm3, %xmm4          /* beta * C[i][j] */
    addsd   %xmm4, %xmm0
    movsd   %xmm0, (%rax)         /* store back */

    inc     %r9
    jmp     .L_inner_j

.L_next_i:
    inc     %r8
    jmp     .L_outer_i

.L_done:
    /* Restore stack and registers */
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
