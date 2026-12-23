/* mm2 implementation in x86-64 AT&T syntax */
.text
.globl mm2
.type mm2, @function

mm2:
    /* Prologue: save callee-saved registers */
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $64, %rsp

    /* Save integer arguments and fp scalars */
    movq %rdi, -104(%rbp)   /* ni */
    movq %rsi, -96(%rbp)    /* nj */
    movq %rdx, -88(%rbp)    /* nk */
    movq %rcx, -80(%rbp)    /* nl */
    movsd %xmm0, -72(%rbp)  /* alpha */
    movsd %xmm1, -64(%rbp)  /* beta */

    /* Load pointer arguments from stack */
    movq 16(%rbp), %r12     /* tmp */
    movq 24(%rbp), %r13     /* A */
    movq 32(%rbp), %r14     /* B */
    movq 40(%rbp), %r15     /* C */
    movq 48(%rbp), %rbx     /* D */

    /* =========================================
       First pass: tmp = alpha * A * B
       tmp is ni x nj , A is ni x nk, B is nk x nj
       ========================================= */

    xorl %r8d, %r8d         /* i = 0 */
.Ltmp_i_loop:
    movq -104(%rbp), %rax   /* ni */
    cmpq %rax, %r8
    jge  .Ltmp_done

    xorl %r9d, %r9d         /* j = 0 */
.Ltmp_j_vec:
    movq -96(%rbp), %rax    /* nj */
    leaq -4(%rax), %rax
    cmpq %rax, %r9
    jg   .Ltmp_j_scalar

    /* vector path: process j, j+1, j+2, j+3 */
    vxorpd %ymm4, %ymm4, %ymm4   /* accumulator = 0 */

    xorl %r10d, %r10d       /* k = 0 */
.Ltmp_k_vec_loop:
    movq -88(%rbp), %rax    /* nk */
    cmpq %rax, %r10
    jge  .Ltmp_k_vec_done

    /* load A[i][k] and broadcast */
    movq -88(%rbp), %rax
    imulq %r8, %rax         /* i*nk */
    addq  %r10, %rax        /* i*nk + k */
    vbroadcastsd (%r13,%rax,8), %ymm5

    /* load B[k][j..j+3] */
    movq -96(%rbp), %rax
    imulq %r10, %rax        /* k*nj */
    addq  %r9, %rax         /* k*nj + j */
    vmovupd (%r14,%rax,8), %ymm6

    vmulpd %ymm5, %ymm6, %ymm6   /* a * B */
    vaddpd %ymm6, %ymm4, %ymm4   /* accumulate */

    incq %r10
    jmp  .Ltmp_k_vec_loop
.Ltmp_k_vec_done:

    /* tmp[i][j..j+3] = alpha * accumulator */
    vbroadcastsd -72(%rbp), %ymm5   /* alpha */
    vmulpd %ymm4, %ymm5, %ymm4
    movq -96(%rbp), %rax
    imulq %r8, %rax          /* i*nj */
    addq  %r9, %rax          /* i*nj + j */
    vmovupd %ymm4, (%r12,%rax,8)

    addq $4, %r9
    jmp  .Ltmp_j_vec

.Ltmp_j_scalar:
    /* scalar tail for j */
    movq -96(%rbp), %rax
    cmpq %rax, %r9
    jge  .Ltmp_j_done

    xorpd %xmm4, %xmm4       /* sum = 0 */
    xorl %r10d, %r10d        /* k = 0 */
.Ltmp_k_scalar_loop:
    movq -88(%rbp), %rax
    cmpq %rax, %r10
    jge  .Ltmp_k_scalar_done

    movq -88(%rbp), %rax
    imulq %r8, %rax
    addq  %r10, %rax
    movsd (%r13,%rax,8), %xmm5   /* A[i][k] */

    movq -96(%rbp), %rax
    imulq %r10, %rax
    addq  %r9, %rax
    movsd (%r14,%rax,8), %xmm6   /* B[k][j] */

    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4

    incq %r10
    jmp  .Ltmp_k_scalar_loop
.Ltmp_k_scalar_done:
    mulsd -72(%rbp), %xmm4   /* alpha * sum */

    movq -96(%rbp), %rax
    imulq %r8, %rax
    addq  %r9, %rax
    movsd %xmm4, (%r12,%rax,8)

    incq %r9
    jmp  .Ltmp_j_scalar
.Ltmp_j_done:
    incq %r8
    jmp  .Ltmp_i_loop
.Ltmp_done:

    /* =========================================
       Second pass: D = beta * D + tmp * C
       D is ni x nl, tmp is ni x nj, C is nj x nl
       ========================================= */

    xorl %r8d, %r8d         /* i = 0 */
.LD_i_loop:
    movq -104(%rbp), %rax   /* ni */
    cmpq %rax, %r8
    jge  .LD_done

    xorl %r9d, %r9d         /* l = 0 */
.LD_l_vec:
    movq -80(%rbp), %rax    /* nl */
    leaq -4(%rax), %rax
    cmpq %rax, %r9
    jg   .LD_l_scalar

    vxorpd %ymm4, %ymm4, %ymm4   /* accumulator = 0 */

    xorl %r10d, %r10d       /* j = 0 */
.LD_j_vec_loop:
    movq -96(%rbp), %rax    /* nj */
    cmpq %rax, %r10
    jge  .LD_j_vec_done

    /* load tmp[i][j] and broadcast */
    movq -96(%rbp), %rax
    imulq %r8, %rax
    addq  %r10, %rax
    vbroadcastsd (%r12,%rax,8), %ymm5

    /* load C[j][l..l+3] */
    movq -80(%rbp), %rax
    imulq %r10, %rax
    addq  %r9, %rax
    vmovupd (%r15,%rax,8), %ymm6

    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4

    incq %r10
    jmp  .LD_j_vec_loop
.LD_j_vec_done:

    /* D[i][l..l+3] = beta * D[i][l..l+3] + acc */
    movq -80(%rbp), %rax
    imulq %r8, %rax
    addq  %r9, %rax
    vmovupd (%rbx,%rax,8), %ymm6    /* old D */
    vbroadcastsd -64(%rbp), %ymm5   /* beta */
    vmulpd %ymm6, %ymm5, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx,%rax,8)

    addq $4, %r9
    jmp  .LD_l_vec

.LD_l_scalar:
    movq -80(%rbp), %rax
    cmpq %rax, %r9
    jge  .LD_l_done

    xorpd %xmm4, %xmm4
    xorl %r10d, %r10d       /* j = 0 */
.LD_j_scalar_loop:
    movq -96(%rbp), %rax
    cmpq %rax, %r10
    jge  .LD_j_scalar_done

    movq -96(%rbp), %rax
    imulq %r8, %rax
    addq  %r10, %rax
    movsd (%r12,%rax,8), %xmm5    /* tmp[i][j] */

    movq -80(%rbp), %rax
    imulq %r10, %rax
    addq  %r9, %rax
    movsd (%r15,%rax,8), %xmm6    /* C[j][l] */

    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4

    incq %r10
    jmp  .LD_j_scalar_loop
.LD_j_scalar_done:

    /* D[i][l] = beta * D[i][l] + sum */
    movq -80(%rbp), %rax
    imulq %r8, %rax
    addq  %r9, %rax
    movsd (%rbx,%rax,8), %xmm6     /* old D */
    mulsd -64(%rbp), %xmm6         /* beta * D */
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rbx,%rax,8)

    incq %r9
    jmp  .LD_l_scalar
.LD_l_done:
    incq %r8
    jmp  .LD_i_loop
.LD_done:

    /* Epilogue */
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
.size mm2, .-mm2
