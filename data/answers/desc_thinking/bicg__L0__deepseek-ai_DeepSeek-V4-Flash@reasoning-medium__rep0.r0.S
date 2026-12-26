/* bicg.s - x86-64 implementation of bicg with AVX2 */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load r pointer (seventh argument) from stack */
    movq    16(%rbp), %r14          /* r14 = r */

    /* Save m and n */
    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */

    /* vector_count = m / 4 */
    movq    %r12, %r15
    shrq    $2, %r15                /* r15 = floor(m/4) */

    /* Zero the s array (m elements) */
    vxorpd  %xmm0, %xmm0, %xmm0     /* zero ymm0 / xmm0 */
    xorl    %ebx, %ebx              /* i = 0 */
.Lzero_loop:
    cmpq    %r12, %rbx              /* if (i >= m) done */
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rbx,8)    /* s[i] = 0.0 */
    incq    %rbx
    jmp     .Lzero_loop
.Lzero_done:

    /* Outer loop over i = 0 .. n-1 */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter_loop:
    cmpq    %r13, %rbx              /* if (i >= n) done */
    jge     .Louter_done

    /* Row pointer: A + i * m */
    movq    %rbx, %rax
    imulq   %r12, %rax              /* i*m */
    leaq    (%rdx,%rax,8), %r11     /* r11 = &A[i*m] */

    /* Broadcast r[i] to ymm6 */
    vbroadcastsd (%r14,%rbx,8), %ymm6   /* ymm6 = r[i] (4 copies) */

    /* Initialize q accumulator to 0 */
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulation for q */
    vxorpd  %xmm7, %xmm7, %xmm7     /* scalar accumulation for tail */

    /* Inner loop: vector part (4 doubles at a time) */
    movq    %r15, %r10              /* vector_iter = m/4 */
    xorl    %eax, %eax              /* j = 0 */
    testq   %r10, %r10
    je      .Lskip_vec_loop

.Lvec_loop:
    /* Load A[j..j+3] and p[j..j+3] */
    vmovupd (%r11,%rax,8), %ymm1    /* Arow = A[i*m+j] */
    vmovupd (%r9,%rax,8), %ymm2     /* p[j] */

    /* q_acc += A * p */
    vmulpd  %ymm2, %ymm1, %ymm3     /* ymm3 = A * p */
    vaddpd  %ymm3, %ymm0, %ymm0     /* q_acc += A * p */

    /* s[j..j+3] += r[i] * A[j..j+3] */
    vmulpd  %ymm1, %ymm6, %ymm4     /* ymm4 = A * r[i] */
    vmovupd (%rcx,%rax,8), %ymm5    /* s[j] */
    vaddpd  %ymm4, %ymm5, %ymm5     /* s[j] += ... */
    vmovupd %ymm5, (%rcx,%rax,8)    /* store s[j] */

    addq    $4, %rax
    decq    %r10
    jne     .Lvec_loop

.Lskip_vec_loop:
    /* Tail: handle remaining j values */
    cmpq    %r12, %rax              /* if (j >= m) done */
    jge     .Linner_done
.Ltail_loop:
    vmovsd  (%r11,%rax,8), %xmm1    /* A_ij */
    vmovsd  (%r9,%rax,8), %xmm2     /* p[j] */

    /* s[j] += r_i * A_ij */
    vmovsd  (%rcx,%rax,8), %xmm3    /* s[j] */
    vmulsd  %xmm1, %xmm6, %xmm4     /* r_i * A_ij */
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)

    /* q_scalar += A_ij * p[j] */
    vmulsd  %xmm1, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7

    incq    %rax
    cmpq    %r12, %rax
    jl      .Ltail_loop

.Linner_done:
    /* Reduce vector q_acc to scalar and add tail scalar */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 of ymm0 */
    vaddpd  %xmm1, %xmm0, %xmm2     /* xmm2 = low + high (2 sums) */
    vhaddpd %xmm2, %xmm2, %xmm3     /* xmm3[0] = sum of all 4 */
    vaddsd  %xmm7, %xmm3, %xmm4     /* q[i] = total */

    /* Store q[i] */
    vmovsd  %xmm4, (%r8,%rbx,8)

    incq    %rbx
    jmp     .Louter_loop

.Louter_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
