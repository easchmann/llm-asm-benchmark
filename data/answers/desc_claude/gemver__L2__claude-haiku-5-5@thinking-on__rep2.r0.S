/* gemver: A = A + u1 v1^T + u2 v2^T; x = x + beta A^T y + z; w = w + alpha A x
 * System V AMD64, GNU as, AT&T syntax. SSE2 only, no calls.
 *
 * Register use:
 *   rdi = n      rsi = A      rdx = u1     rcx = v1
 *   r8  = u2     r9  = v2     r10 = w      r11 = x
 *   rbx = y      rbp = z      r12 = i      r13 = j
 *   r14 = row pointer of A (A + i*n)
 *   xmm0 = alpha xmm1 = beta
 */

    .text
    .globl gemver
    .type gemver, @function

gemver:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* 7th..10th integer arguments are on the stack; after 6 pushes:
       w = 56(%rsp), x = 64(%rsp), y = 72(%rsp), z = 80(%rsp) */
    mov 56(%rsp), %r10
    mov 64(%rsp), %r11
    mov 72(%rsp), %rbx
    mov 80(%rsp), %rbp

    /* ---------------------------------------------------------------
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * --------------------------------------------------------------- */
    xor %r12d, %r12d
.Lr1_outer:
    cmp %rdi, %r12
    jge .Lr1_done

    movsd (%rdx,%r12,8), %xmm2      /* a = u1[i] */
    unpcklpd %xmm2, %xmm2           /* xmm2 = (a, a) */
    movsd (%r8,%r12,8), %xmm3       /* b = u2[i] */
    unpcklpd %xmm3, %xmm3           /* xmm3 = (b, b) */

    mov %r12, %rax
    imul %rdi, %rax
    lea (%rsi,%rax,8), %r14         /* row i of A */

    xor %r13d, %r13d
.Lr1_pack:
    lea 2(%r13), %rax
    cmp %rdi, %rax
    jg .Lr1_tail
    movupd (%rcx,%r13,8), %xmm4     /* v1[j..j+1] */
    mulpd %xmm2, %xmm4              /* a*v1 */
    movupd (%r9,%r13,8), %xmm5      /* v2[j..j+1] */
    mulpd %xmm3, %xmm5              /* b*v2 */
    addpd %xmm5, %xmm4
    movupd (%r14,%r13,8), %xmm6     /* A[i][j..j+1] */
    addpd %xmm4, %xmm6
    movupd %xmm6, (%r14,%r13,8)
    add $2, %r13
    jmp .Lr1_pack

.Lr1_tail:
    cmp %rdi, %r13
    jge .Lr1_next
    movsd (%rcx,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r9,%r13,8), %xmm5
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    movsd (%r14,%r13,8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r14,%r13,8)

.Lr1_next:
    inc %r12
    jmp .Lr1_outer
.Lr1_done:

    /* ---------------------------------------------------------------
     * Step 2a: x[j] += beta * sum_i A[i][j]*y[i]
     * Row-major sweep: for each row i, x += (beta*y[i]) * A[i][:]
     * --------------------------------------------------------------- */
    xor %r12d, %r12d
.Lr2_outer:
    cmp %rdi, %r12
    jge .Lr2_done

    movsd (%rbx,%r12,8), %xmm2      /* y[i] */
    mulsd %xmm1, %xmm2              /* t = beta*y[i] */
    unpcklpd %xmm2, %xmm2           /* xmm2 = (t, t) */

    mov %r12, %rax
    imul %rdi, %rax
    lea (%rsi,%rax,8), %r14         /* row i of A */

    xor %r13d, %r13d
.Lr2_pack:
    lea 2(%r13), %rax
    cmp %rdi, %rax
    jg .Lr2_tail
    movupd (%r14,%r13,8), %xmm4     /* A[i][j..j+1] */
    mulpd %xmm2, %xmm4              /* t*A */
    movupd (%r11,%r13,8), %xmm5     /* x[j..j+1] */
    addpd %xmm4, %xmm5
    movupd %xmm5, (%r11,%r13,8)
    add $2, %r13
    jmp .Lr2_pack

.Lr2_tail:
    cmp %rdi, %r13
    jge .Lr2_next
    movsd (%r14,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r11,%r13,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11,%r13,8)

.Lr2_next:
    inc %r12
    jmp .Lr2_outer
.Lr2_done:

    /* ---------------------------------------------------------------
     * Step 2b: x[j] += z[j]
     * --------------------------------------------------------------- */
    xor %r13d, %r13d
.Lr2b_loop:
    cmp %rdi, %r13
    jge .Lr2b_done
    movsd (%r11,%r13,8), %xmm4
    addsd (%rbp,%r13,8), %xmm4
    movsd %xmm4, (%r11,%r13,8)
    inc %r13
    jmp .Lr2b_loop
.Lr2b_done:

    /* ---------------------------------------------------------------
     * Step 3: w[i] += alpha * sum_j A[i][j]*x[j]
     * --------------------------------------------------------------- */
    xor %r12d, %r12d
.Lr3_outer:
    cmp %rdi, %r12
    jge .Lr3_done

    xorpd %xmm7, %xmm7              /* packed accumulator */

    mov %r12, %rax
    imul %rdi, %rax
    lea (%rsi,%rax,8), %r14         /* row i of A */

    xor %r13d, %r13d
.Lr3_pack:
    lea 2(%r13), %rax
    cmp %rdi, %rax
    jg .Lr3_tail
    movupd (%r14,%r13,8), %xmm4     /* A[i][j..j+1] */
    movupd (%r11,%r13,8), %xmm5     /* x[j..j+1] */
    mulpd %xmm5, %xmm4
    addpd %xmm4, %xmm7
    add $2, %r13
    jmp .Lr3_pack

.Lr3_tail:
    cmp %rdi, %r13
    jge .Lr3_reduce
    movsd (%r14,%r13,8), %xmm4
    mulsd (%r11,%r13,8), %xmm4
    addsd %xmm4, %xmm7

.Lr3_reduce:
    movapd %xmm7, %xmm8
    unpckhpd %xmm8, %xmm8           /* xmm8 low = high lane of xmm7 */
    addsd %xmm8, %xmm7              /* xmm7 low = sum of both lanes */

    mulsd %xmm0, %xmm7              /* alpha * (A x)[i] */
    movsd (%r10,%r12,8), %xmm4      /* w[i] */
    addsd %xmm7, %xmm4
    movsd %xmm4, (%r10,%r12,8)

    inc %r12
    jmp .Lr3_outer
.Lr3_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
