.text
.globl mm2
.type mm2, @function
.p2align 4

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp

    /* Save sizes and arguments that will be needed throughout. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* tmp */

    movq    16(%rbp), %rax
    movq    %rax, -48(%rbp)         /* B */
    movq    24(%rbp), %rax
    movq    %rax, -56(%rbp)         /* C */
    movq    32(%rbp), %rax
    movq    %rax, -64(%rbp)         /* D */
    vmovsd  %xmm0, -72(%rbp)        /* alpha */
    vmovsd  %xmm1, -80(%rbp)        /* beta */

    /*
     * tmp = alpha * A * B.
     *
     * For each row i, clear tmp[i,:], then accumulate one rank-one
     * update for each k.  Four consecutive doubles are handled at once.
     */
    movq    %r13, %r8
    andq    $-4, %r8                /* nj rounded down to a multiple of 4 */
    xorl    %r10d, %r10d            /* i */

.Ltmp_i_loop:
    cmpq    %r12, %r10
    jge     .Ld_setup

    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax,8), %rdi      /* &A[i,0] */

    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %rsi     /* &tmp[i,0] */

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d            /* j */

.Ltmp_zero_vector:
    cmpq    %r8, %r11
    jge     .Ltmp_zero_scalar
    vmovupd %ymm0, (%rsi,%r11,8)
    addq    $4, %r11
    jmp     .Ltmp_zero_vector

.Ltmp_zero_scalar:
    cmpq    %r13, %r11
    jge     .Ltmp_zero_done
    movq    $0, (%rsi,%r11,8)
    incq    %r11
    jmp     .Ltmp_zero_scalar

.Ltmp_zero_done:
    xorl    %ecx, %ecx              /* k */

.Ltmp_k_loop:
    cmpq    %r14, %rcx
    jge     .Ltmp_next_i

    vmovsd  (%rdi,%rcx,8), %xmm0
    vmulsd  -72(%rbp), %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0       /* alpha * A[i,k] */

    movq    %rcx, %rax
    imulq   %r13, %rax
    movq    -48(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx     /* &B[k,0] */

    xorl    %r11d, %r11d            /* j */

.Ltmp_j_vector:
    cmpq    %r8, %r11
    jge     .Ltmp_j_scalar

    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rsi,%r11,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r11,8)

    addq    $4, %r11
    jmp     .Ltmp_j_vector

.Ltmp_j_scalar:
    cmpq    %r13, %r11
    jge     .Ltmp_j_done

    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r11,8)

    incq    %r11
    jmp     .Ltmp_j_scalar

.Ltmp_j_done:
    incq    %rcx
    jmp     .Ltmp_k_loop

.Ltmp_next_i:
    incq    %r10
    jmp     .Ltmp_i_loop

    /*
     * D = tmp * C + beta * D.
     *
     * First scale each D row by beta, then accumulate the products
     * tmp[i,j] * C[j,:] into that row.
     */
.Ld_setup:
    movq    %r15, %r8
    andq    $-4, %r8                /* nl rounded down to a multiple of 4 */
    xorl    %r10d, %r10d            /* i */

.Ld_i_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %r15, %rax
    movq    -64(%rbp), %rdi
    leaq    (%rdi,%rax,8), %rdi     /* &D[i,0] */

    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %rsi     /* &tmp[i,0] */

    vbroadcastsd -80(%rbp), %ymm0   /* beta */
    xorl    %r11d, %r11d            /* l */

.Ld_scale_vector:
    cmpq    %r8, %r11
    jge     .Ld_scale_scalar

    vmovupd (%rdi,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%r11,8)

    addq    $4, %r11
    jmp     .Ld_scale_vector

.Ld_scale_scalar:
    cmpq    %r15, %r11
    jge     .Ld_scale_done

    vmovsd  (%rdi,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r11,8)

    incq    %r11
    jmp     .Ld_scale_scalar

.Ld_scale_done:
    xorl    %ecx, %ecx              /* j */

.Ld_j_loop:
    cmpq    %r13, %rcx
    jge     .Ld_next_i

    vbroadcastsd (%rsi,%rcx,8), %ymm0  /* tmp[i,j] */

    movq    %rcx, %rax
    imulq   %r15, %rax
    movq    -56(%rbp), %rdx
    leaq    (%rdx,%rax,8), %rdx     /* &C[j,0] */

    xorl    %r11d, %r11d            /* l */

.Ld_l_vector:
    cmpq    %r8, %r11
    jge     .Ld_l_scalar

    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdi,%r11,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%r11,8)

    addq    $4, %r11
    jmp     .Ld_l_vector

.Ld_l_scalar:
    cmpq    %r15, %r11
    jge     .Ld_l_done

    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%r11,8)

    incq    %r11
    jmp     .Ld_l_scalar

.Ld_l_done:
    incq    %rcx
    jmp     .Ld_j_loop

.Ld_next_i:
    incq    %r10
    jmp     .Ld_i_loop

.Ldone:
    vzeroupper

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
