.text
.globl gemm
.type gemm, @function

gemm:
    /*
     * Arguments:
     *   rdi = ni, rsi = nj, rdx = nk
     *   xmm0 = alpha, xmm1 = beta
     *   rcx = C, r8 = A, r9 = B
     */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %r12          /* Current C row */
    movq    %r8,  %r13          /* Current element of A */
    movq    %r9,  %r14          /* Base of B */
    movq    %rsi, %r15          /* nj */
    movq    %rdx, %rbx          /* nk */

    vbroadcastsd %xmm1, %ymm15  /* beta in all four lanes */

.Lrow_loop:
    /* Scale the current C row by beta. */
    movq    %r12, %rcx
    movq    %r15, %rax

    cmpq    $4, %rax
    jb      .Lscale_tail_test

.Lscale_vector_loop:
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)

    addq    $32, %rcx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lscale_vector_loop

.Lscale_tail_test:
    testq   %rax, %rax
    je      .Lscale_done

.Lscale_scalar_loop:
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)

    addq    $8, %rcx
    decq    %rax
    jne     .Lscale_scalar_loop

.Lscale_done:
    movq    %r14, %rsi          /* Current B row */
    movq    %rbx, %r11          /* Remaining k iterations */

.Lk_loop:
    /* Compute alpha * A[i,k] once for this row of B. */
    vmulsd  (%r13), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm14

    movq    %r12, %rcx          /* Current C row */
    movq    %r15, %rax          /* Remaining columns */

    cmpq    $4, %rax
    jb      .Laccumulate_tail_test

.Laccumulate_vector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm14, %ymm1
    vmovupd (%rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)

    addq    $32, %rsi
    addq    $32, %rcx
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Laccumulate_vector_loop

.Laccumulate_tail_test:
    testq   %rax, %rax
    je      .Laccumulate_done

.Laccumulate_scalar_loop:
    vmulsd  (%rsi), %xmm14, %xmm1
    vmovsd  (%rcx), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)

    addq    $8, %rsi
    addq    $8, %rcx
    decq    %rax
    jne     .Laccumulate_scalar_loop

.Laccumulate_done:
    addq    $8, %r13            /* Next element of A */
    decq    %r11
    jne     .Lk_loop

    /* Advance C to the next row; A is already positioned there. */
    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %r12

    decq    %rdi
    jne     .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
