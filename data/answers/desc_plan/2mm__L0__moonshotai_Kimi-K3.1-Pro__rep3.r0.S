    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    /* Save values needed for the second pass. */
    movq    %rdi, -48(%rbp)          /* ni */
    movq    %rcx, -56(%rbp)          /* nl */
    movq    %r8, -64(%rbp)           /* tmp base */
    movq    24(%rbp), %rax
    movq    %rax, -72(%rbp)          /* C base */
    movq    32(%rbp), %rax
    movq    %rax, -80(%rbp)          /* D base */

    vbroadcastsd %xmm0, %ymm14        /* alpha */
    vbroadcastsd %xmm1, %ymm15        /* beta */

    /* First pass: tmp[i,j] = sum_k alpha*A[i,k]*B[k,j]. */
    movq    %rdi, %r12               /* remaining rows */
    movq    %rsi, %r13               /* nj */
    movq    %rdx, %r14               /* nk */
    movq    %r8, %r15                /* current tmp row */
    movq    %r9, %rdi                /* current A row */
    movq    16(%rbp), %rsi           /* B base */

    movq    %r13, %r8
    shlq    $3, %r8                  /* 8*nj */
    movq    %r14, %r9
    shlq    $3, %r9                  /* 8*nk */

    movq    %r13, %rcx
    andq    $-4, %rcx                /* nj rounded down to a multiple of 4 */

.Lpass1_row:
    xorl    %ebx, %ebx               /* j = 0 */

.Lpass1_vector_test:
    cmpq    %rcx, %rbx
    jae     .Lpass1_tail_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdi, %r10               /* &A[i,0] */
    leaq    (%rsi,%rbx,8), %r11      /* &B[0,j] */
    movq    %r14, %rax               /* k = nk countdown */

.Lpass1_vector_k:
    vbroadcastsd (%r10), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2     /* alpha * A[i,k] */
    vmovupd (%r11), %ymm1            /* B[k,j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r10
    addq    %r8, %r11
    decq    %rax
    jne     .Lpass1_vector_k

    vmovupd %ymm0, (%r15,%rbx,8)
    addq    $4, %rbx
    jmp     .Lpass1_vector_test

.Lpass1_tail_test:
    cmpq    %r13, %rbx
    jae     .Lpass1_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %r10
    leaq    (%rsi,%rbx,8), %r11
    movq    %r14, %rax

.Lpass1_scalar_k:
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    addq    %r8, %r11
    decq    %rax
    jne     .Lpass1_scalar_k

    vmovsd  %xmm0, (%r15,%rbx,8)
    incq    %rbx
    jmp     .Lpass1_tail_test

.Lpass1_row_done:
    addq    %r8, %r15                /* next tmp row */
    addq    %r9, %rdi                /* next A row */
    decq    %r12
    jne     .Lpass1_row

    /* Second pass: D[i,j] = beta*D[i,j] + sum_k tmp[i,k]*C[k,j]. */
    movq    -48(%rbp), %r12          /* ni */
    movq    -56(%rbp), %r14          /* nl */
    movq    -64(%rbp), %r15          /* current tmp row */
    movq    -72(%rbp), %rdx          /* C base */
    movq    -80(%rbp), %rsi          /* current D row */

    movq    %r13, %r8
    shlq    $3, %r8                  /* 8*nj */
    movq    %r14, %r9
    shlq    $3, %r9                  /* 8*nl */

    movq    %r14, %rcx
    andq    $-4, %rcx                /* nl rounded down to a multiple of 4 */

.Lpass2_row:
    xorl    %ebx, %ebx               /* j = 0 */

.Lpass2_vector_test:
    cmpq    %rcx, %rbx
    jae     .Lpass2_tail_test

    vmovupd (%rsi,%rbx,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0     /* beta * initial D values */
    movq    %r15, %r10               /* &tmp[i,0] */
    leaq    (%rdx,%rbx,8), %r11      /* &C[0,j] */
    movq    %r13, %rax               /* k = nj countdown */

.Lpass2_vector_k:
    vbroadcastsd (%r10), %ymm2       /* tmp[i,k] */
    vmovupd (%r11), %ymm1            /* C[k,j..j+3] */
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r10
    addq    %r9, %r11
    decq    %rax
    jne     .Lpass2_vector_k

    vmovupd %ymm0, (%rsi,%rbx,8)
    addq    $4, %rbx
    jmp     .Lpass2_vector_test

.Lpass2_tail_test:
    cmpq    %r14, %rbx
    jae     .Lpass2_row_done

    vmovsd  (%rsi,%rbx,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    movq    %r15, %r10
    leaq    (%rdx,%rbx,8), %r11
    movq    %r13, %rax

.Lpass2_scalar_k:
    vmovsd  (%r10), %xmm2
    vmulsd  (%r11), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r10
    addq    %r9, %r11
    decq    %rax
    jne     .Lpass2_scalar_k

    vmovsd  %xmm0, (%rsi,%rbx,8)
    incq    %rbx
    jmp     .Lpass2_tail_test

.Lpass2_row_done:
    addq    %r8, %r15                /* next tmp row */
    addq    %r9, %rsi                /* next D row */
    decq    %r12
    jne     .Lpass2_row

    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
