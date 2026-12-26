    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* Save callee-saved registers. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack arguments, adjusted for the six pushes. */
    movq    56(%rsp), %rbp          /* B */
    movq    64(%rsp), %r12          /* C */
    movq    72(%rsp), %r13          /* current D row */

    movq    %r8, %r14               /* current tmp row */
    movq    %r9, %r15               /* current A row */

    /* Preserve alpha and beta before using xmm0/xmm1 as scratch. */
    vbroadcastsd %xmm0, %ymm15       /* alpha in every lane */
    vbroadcastsd %xmm1, %ymm14       /* beta in every lane */

.Lmm2_row:
    /* Construct one complete row of tmp = alpha * A * B. */
    movq    %rsi, %rbx
    shlq    $3, %rbx                /* B row stride = 8*nj */

    xorl    %r8d, %r8d              /* j byte offset */
    movq    %rsi, %r9
    andq    $-4, %r9
    shlq    $3, %r9                 /* vector limit = 8*floor(nj/4)*4 */

.Lmm2_tmp_vector_test:
    cmpq    %r9, %r8
    jae     .Lmm2_tmp_scalar_setup

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r15, %rax              /* A[i,0] */
    leaq    (%rbp,%r8), %r10        /* B[0,j] */
    movq    %rdx, %r11              /* k countdown */

.Lmm2_tmp_vector_k:
    vbroadcastsd (%rax), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1    /* alpha * A[i,k] */
    addq    $8, %rax

    vmovupd (%r10), %ymm2           /* B[k,j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    %rbx, %r10
    decq    %r11
    jnz     .Lmm2_tmp_vector_k

    vmovupd %ymm0, (%r14,%r8)
    addq    $32, %r8
    jmp     .Lmm2_tmp_vector_test

.Lmm2_tmp_scalar_setup:
    movq    %rsi, %r9
    shlq    $3, %r9                 /* complete tmp row size in bytes */

.Lmm2_tmp_scalar_test:
    cmpq    %r9, %r8
    jae     .Lmm2_d_setup

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r15, %rax              /* A[i,0] */
    leaq    (%rbp,%r8), %r10        /* B[0,j] */
    movq    %rdx, %r11              /* k countdown */

.Lmm2_tmp_scalar_k:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1    /* alpha * A[i,k] */
    addq    $8, %rax

    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    %rbx, %r10
    decq    %r11
    jnz     .Lmm2_tmp_scalar_k

    vmovsd  %xmm0, (%r14,%r8)
    addq    $8, %r8
    jmp     .Lmm2_tmp_scalar_test

.Lmm2_d_setup:
    /* Update the corresponding D row using the completed tmp row. */
    movq    %rcx, %rbx
    shlq    $3, %rbx                /* C/D row stride = 8*nl */

    xorl    %r8d, %r8d              /* l byte offset */
    movq    %rcx, %r9
    andq    $-4, %r9
    shlq    $3, %r9                 /* vector limit = 8*floor(nl/4)*4 */

.Lmm2_d_vector_test:
    cmpq    %r9, %r8
    jae     .Lmm2_d_scalar_setup

    vmovupd (%r13,%r8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0    /* beta * old D */

    movq    %r14, %rax              /* tmp[i,0] */
    leaq    (%r12,%r8), %r10        /* C[0,l] */
    movq    %rsi, %r11              /* j countdown */

.Lmm2_d_vector_j:
    vbroadcastsd (%rax), %ymm1
    addq    $8, %rax

    vmovupd (%r10), %ymm2           /* C[j,l..l+3] */
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    %rbx, %r10
    decq    %r11
    jnz     .Lmm2_d_vector_j

    vmovupd %ymm0, (%r13,%r8)
    addq    $32, %r8
    jmp     .Lmm2_d_vector_test

.Lmm2_d_scalar_setup:
    movq    %rcx, %r9
    shlq    $3, %r9                 /* complete D row size in bytes */

.Lmm2_d_scalar_test:
    cmpq    %r9, %r8
    jae     .Lmm2_next_row

    vmovsd  (%r13,%r8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0    /* beta * old D */

    movq    %r14, %rax              /* tmp[i,0] */
    leaq    (%r12,%r8), %r10        /* C[0,l] */
    movq    %rsi, %r11              /* j countdown */

.Lmm2_d_scalar_j:
    vmovsd  (%rax), %xmm1
    addq    $8, %rax

    vmovsd  (%r10), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    %rbx, %r10
    decq    %r11
    jnz     .Lmm2_d_scalar_j

    vmovsd  %xmm0, (%r13,%r8)
    addq    $8, %r8
    jmp     .Lmm2_d_scalar_test

.Lmm2_next_row:
    movq    %rdx, %rax
    shlq    $3, %rax
    addq    %rax, %r15              /* next A row */

    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rax, %r14              /* next tmp row */

    addq    %rbx, %r13              /* next D row; rbx = 8*nl */

    decq    %rdi
    jnz     .Lmm2_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
