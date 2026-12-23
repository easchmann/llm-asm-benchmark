/* bicg: s = A^T * r, q = A * p */
/* A is n x m row-major, s,p length m, q,r length n */

    .text
    .globl bicg
    .type bicg, @function

bicg:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load arguments into callee-saved / available registers */
    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %rbx          /* A */
    movq    %rcx, %r14          /* s */
    movq    %r8,  %r15          /* q */
    movq    %r9,  %rbp          /* p */
    /* r is the 7th argument: located at 8(%rsp) originally */
    movq    56(%rsp), %r11      /* r */

    /* ============ Compute q = A * p ============ */
    xorq    %r8, %r8            /* i = 0 */
.Lq_outer:
    cmpq    %r13, %r8           /* i < n ? */
    jae     .Lq_done

    /* base = i * m */
    movq    %r8, %rax
    imulq   %r12, %rax

    /* vector accumulator ymm0 = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* j = 0 */
    xorl    %r9d, %r9d

    /* if m < 4, skip vector loop */
    cmpq    $4, %r12
    jl      .Lq_tail

.Lq_vec_loop:
    /* limit = m - 4; if j > limit, go to tail */
    movq    %r12, %rcx
    subq    $4, %rcx
    cmpq    %rcx, %r9
    jg      .Lq_tail

    /* load A[base + j] and p[j] (4 doubles) */
    movq    %rax, %rdi
    addq    %r9, %rdi           /* index = base + j */
    shlq    $3, %rdi            /* byte offset = index * 8 */
    vmovupd (%rbx,%rdi), %ymm1  /* A[i][j..j+3] */

    movq    %r9, %rsi
    shlq    $3, %rsi
    vmovupd (%rbp,%rsi), %ymm2  /* p[j..j+3] */

    vmulpd  %ymm2, %ymm1, %ymm1 /* ymm1 = A * p */
    vaddpd  %ymm1, %ymm0, %ymm0 /* accumulate */

    addq    $4, %r9
    jmp     .Lq_vec_loop

.Lq_tail:
    /* Reduce vector accumulator to scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* scalar tail for remaining columns */
    cmpq    %r12, %r9
    jge     .Lq_store

    vxorpd  %xmm1, %xmm1, %xmm1  /* scalar accumulator = 0 */
.Lq_tail_loop:
    movq    %rax, %rdi
    addq    %r9, %rdi
    shlq    $3, %rdi
    vmovsd  (%rbx,%rdi), %xmm2   /* A[base+j] */
    movq    %r9, %rsi
    shlq    $3, %rsi
    vmovsd  (%rbp,%rsi), %xmm3   /* p[j] */
    vmulsd  %xmm3, %xmm2, %xmm2  /* product */
    vaddsd  %xmm2, %xmm1, %xmm1  /* accumulate */

    incq    %r9
    cmpq    %r12, %r9
    jl      .Lq_tail_loop

    vaddsd  %xmm1, %xmm0, %xmm0  /* final sum = vector + scalar */

.Lq_store:
    /* q[i] = sum */
    movq    %r15, %rdi
    movq    %r8, %rsi
    shlq    $3, %rsi
    vmovsd  %xmm0, (%rdi,%rsi)

    incq    %r8
    jmp     .Lq_outer
.Lq_done:

    /* ============ Zero out s ============ */
    xorl    %r9d, %r9d          /* j = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    $4, %r12
    jl      .Lzero_tail

.Lzero_vec:
    movq    %r12, %rcx
    subq    $4, %rcx
    cmpq    %rcx, %r9
    jg      .Lzero_tail
    movq    %r9, %rdi
    shlq    $3, %rdi
    vmovupd %ymm0, (%r14,%rdi)
    addq    $4, %r9
    jmp     .Lzero_vec

.Lzero_tail:
    cmpq    %r12, %r9
    jge     .Lzero_done
.Lzero_tail_loop:
    movq    %r9, %rdi
    shlq    $3, %rdi
    vmovsd  %xmm0, (%r14,%rdi)
    incq    %r9
    cmpq    %r12, %r9
    jl      .Lzero_tail_loop
.Lzero_done:

    /* ============ Compute s = A^T * r ============ */
    xorq    %r8, %r8            /* i = 0 */
.Ls_outer:
    cmpq    %r13, %r8           /* i < n ? */
    jae     .Ls_done

    /* rval = r[i] and broadcast */
    movq    %r8, %rdi
    shlq    $3, %rdi
    vmovsd  (%r11,%rdi), %xmm1
    vbroadcastsd %xmm1, %ymm1    /* broadcast rval to all lanes */

    /* base = i * m */
    movq    %r8, %rax
    imulq   %r12, %rax

    xorl    %r9d, %r9d           /* j = 0 */
    cmpq    $4, %r12
    jl      .Ls_tail

.Ls_vec_loop:
    movq    %r12, %rcx
    subq    $4, %rcx
    cmpq    %rcx, %r9
    jg      .Ls_tail

    /* load A[base+j..j+3] */
    movq    %rax, %rdi
    addq    %r9, %rdi
    shlq    $3, %rdi
    vmovupd (%rbx,%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2  /* A * rval */

    /* load s[j..j+3], add, store */
    movq    %r9, %rsi
    shlq    $3, %rsi
    vmovupd (%r14,%rsi), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rsi)

    addq    $4, %r9
    jmp     .Ls_vec_loop

.Ls_tail:
    cmpq    %r12, %r9
    jge     .Ls_next

.Ls_tail_loop:
    /* s[j] += A[base+j] * rval */
    movq    %rax, %rdi
    addq    %r9, %rdi
    shlq    $3, %rdi
    vmovsd  (%rbx,%rdi), %xmm2   /* A element */
    vmulsd  %xmm2, %xmm1, %xmm2  /* A * rval */
    movq    %r9, %rsi
    shlq    $3, %rsi
    vmovsd  (%r14,%rsi), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rsi)

    incq    %r9
    cmpq    %r12, %r9
    jl      .Ls_tail_loop

.Ls_next:
    incq    %r8
    jmp     .Ls_outer
.Ls_done:

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret
.size bicg, .-bicg
