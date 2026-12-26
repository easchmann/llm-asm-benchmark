    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    /* Arguments:
       rdi = ni
       rsi = nj
       rdx = nk
       xmm0 = alpha
       xmm1 = beta
       rcx = C
       r8  = A
       r9  = B
    */

    /* Save parameters */
    movq    %rdi, -8(%rbp)      /* ni */
    movq    %rsi, -16(%rbp)     /* nj */
    movq    %rdx, -24(%rbp)     /* nk */
    vmovsd  %xmm0, -32(%rbp)    /* alpha */
    vmovsd  %xmm1, -40(%rbp)    /* beta */

    /* Compute strides in bytes */
    movq    %rsi, %rax
    shlq    $3, %rax            /* C_stride = nj * 8 */
    movq    %rax, -48(%rbp)     /* C_stride */
    movq    %rdx, %rax
    shlq    $3, %rax            /* A_stride = nk * 8 */
    movq    %rax, -56(%rbp)     /* A_stride */

    /* Main loop over i */
    xorl    %r14d, %r14d        /* i = 0 */

.Li_loop:
    cmpq    -8(%rbp), %r14
    jge     .Ldone

    /* Compute C row pointer: C + i*nj */
    movq    %rcx, %r11          /* base C */
    movq    %r14, %rax
    imulq   %rsi, %rax          /* i*nj */
    shlq    $3, %rax
    addq    %rax, %r11          /* C_row = C + i*nj*8 */

    /* Beta scaling of the C row */
    movq    %rsi, %rax          /* j index */
    xorl    %r13d, %r13d        /* j = 0 */

.Lbeta_loop:
    cmpq    %rax, %r13
    jge     .Lbeta_done

    /* Vectorized beta scaling for 4 elements at a time */
    leaq    4(%r13), %rbx
    cmpq    %rax, %rbx
    jg      .Lbeta_scalar

    vbroadcastsd    -40(%rbp), %ymm5
    vmovupd (%r11,%r13,8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)
    addq    $4, %r13
    jmp     .Lbeta_loop

.Lbeta_scalar:
    cmpq    %rax, %r13
    jge     .Lbeta_done
    vmovsd  -40(%rbp), %xmm5
    vmovsd  (%r11,%r13,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r13,8)
    incq    %r13
    jmp     .Lbeta_scalar

.Lbeta_done:

    /* Compute A*B and accumulate into C row */
    xorl    %r15d, %r15d        /* k = 0 */

.Lk_loop:
    cmpq    -24(%rbp), %r15
    jge     .Lk_done

    /* Compute A[i,k] */
    movq    %r8, %rax
    movq    %r14, %rbx
    imulq   -24(%rbp), %rbx     /* i*nk */
    addq    %r15, %rbx          /* i*nk + k */
    shlq    $3, %rbx
    addq    %rbx, %rax          /* &A[i,k] */
    vmovsd  (%rax), %xmm6
    vmulsd  -32(%rbp), %xmm6, %xmm6   /* alpha * A[i,k] */
    vbroadcastsd    %xmm6, %ymm6

    /* Compute B row pointer: B + k*nj */
    movq    %r9, %rax
    movq    %r15, %rbx
    imulq   %rsi, %rbx          /* k*nj */
    shlq    $3, %rbx
    addq    %rbx, %rax          /* B_row = B + k*nj*8 */

    /* Inner loop over j */
    xorl    %r13d, %r13d        /* j = 0 */

.Lj_loop:
    cmpq    %rsi, %r13
    jge     .Lj_done

    /* Vectorized accumulation for 4 elements */
    leaq    4(%r13), %rbx
    cmpq    %rsi, %rbx
    jg      .Lj_scalar

    vmovupd (%rax,%r13,8), %ymm1       /* B[k, j:j+3] */
    vmulpd  %ymm6, %ymm1, %ymm1        /* alpha*A[i,k]*B[k,j] */
    vmovupd (%r11,%r13,8), %ymm0       /* C[i, j:j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r13,8)
    addq    $4, %r13
    jmp     .Lj_loop

.Lj_scalar:
    cmpq    %rsi, %r13
    jge     .Lj_done
    vmovsd  (%rax,%r13,8), %xmm1       /* B[k,j] */
    vmulsd  %xmm6, %xmm1, %xmm1        /* alpha*A[i,k]*B[k,j] */
    vmovsd  (%r11,%r13,8), %xmm0       /* C[i,j] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r13,8)
    incq    %r13
    jmp     .Lj_scalar

.Lj_done:
    incq    %r15
    jmp     .Lk_loop

.Lk_done:

    /* Move to next row of A */
    addq    -56(%rbp), %r8

    /* Next i */
    incq    %r14
    jmp     .Li_loop

.Ldone:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
