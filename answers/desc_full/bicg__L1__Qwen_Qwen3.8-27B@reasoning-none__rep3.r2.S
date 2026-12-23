    .section .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /*
     * Stack layout after pushes:
     * [rsp+0]  = r15
     * [rsp+8]  = r14
     * [rsp+16] = r13
     * [rsp+24] = r12
     * [rsp+32] = rbx
     * [rsp+40] = rbp
     * [rsp+48] = return address
     * [rsp+56] = r (arg7, the 7th argument)
     *
     * System V calling convention for:
     * bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
     * arg1 (m)   = rdi
     * arg2 (n)   = rsi
     * arg3 (A)   = rdx
     * arg4 (s)   = rcx
     * arg5 (q)   = r8
     * arg6 (p)   = r9
     * arg7 (r)   = [rsp+8] at function entry (after the return address)
     *
     * After 6 pushes (48 bytes), r is at [rsp + 48 + 8] = [rsp + 56]
     */

    /* Save arguments to callee-saved registers */
    movq %rdi, %r12         /* r12 = m */
    movq %rsi, %r13         /* r13 = n */
    movq %rdx, %rbx         /* rbx = A (base pointer) */
    movq %rcx, %r14         /* r14 = s (base pointer) */
    movq %r8,  %r15         /* r15 = q (base pointer) */
    movq %r9,  %r11         /* r11 = p (base pointer) */
    movq 56(%rsp), %r10     /* r10 = r (base pointer) */

    /* Zero s[0..m-1] */
    movq %r14, %rdi         /* rdi = s pointer */
    xorq %rcx, %rcx         /* rcx = j index */
    cmpq %r12, %rcx
    je zero_s_done
    /* Use a simple loop to zero each element */
    xorpd %xmm0, %xmm0
zero_s_loop:
    movlpd %xmm0, (%rdi)
    addq $8, %rdi
    incq %rcx
    cmpq %r12, %rcx
    jne zero_s_loop
zero_s_done:

    /* Main loop over rows i = 0..n-1 */
    xorq %rdi, %rdi         /* rdi = i (row index) */
    cmpq %r13, %rdi
    jge row_loop_done

row_loop:
    /* Compute row pointer: &A[i*m] */
    movq %rdi, %rax
    imulq %r12, %rax        /* rax = i * m */
    shlq $3, %rax           /* rax = i * m * 8 (byte offset) */
    addq %rbx, %rax         /* rax = &A[i][0] */

    /* q[i] = sum_j A[i][j] * p[j] */
    xorpd %xmm0, %xmm0      /* xmm0 = accumulator for dot product */
    movq %rax, %rsi         /* rsi = pointer to A[i][j] */
    movq %r11, %r8          /* r8 = pointer to p[j] */
    movq %r12, %rcx         /* rcx = j counter */
    testq %rcx, %rcx
    jle dot_prod_done

dot_prod_loop:
    movlpd (%rsi), %xmm1
    movlpd (%r8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %r8
    decq %rcx
    jg dot_prod_loop
dot_prod_done:

    /* Store q[i] = xmm0 */
    movq %rdi, %rax
    shlq $3, %rax           /* rax = i * 8 */
    addq %r15, %rax         /* rax = &q[i] */
    movlpd %xmm0, (%rax)

    /* Load r[i] */
    movq %rdi, %rax
    shlq $3, %rax           /* rax = i * 8 */
    addq %r10, %rax         /* rax = &r[i] */
    movlpd (%rax), %xmm1    /* xmm1 = r[i] */

    /* Now iterate j from 0 to m-1:
     * s[j] += r[i] * A[i][j]
     * s base = r14
     * A row = rax from before (but we overwrote it, so recompute)
     */
    movq %rdi, %rax
    imulq %r12, %rax
    shlq $3, %rax           /* rax = i * m * 8 */
    addq %rbx, %rax         /* rax = &A[i][0] */
    movq %r14, %rsi         /* rsi = s pointer */
    movq %r12, %rcx         /* rcx = m */
    testq %rcx, %rcx
    jle update_s_done

update_s_loop:
    movlpd (%rax), %xmm2    /* A[i][j] */
    mulpd %xmm1, %xmm2      /* r[i] * A[i][j] */
    movlpd (%rsi), %xmm3
    addpd %xmm2, %xmm3
    movlpd %xmm3, (%rsi)
    addq $8, %rax
    addq $8, %rsi
    decq %rcx
    jg update_s_loop
update_s_done:

    incq %rdi
    cmpq %r13, %rdi
    jle row_loop

row_loop_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
