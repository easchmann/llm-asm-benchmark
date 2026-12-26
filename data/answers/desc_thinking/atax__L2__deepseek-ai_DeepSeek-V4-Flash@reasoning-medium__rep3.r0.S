/* atax: y = A^T (A x), with tmp as intermediate scratch */
.text
.globl atax
.type atax, @function

atax:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Move arguments to callee-saved registers */
    movq  %rdi, %r12          /* m  */
    movq  %rsi, %r13          /* n  */
    movq  %rdx, %r14          /* A  */
    movq  %rcx, %r15          /* x  */
    movq  %r8,  %rbx          /* y  */
    movq  %r9,  %rbp          /* tmp */

    /* Zero y[0..n-1] */
    xorq  %rcx, %rcx
    movq  %r13, %rax
    shrq  $2, %rax
    testq %rax, %rax
    jz    .zero_y_tail
.zero_y_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rcx,8)
    addq  $4, %rcx
    decq  %rax
    jnz   .zero_y_vec
.zero_y_tail:
    cmpq  %rcx, %r13
    jle   .zero_y_done
.zero_y_tail_loop:
    movq  $0, (%rbx,%rcx,8)
    incq  %rcx
    cmpq  %rcx, %r13
    jg    .zero_y_tail_loop
.zero_y_done:

    /* Main loop over i = 0 ... m-1 */
    xorq  %r8, %r8            /* i = 0 */
    testq %r12, %r12
    jz    .end

.outer_loop:
    /* r9 = &A[i*n] */
    movq  %r8, %rax
    imulq %r13, %rax
    leaq  (%r14,%rax,8), %r9

    /* ---- compute dot = row_i · x ---- */
    vxorpd %ymm0, %ymm0, %ymm0
    xorq  %r10, %r10          /* j = 0 */
    movq  %r13, %rax
    shrq  $2, %rax
    testq %rax, %rax
    jz    .dot_tail

.dot_vec_loop:
    vmovupd (%r9,%r10,8), %ymm1
    vmovupd (%r15,%r10,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm0, %ymm3, %ymm0
    addq  $4, %r10
    decq  %rax
    jnz   .dot_vec_loop

    /* Horizontal sum of the 4 packed doubles */
    vextractf128 $0x1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.dot_tail:
    cmpq  %r10, %r13
    jle   .dot_done
.dot_tail_loop:
    movsd (%r9,%r10,8), %xmm1
    movsd (%r15,%r10,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq  %r10
    cmpq  %r10, %r13
    jg    .dot_tail_loop
.dot_done:
    /* store dot to tmp[i] */
    movq  %r8, %rcx
    movsd %xmm0, (%rbp,%rcx,8)

    /* ---- update y += dot * row_i ---- */
    vbroadcastsd (%rbp,%rcx,8), %ymm3   /* ymm3 = [dot,dot,dot,dot] */
    xorq  %r10, %r10          /* j = 0 */
    movq  %r13, %rax
    shrq  $2, %rax
    testq %rax, %rax
    jz    .update_tail

.update_vec_loop:
    vmovupd (%r9,%r10,8), %ymm1   /* row_i[j] */
    vmovupd (%rbx,%r10,8), %ymm2  /* y[j] */
    vmulpd %ymm1, %ymm3, %ymm4
    vaddpd %ymm2, %ymm4, %ymm2
    vmovupd %ymm2, (%rbx,%r10,8)
    addq  $4, %r10
    decq  %rax
    jnz   .update_vec_loop

.update_tail:
    cmpq  %r10, %r13
    jle   .update_done
    movsd (%rbp,%rcx,8), %xmm4   /* dot scalar */
.update_tail_loop:
    movsd (%r9,%r10,8), %xmm1
    mulsd %xmm4, %xmm1
    addsd (%rbx,%r10,8), %xmm1
    movsd %xmm1, (%rbx,%r10,8)
    incq  %r10
    cmpq  %r10, %r13
    jg    .update_tail_loop
.update_done:

    /* i++ */
    incq  %r8
    cmpq  %r8, %r12
    jg    .outer_loop

.end:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.section .note.GNU-stack,"",@progbits
