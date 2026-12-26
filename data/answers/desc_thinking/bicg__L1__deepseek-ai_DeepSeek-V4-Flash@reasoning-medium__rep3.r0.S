/* bicg: implement the bicg kernel */
    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments (System V): 
       rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 
       r is at 16(%rbp) after saving rbp and 5 callee-saved registers. */
    movq    %rdi, %rbx            /* m */
    movq    %rsi, %r12            /* n */
    movq    %rdx, %r13            /* A */
    movq    %rcx, %r14            /* s */
    movq    16(%rbp), %r10        /* r */

    /* zero s[0..m-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d          /* j = 0 */
    movq    %rbx, %rcx
    andq    $-4, %rcx             /* vector_end = m rounded down to multiple of 4 */
    testq   %rcx, %rcx
    jz      .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%r14,%r11,8)
    addq    $4, %r11
    cmpq    %r11, %rcx
    jg      .Lzero_vec

.Lzero_tail:
    cmpq    %r11, %rbx
    jle     .Lzero_done

.Lzero_tail_loop:
    movsd   %xmm0, (%r14,%r11,8)
    incq    %r11
    cmpq    %r11, %rbx
    jg      .Lzero_tail_loop

.Lzero_done:

    /* outer loop over rows */
    xorl    %r15d, %r15d          /* i = 0 */
    testq   %r12, %r12
    jz      .Ldone

.Lrow_loop:
    cmpq    %r12, %r15            /* if i >= n */
    jge     .Ldone

    /* broadcast r[i] */
    vbroadcastsd (%r10,%r15,8), %ymm2

    /* row_base = A + i*m*8 */
    movq    %r13, %rdi
    movq    %r15, %rax
    imulq   %rbx, %rax
    leaq    (%rdi,%rax,8), %rdi

    /* q_sum = 0 (scalar for tail) */
    vxorpd  %xmm6, %xmm6, %xmm6

    /* vector loop if m has at least 4 elements */
    movq    %rbx, %rcx
    andq    $-4, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_tail_start

    /* q accumulator vector = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %r11d, %r11d          /* j = 0 */

.Lcol_vec:
    /* load A[i][j..j+3] */
    vmovupd (%rdi,%r11,8), %ymm0
    /* load p[j..j+3] */
    vmovupd (%r9,%r11,8), %ymm3
    /* q += A * p */
    vfmadd231pd %ymm0, %ymm3, %ymm1

    /* s[j..j+3] += A * r_i */
    vmovupd (%r14,%r11,8), %ymm4
    vfmadd231pd %ymm0, %ymm2, %ymm4
    vmovupd %ymm4, (%r14,%r11,8)

    addq    $4, %r11
    cmpq    %r11, %rcx
    jg      .Lcol_vec

    /* reduce ymm1 (4 doubles) to a scalar in xmm6 */
    vextractf128 $1, %ymm1, %xmm5
    vaddpd  %xmm5, %xmm1, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6

.Lrow_tail_start:
    /* scalar tail for remaining columns (if any) */
    movq    %rcx, %r11            /* j = vector_end */

.Lcol_tail:
    cmpq    %r11, %rbx
    jle     .Lrow_done

    /* a = A[i][j] */
    vmovsd  (%rdi,%r11,8), %xmm0
    /* q += a * p[j] */
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6

    /* s[j] += r_i * a */
    vmovsd  (%r14,%r11,8), %xmm4
    vfmadd231sd %xmm0, %xmm2, %xmm4
    vmovsd  %xmm4, (%r14,%r11,8)

    incq    %r11
    jmp     .Lcol_tail

.Lrow_done:
    /* store q[i] */
    vmovsd  %xmm6, (%r8,%r15,8)

    incq    %r15
    jmp     .Lrow_loop

.Ldone:
    /* restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
