    .text
    .globl gemm
    .type gemm, @function
gemm:
    /* System V arguments:
       rdi = ni, rsi = nj, rdx = nk
       xmm0 = alpha, xmm1 = beta
       rcx = C, r8 = A, r9 = B
    */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* remaining rows of C/A */
    movq    %rcx, %r12          /* current C row */
    movq    %r8,  %r13          /* current A element */
    movq    %r9,  %r14          /* base of B */
    movq    %rsi, %r15
    shlq    $3, %r15            /* row size of B/C in bytes */

    vbroadcastsd %xmm0, %ymm0   /* alpha */
    vbroadcastsd %xmm1, %ymm1   /* beta */

.Lrow_loop:
    /* Scale the current C row by beta. */
    movq    %r12, %rax
    movq    %rsi, %r11

    cmpq    $4, %r11
    jb      .Lscale_tail_test

.Lscale_vector_loop:
    vmulpd  (%rax), %ymm1, %ymm2
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lscale_vector_loop

.Lscale_tail_test:
    testq   %r11, %r11
    jz      .Lscale_done

.Lscale_scalar_loop:
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .Lscale_scalar_loop

.Lscale_done:
    movq    %rdx, %r10          /* remaining k values */
    movq    %r14, %r9           /* current B row */

.Lk_loop:
    /* Form alpha * A[i,k], then broadcast it for vector updates. */
    vmovsd  (%r13), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2
    addq    $8, %r13

    movq    %r12, %rax          /* current C element */
    movq    %rsi, %r11          /* remaining columns */

    cmpq    $4, %r11
    jb      .Lupdate_tail_test

.Lupdate_vector_loop:
    vmulpd  (%r9), %ymm2, %ymm3
    vaddpd  (%rax), %ymm3, %ymm3
    vmovupd %ymm3, (%rax)

    addq    $32, %rax
    addq    $32, %r9
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lupdate_vector_loop

.Lupdate_tail_test:
    testq   %r11, %r11
    jz      .Lupdate_done

.Lupdate_scalar_loop:
    vmovsd  (%r9), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rax), %xmm3, %xmm3
    vmovsd  %xmm3, (%rax)

    addq    $8, %rax
    addq    $8, %r9
    decq    %r11
    jnz     .Lupdate_scalar_loop

.Lupdate_done:
    decq    %r10
    jnz     .Lk_loop

    addq    %r15, %r12          /* next C row */
    decq    %rbx
    jnz     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
