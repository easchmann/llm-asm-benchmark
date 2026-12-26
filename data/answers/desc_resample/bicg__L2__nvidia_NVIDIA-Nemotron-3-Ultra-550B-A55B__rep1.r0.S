.globl bicg
.type bicg, @function
bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp+56]=r */
    movq    %rdi, %rbx            /* m */
    movq    %rsi, %rbp            /* n */
    movq    %rdx, %r12            /* A */
    movq    %rcx, %r13            /* s */
    movq    %r8,  %r14            /* q */
    movq    %r9,  %r15            /* p */
    movq    56(%rsp), %r10        /* r */

    /* row_stride = m * 8 */
    movq    %rbx, %r11
    salq    $3, %r11              /* r11 = m*8 */
    movq    %r12, %r8             /* base_A = A */

    /* Zero s (m elements) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.zero_s_vec:
    cmpq    %rbx, %rax
    jge     .zero_s_scalar
    leaq    4(%rax), %rdx
    cmpq    %rbx, %rdx
    jg      .zero_s_scalar
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .zero_s_vec
.zero_s_scalar:
    cmpq    %rbx, %rax
    jge     .zero_s_done
    vmovsd  %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .zero_s_scalar
.zero_s_done:

    /* Zero q (n elements) */
    xorq    %rax, %rax
.zero_q_vec:
    cmpq    %rbp, %rax
    jge     .zero_q_scalar
    leaq    4(%rax), %rdx
    cmpq    %rbp, %rdx
    jg      .zero_q_scalar
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .zero_q_vec
.zero_q_scalar:
    cmpq    %rbp, %rax
    jge     .zero_q_done
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .zero_q_scalar
.zero_q_done:

    /* Main loop over rows i = 0..n-1 */
    xorq    %rax, %rax            /* i = 0 */
.outer_loop:
    cmpq    %rbp, %rax
    jge     .outer_done

    /* Load r[i] and broadcast */
    vmovsd  (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = r_i */

    vxorpd  %ymm2, %ymm2, %ymm2   /* vector accumulator for q_i */
    vxorpd  %xmm6, %xmm6, %xmm6   /* scalar accumulator for q_i remainder */

    xorq    %rcx, %rcx            /* j = 0 */
.inner_loop_vec:
    cmpq    %rbx, %rcx
    jge     .inner_loop_scalar
    leaq    4(%rcx), %rdx
    cmpq    %rbx, %rdx
    jg      .inner_loop_scalar

    /* Load A[i*m + j] (4 doubles) */
    vmovupd (%r8,%rcx,8), %ymm3
    /* Load s[j] */
    vmovupd (%r13,%rcx,8), %ymm4
    /* s[j] += A * r_i */
    vmulpd  %ymm1, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)

    /* Load p[j] */
    vmovupd (%r15,%rcx,8), %ymm5
    /* q_i += A * p[j] */
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    addq    $4, %rcx
    jmp     .inner_loop_vec

.inner_loop_scalar:
    cmpq    %rbx, %rcx
    jge     .horizontal_sum
    /* Scalar remainder */
    vmovsd  (%r8,%rcx,8), %xmm3       /* A_ij */
    vmovsd  (%r13,%rcx,8), %xmm4      /* s_j */
    vmulsd  %xmm1, %xmm3, %xmm5       /* A_ij * r_i */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)      /* store s_j */

    vmovsd  (%r15,%rcx,8), %xmm5      /* p_j */
    vmulsd  %xmm3, %xmm5, %xmm5       /* A_ij * p_j */
    vaddsd  %xmm5, %xmm6, %xmm6       /* accumulate q_i scalar */

    incq    %rcx
    jmp     .inner_loop_scalar

.horizontal_sum:
    /* Horizontal sum of ymm2 (4 doubles) */
    vextractf128 $1, %ymm2, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2       /* xmm2 = low+high */
    vhaddpd %xmm2, %xmm2, %xmm2       /* xmm2[0] = sum of two, xmm2[1] = same */
    /* Add scalar remainder */
    vaddsd  %xmm6, %xmm2, %xmm2
    /* Store q[i] */
    vmovsd  %xmm2, (%r14,%rax,8)

    /* Next row */
    addq    %r11, %r8                 /* base_A += m*8 */
    incq    %rax
    jmp     .outer_loop

.outer_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
