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
    pushq %r11

    /*
     * Stack layout after pushes:
     * [rsp+0]  = r11
     * [rsp+8]  = r15
     * [rsp+16] = r14
     * [rsp+24] = r13
     * [rsp+32] = r12
     * [rsp+40] = rbx
     * [rsp+48] = rbp
     * [rsp+56] = return address
     * [rsp+64] = arg6 (r)
     * [rsp+72] = arg5 (p)
     * [rsp+80] = arg4 (q)
     * [rsp+88] = arg3 (s)
     * [rsp+96] = arg2 (n)
     * [rsp+104] = arg1 (m)
     *
     * Original args (System V):
     * rdi = m
     * rsi = n
     * rdx = A
     * rcx = s
     * r8  = q
     * r9  = p
     * [rsp+8+7*8] = r  (after one push, original [rsp+8])
     *
     * Wait, let me reconsider. The call convention passes:
     * arg1: rdi
     * arg2: rsi
     * arg3: rdx
     * arg4: rcx
     * arg5: r8
     * arg6: r9
     * arg7: [rsp] (first stack arg)
     * arg8: [rsp+8] (second stack arg)
     *
     * So bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
     * m = rdi
     * n = rsi
     * A = rdx
     * s = rcx
     * q = r8
     * p = r9
     * r = [rsp] (before any pushes)
     *
     * After pushing rbp, rbx, r12, r13, r14, r15, r11 (7 pushes):
     * r is at [rsp + 7*8 + 0] = [rsp + 56]? No.
     *
     * Before function entry, [rsp] points to the first stack argument, which is r.
     * So at function entry, r = [rsp].
     * After 7 pushes, rsp has decreased by 56.
     * So r is at [rsp + 56].
     *
     * Wait, the return address is at [rsp] before any pushes. After 7 pushes, return address is at [rsp+56].
     * And r is at [rsp] originally, which after 7 pushes is at [rsp+56]? No.
     *
     * Let me think again. At function entry (before any pushes):
     * [rsp] = return address
     * [rsp+8] = r (arg7)
     *
     * After 7 pushes, rsp is at original_rsp - 56.
     * So:
     * [new_rsp + 0] = r11 (pushed)
     * [new_rsp + 8] = r15 (pushed)
     * [new_rsp + 16] = r14 (pushed)
     * [new_rsp + 24] = r13 (pushed)
     * [new_rsp + 32] = r12 (pushed)
     * [new_rsp + 40] = rbx (pushed)
     * [new_rsp + 48] = rbp (pushed)
     * [new_rsp + 56] = return address
     * [new_rsp + 64] = r
     *
     * So r is at [rsp+64].
     */
    movq %rdi, %r12         /* r12 = m */
    movq %rsi, %r13         /* r13 = n */
    movq %rdx, %r11         /* r11 = A */
    movq %rcx, %rbx         /* rbx = s */
    movq %r8, %r14          /* r14 = q */
    movq %r9, %r15          /* r15 = p */
    movq 64(%rsp), %r10     /* r10 = r */

    /* Zero s[0..m-1] */
    movq %r12, %rax
    xorpd %xmm0, %xmm0
    movq %rbx, %r9          /* r9 = pointer for zeroing s */
zero_s_loop:
    testq %rax, %rax
    jle zero_s_done
    movlpd %xmm0, (%r9)
    addq $8, %r9
    decq %rax
    jmp zero_s_loop
zero_s_done:

    /* Main loop over rows i = 0..n-1 */
    xorq %r8, %r8           /* r8 = i */
row_loop:
    cmpq %r13, %r8
    jge row_loop_done

    /* Compute row pointer: &A[i*m] */
    movq %r8, %rax
    imulq %r12, %rax
    addq %r11, %rax         /* rax = &A[i][0] */

    /* q[i] = sum_j A[i][j] * p[j] */
    xorpd %xmm0, %xmm0
    movq %r12, %rcx         /* rcx = j counter */
    movq %rax, %r9          /* r9 = row ptr for dot product */
    movq %r15, %r10         /* r10 = p ptr for dot product */
    movq %r11, %rbx         /* save A, we'll use rbx for row in dot? No, we need A for later. Let's use different regs. */
    /* Let me reorganize: r11 = A (base), r12 = m, r13 = n, rbx = s (base), r14 = q (base), r15 = p (base), r10 = r (base) */
    /* For dot product: use r9 = A row, r10 = p */
    /* Wait, I just used r10 for r. Let me use %rax for row, and use %rcx for j */
    /* r9 = &A[i][0], r10 = p, r11 = A (keep A in r11) */
    /* Actually, let me use: rax = &A[i][0], rcx = j, rsi = p (but rsi is n... no, r13=n, r15=p) */
    /* Let me use: rsi = p, rdi = &A[i][0] */
    /* But rdi and rsi are not callee-saved. Let me use r10 for p and r9 for row */
    /* r10 was r. Let me reassign: r10 = r (base pointer to r array) */
    /* For dot product: I need p and row. Let me use %r15 for p, and compute row separately */
    movq %r15, %r10         /* r10 = p (overwriting r base temporarily, we have r in r10... conflict!) */

    /* Let me be more careful with register allocation:
     * r12 = m (callee-saved)
     * r13 = n (callee-saved)
     * r11 = A (callee-saved)
     * rbx = s (callee-saved)
     * r14 = q (callee-saved)
     * r15 = p (callee-saved)
     * r10 = r (callee-saved, we saved it)
     *
     * For the inner loops, I'll use rax, rcx, rdx, rsi, rdi, r8, r9, r10 as needed,
     * but I need to preserve r10 = r across row iterations.
     */
    /* Let me reload r10 each time it's needed, or save/restore. */
    /* Actually, let me just use a local variable on stack or be careful. */

    /* Reset: r10 should be r base. Let me reload it. */
    movq 64(%rsp), %r10     /* r10 = r (base) */

    /* Now for dot product:
     * row_ptr = rax (already computed)
     * p_ptr = r15
     * j from 0 to m-1
     */
    xorpd %xmm0, %xmm0
    movq %r12, %rcx
    movq %rax, %r9          /* r9 = row ptr */
    movq %r15, %r8          /* r8 = p ptr */
dot_prod_loop:
    testq %rcx, %rcx
    jle dot_prod_done
    movlpd (%r9), %xmm1
    movlpd (%r8), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $8, %r9
    addq $8, %r8
    decq %rcx
    jmp dot_prod_loop
dot_prod_done:

    /* Store q[i] = xmm0[0] */
    movq %r8, %rax          /* r8 was p ptr, advance by m*8. We need i*8 + q */
    /* Actually, we need to compute q + i*8. Let's use the loop index. */
    /* We're in row_loop with r8 being used. Let me use a different approach. */
    /* Save i somewhere. Let me use %rbp for i, since we pushed rbp. */
    /* Actually, let me restructure: use %rbp as the row index i. */
    movq %r8, %rbp          /* rbp = i (row index) */

    movq %rbp, %rax
    salq $3, %rax
    addq %r14, %rax
    movlpd %xmm0, (%rax)    /* q[i] = sum */

    /* Now compute s[j] += r[i] * A[i][j] for j = 0..m-1 */
    /* Load r[i] */
    movq %rbp, %rax
    salq $3, %rax
    addq %r10, %rax
    movlpd (%rax), %xmm1    /* xmm1 = r[i] */

    /* Now iterate j from 0 to m-1:
     * s[j] += r[i] * A[i][j]
     * s base = rbx
     * A row = we need &A[i*m]. Let me recompute.
     */
    movq %rbp, %rax
    imulq %r12, %rax
    addq %r11, %rax         /* rax = &A[i][0] */
    movq %rbx, %r9          /* r9 = s ptr */
    movq %r12, %rcx         /* rcx = m */
update_s_loop:
    testq %rcx, %rcx
    jle update_s_done
    movlpd (%rax), %xmm2    /* A[i][j] */
    mulpd %xmm1, %xmm2      /* r[i] * A[i][j] */
    movlpd (%r9), %xmm3
    addpd %xmm2, %xmm3
    movlpd %xmm3, (%r9)
    addq $8, %rax
    addq $8, %r9
    decq %rcx
    jmp update_s_loop
update_s_done:

    incq %rbp
    cmpq %r13, %rbp
    jle row_loop
row_loop_done:

    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
