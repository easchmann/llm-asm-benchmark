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

    /* r is at original [rsp+8]. After 7 pushes (rbp + 6), it's at [rsp+8+56] = [rsp+64] */
    movq 64(%rsp), %r15     /* r15 = r */

    /* rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p */
    movq %rdi, %r12         /* r12 = m */
    movq %rsi, %r13         /* r13 = n */
    movq %rcx, %rbx         /* rbx = s (save s pointer) */

    /* Zero s[0..m-1] */
    xorpd %xmm0, %xmm0
    movq %r12, %rax
zero_s:
    testq %rax, %rax
    jle zero_s_done
    movlpd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rax
    jmp zero_s
zero_s_done:

    /* Main loop over rows i = 0..n-1 */
    xorq %r14, %r14         /* r14 = i */
row_loop:
    cmpq %r13, %r14
    jge row_loop_done

    /* row_ptr = A + i*m */
    movq %r14, %rax
    imulq %r12, %rax
    addq %rdx, %rax         /* rax = &A[i][0] */

    /* q[i] = sum_j A[i][j] * p[j] */
    xorpd %xmm0, %xmm0
    movq %r12, %rcx         /* rcx = m */
    movq %rax, %r11         /* r11 = row ptr */
    movq %r9, %r10          /* r10 = p ptr */
dot_prod:
    testq %rcx, %rcx
    jle dot_prod_done
    movlpd (%r11), %xmm1
    movlpd (%r10), %xmm2
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $8, %r11
    addq $8, %r10
    decq %rcx
    jmp dot_prod
dot_prod_done:

    /* q[i] = low double of xmm0 */
    movq %r14, %rax
    salq $3, %rax
    addq %r8, %rax
    movlpd %xmm0, (%rax)

    /* s[j] += r[i] * A[i][j] */
    /* r[i] */
    movq %r14, %rax
    salq $3, %rax
    addq %r15, %rax
    movlpd (%rax), %xmm1    /* xmm1 = r[i] */

    /* Re-derive row pointer */
    movq %r14, %rax
    imulq %r12, %rax
    addq %rdx, %rax         /* rax = &A[i][0] */

    /* Update s in place: s starts at rbx - m*8... no, rbx was advanced */
    /* We need the original s pointer. rbx was advanced during zeroing. */
    /* Let me compute s_base = rbx - m*8 */
    movq %r12, %rax
    salq $3, %rax
    subq %rax, %rbx         /* rbx = original s pointer */

    /* s[j] += r[i] * A[i][j] for j=0..m-1 */
    movq %r12, %rcx         /* rcx = m */
    movq %rax, %r10         /* r10 = row ptr (wait, rax was used) */
    /* Let me redo */
    movq %r14, %r10
    imulq %r12, %r10
    addq %rdx, %r10         /* r10 = row ptr */
    movq %rbx, %r11         /* r11 = s ptr */
update_s:
    testq %rcx, %rcx
    jle update_s_done
    movlpd (%r10), %xmm2    /* A[i][j] */
    mulpd %xmm1, %xmm2      /* r[i] * A[i][j] */
    movlpd (%r11), %xmm3
    addpd %xmm2, %xmm3
    movlpd %xmm3, (%r11)
    addq $8, %r10
    addq $8, %r11
    decq %rcx
    jmp update_s
update_s_done:

    incq %r14
    jmp row_loop
row_loop_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
