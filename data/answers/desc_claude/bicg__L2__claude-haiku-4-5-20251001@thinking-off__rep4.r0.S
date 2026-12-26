/* x86-64 assembly implementation of bicg function */
/* void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r) */

.section .text
.globl bicg
.type bicg, @function

bicg:
    /* Arguments (System V x86-64 calling convention):
     * rdi = m (number of columns in A)
     * rsi = n (number of rows in A)
     * rdx = A (pointer to matrix, n x m, row-major)
     * rcx = s (pointer to output vector of length m)
     * r8  = q (pointer to output vector of length n)
     * r9  = p (pointer to input vector of length m)
     * rsp + 8 = r (pointer to input vector of length n)
     */

    /* Save callee-saved registers */
    push %rbp
    mov %rsp, %rbp
    sub $0x40, %rsp  /* Allocate space for local variables */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Load r from stack argument */
    mov 0x58(%rbp), %rax  /* rax = r */

    /* Move arguments to preserved registers for later use */
    mov %rdi, %r12  /* r12 = m */
    mov %rsi, %r13  /* r13 = n */
    mov %rdx, %r14  /* r14 = A */
    mov %rcx, %r15  /* r15 = s */
    mov %r8, %rbx   /* rbx = q */
    mov %r9, %r10   /* r10 = p */
    /* rax already has r */

    /* ===== Compute s = A^T * r ===== */
    /* For each column j of A (0 to m-1):
     *   s[j] = sum over i (A[i*m + j] * r[i]) */

    xor %r8, %r8    /* r8 = j (column index) */
.L_s_col_loop:
    cmp %r12, %r8
    jge .L_s_done

    /* Initialize accumulator for s[j] */
    xorpd %xmm0, %xmm0  /* xmm0 = 0.0 */

    /* Loop over rows i of A */
    xor %r9, %r9    /* r9 = i (row index) */
.L_s_row_loop:
    cmp %r13, %r9
    jge .L_s_next_col

    /* Load A[i*m + j] */
    mov %r9, %rcx
    imul %r12, %rcx      /* rcx = i * m */
    add %r8, %rcx        /* rcx = i * m + j */
    movsd (%r14, %rcx, 8), %xmm1  /* xmm1 = A[i*m + j] */

    /* Load r[i] */
    movsd (%rax, %r9, 8), %xmm2  /* xmm2 = r[i] */

    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r9
    jmp .L_s_row_loop

.L_s_next_col:
    /* Store s[j] = xmm0 */
    movsd %xmm0, (%r15, %r8, 8)

    inc %r8
    jmp .L_s_col_loop

.L_s_done:

    /* ===== Compute q = A * p ===== */
    /* For each row i of A (0 to n-1):
     *   q[i] = sum over j (A[i*m + j] * p[j]) */

    xor %r8, %r8    /* r8 = i (row index) */
.L_q_row_loop:
    cmp %r13, %r8
    jge .L_q_done

    /* Initialize accumulator for q[i] */
    xorpd %xmm0, %xmm0  /* xmm0 = 0.0 */

    /* Loop over columns j of A */
    xor %r9, %r9    /* r9 = j (column index) */
.L_q_col_loop:
    cmp %r12, %r9
    jge .L_q_next_row

    /* Load A[i*m + j] */
    mov %r8, %rcx
    imul %r12, %rcx      /* rcx = i * m */
    add %r9, %rcx        /* rcx = i * m + j */
    movsd (%r14, %rcx, 8), %xmm1  /* xmm1 = A[i*m + j] */

    /* Load p[j] */
    movsd (%r10, %r9, 8), %xmm2  /* xmm2 = p[j] */

    /* Multiply and accumulate */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %r9
    jmp .L_q_col_loop

.L_q_next_row:
    /* Store q[i] = xmm0 */
    movsd %xmm0, (%rbx, %r8, 8)

    inc %r8
    jmp .L_q_row_loop

.L_q_done:

    /* Restore registers and exit */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret
