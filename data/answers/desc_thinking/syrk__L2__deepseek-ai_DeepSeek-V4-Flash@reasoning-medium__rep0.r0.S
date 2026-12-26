/* x86-64 assembly implementation of void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
   Computes C = alpha * A * A^T + beta * C on the lower triangle (j <= i) of C.
   C and A are row-major. */

    .text
    .globl syrk
    .type syrk, @function

syrk:
    /* Save callee-saved registers that we will use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Store alpha and beta on stack so we can clobber xmm0/xmm1 later */
    subq    $32, %rsp           /* allocate 32 bytes, enough for alpha, beta, and alignment */
    movsd   %xmm0, 0(%rsp)      /* alpha */
    movsd   %xmm1, 8(%rsp)      /* beta */

    /* Move arguments to non‑volatile registers */
    movq    %rdi, %r8           /* r8  = n */
    movq    %rsi, %r9           /* r9  = m */
    movq    %rdx, %r10          /* r10 = C */
    movq    %rcx, %r11          /* r11 = A */

    /* Compute row strides in bytes */
    movq    %r9, %rax
    shlq    $3, %rax            /* rowA = m * 8 */
    movq    %rax, %r12
    movq    %r8, %rax
    shlq    $3, %rax            /* rowC = n * 8 */
    movq    %rax, %r13

    /* Outer loop over i (rows of A and C) */
    xorq    %r14, %r14          /* i = 0 */
.Li_loop:
    cmpq    %r8, %r14
    jge     .Ldone

    /* Pointer to row i of A: A + i*rowA */
    movq    %r11, %r15
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %rax, %r15          /* r15 = A + i*rowA */

    /* Loop over j from 0 to i (only lower triangle) */
    xorq    %rbx, %rbx          /* j = 0 */
.Lj_loop:
    cmpq    %r14, %rbx
    jg      .Lj_end

    /* Initialize accumulator sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Pointer to row j of A: A + j*rowA */
    movq    %r11, %rcx
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rax, %rcx          /* rcx = A + j*rowA */

    /* Inner loop over k (dot product) */
    xorq    %rdx, %rdx          /* k = 0 */
.Lk_loop:
    cmpq    %r9, %rdx
    jge     .Lk_end

    movsd   (%r15,%rdx,8), %xmm1   /* a_ik */
    movsd   (%rcx,%rdx,8), %xmm2   /* a_jk */
    mulsd   %xmm1, %xmm2           /* a_ik * a_jk */
    addsd   %xmm2, %xmm0           /* sum += product */
    incq    %rdx
    jmp     .Lk_loop
.Lk_end:

    /* Load alpha, compute alpha*sum */
    movsd   0(%rsp), %xmm1
    mulsd   %xmm0, %xmm1           /* alpha*sum */

    /* Address of C[i][j] = C + i*rowC + j*8 */
    movq    %r10, %rax
    movq    %r14, %rdx
    imulq   %r13, %rdx             /* i*rowC */
    addq    %rdx, %rax
    movq    %rbx, %rdx
    shlq    $3, %rdx               /* j*8 */
    addq    %rdx, %rax             /* rax = &C[i][j] */

    /* Load current C[i][j] and compute beta*C[i][j] */
    movsd   (%rax), %xmm2
    movsd   8(%rsp), %xmm3
    mulsd   %xmm2, %xmm3           /* beta * C[i][j] */

    /* C[i][j] = alpha*sum + beta*C[i][j] */
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rax)

    /* Next j */
    incq    %rbx
    jmp     .Lj_loop
.Lj_end:

    /* Next i */
    incq    %r14
    jmp     .Li_loop

.Ldone:
    /* Restore stack and callee‑saved registers */
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
