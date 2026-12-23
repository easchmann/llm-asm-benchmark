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

    /* Save the scalar dimensions and the original tmp base. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* original tmp */

    /* Spill alpha and beta, then replicate them across vector registers. */
    vmovsd  %xmm0, -48(%rbp)
    vmovsd  %xmm1, -56(%rbp)
    vbroadcastsd -48(%rbp), %ymm14  /* alpha */
    vbroadcastsd -56(%rbp), %ymm15  /* beta */

    /* Precompute row strides in bytes. */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, -64(%rbp)         /* A row stride: nk * 8 */

    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, -72(%rbp)         /* B/tmp row stride: nj * 8 */

    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, -80(%rbp)         /* C/D row stride: nl * 8 */

    /*
     * Stage 1: tmp[i,j] = alpha * sum_k A[i,k] * B[k,j].
     * r9 is the current A row and r8 is the current tmp row.
     */
    movq    %r12, %rcx              /* ni outer-loop countdown */
    movq    %r13, %r10
    andq    $-4, %r10
    shlq    $3, %r10                /* byte end of full four-column groups */

.Ls1_row:
    movq    -72(%rbp), %r11         /* B row stride */
    xorl    %edi, %edi              /* current column byte offset */
    testq   %r10, %r10
    jz      .Ls1_scalar_test

.Ls1_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rax              /* nk countdown */
    movq    %r9, %rdx               /* walking A pointer */
    movq    16(%rbp), %rsi          /* B base */
    addq    %rdi, %rsi              /* B[0,j] */

.Ls1_vector_k:
    vbroadcastsd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rdx
    addq    %r11, %rsi
    decq    %rax
    jnz     .Ls1_vector_k

    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rdi)
    addq    $32, %rdi
    cmpq    %r10, %rdi
    jb      .Ls1_vector

.Ls1_scalar_test:
    cmpq    %r11, %rdi
    jae     .Ls1_row_done

.Ls1_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r14, %rax              /* nk countdown */
    movq    %r9, %rdx               /* walking A pointer */
    movq    16(%rbp), %rsi          /* B base */
    addq    %rdi, %rsi              /* B[0,j] */

.Ls1_scalar_k:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    %r11, %rsi
    decq    %rax
    jnz     .Ls1_scalar_k

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rdi)
    addq    $8, %rdi
    cmpq    %r11, %rdi
    jb      .Ls1_scalar

.Ls1_row_done:
    addq    -64(%rbp), %r9          /* next A row */
    addq    -72(%rbp), %r8          /* next tmp row */
    decq    %rcx
    jnz     .Ls1_row

    /*
     * Stage 2: D[i,l] = beta * D[i,l] + sum_j tmp[i,j] * C[j,l].
     * r8 is reset to the first tmp row and r9 becomes the current D row.
     */
    movq    %rbx, %r8
    movq    32(%rbp), %r9
    movq    %r12, %rcx              /* ni outer-loop countdown */
    movq    %r15, %r10
    andq    $-4, %r10
    shlq    $3, %r10                /* byte end of full four-column groups */

.Ls2_row:
    movq    -80(%rbp), %r11         /* C/D row stride */
    xorl    %edi, %edi              /* current column byte offset */
    testq   %r10, %r10
    jz      .Ls2_scalar_test

.Ls2_vector:
    vmovupd (%r9,%rdi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0    /* beta * old D */
    movq    %r13, %rax              /* nj countdown */
    movq    %r8, %rdx               /* walking tmp pointer */
    movq    24(%rbp), %rsi          /* C base */
    addq    %rdi, %rsi              /* C[0,l] */

.Ls2_vector_j:
    vbroadcastsd (%rdx), %ymm1
    vmovupd (%rsi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $8, %rdx
    addq    %r11, %rsi
    decq    %rax
    jnz     .Ls2_vector_j

    vmovupd %ymm0, (%r9,%rdi)
    addq    $32, %rdi
    cmpq    %r10, %rdi
    jb      .Ls2_vector

.Ls2_scalar_test:
    cmpq    %r11, %rdi
    jae     .Ls2_row_done

.Ls2_scalar:
    vmovsd  (%r9,%rdi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    /* beta * old D */
    movq    %r13, %rax              /* nj countdown */
    movq    %r8, %rdx               /* walking tmp pointer */
    movq    24(%rbp), %rsi          /* C base */
    addq    %rdi, %rsi              /* C[0,l] */

.Ls2_scalar_j:
    vmovsd  (%rdx), %xmm1
    vmulsd  (%rsi), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rdx
    addq    %r11, %rsi
    decq    %rax
    jnz     .Ls2_scalar_j

    vmovsd  %xmm0, (%r9,%rdi)
    addq    $8, %rdi
    cmpq    %r11, %rdi
    jb      .Ls2_scalar

.Ls2_row_done:
    addq    -72(%rbp), %r8          /* next tmp row */
    addq    -80(%rbp), %r9          /* next D row */
    decq    %rcx
    jnz     .Ls2_row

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
