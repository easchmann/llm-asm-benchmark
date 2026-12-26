        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Preserve the arguments in registers used for the loop nest. */
        movq    %rdi, %r12              /* rows of C/A remaining */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* current C row */
        movq    %r8,  %rbx              /* current position in A */
        movq    %r9,  %rbp              /* base of B */

        movq    %rsi, %r8
        shlq    $3, %r8                 /* nj * sizeof(double) */

        vbroadcastsd %xmm0, %ymm4       /* alpha in all four lanes */
        vbroadcastsd %xmm1, %ymm5       /* beta in all four lanes */

        .p2align 4
.Louter_loop:
        /* First scale the current row of C by beta. */
        movq    %r15, %r10
        movq    %r13, %rax

        .p2align 4
.Lscale_vector_test:
        cmpq    $4, %rax
        jb      .Lscale_tail_test
        vmovupd (%r10), %ymm2
        vmulpd  %ymm5, %ymm2, %ymm2
        vmovupd %ymm2, (%r10)
        addq    $32, %r10
        subq    $4, %rax
        jmp     .Lscale_vector_test

.Lscale_tail_test:
        testq   %rax, %rax
        je      .Lbegin_k_loop

        .p2align 4
.Lscale_tail:
        vmovsd  (%r10), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10)
        addq    $8, %r10
        decq    %rax
        jne     .Lscale_tail

.Lbegin_k_loop:
        movq    %rbp, %r11              /* current B row */
        movq    %r14, %rcx              /* k count */

        .p2align 4
.Lk_loop:
        /* Form a vector containing alpha * A[i,k] in every lane. */
        vbroadcastsd (%rbx), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        addq    $8, %rbx

        movq    %r15, %r10              /* current element of C row */
        movq    %r11, %rdi              /* current element of B row */
        movq    %r13, %rax              /* columns remaining */

        .p2align 4
.Lupdate_vector_test:
        cmpq    $4, %rax
        jb      .Lupdate_tail_test

        vmovupd (%rdi), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd (%r10), %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3
        vmovupd %ymm3, (%r10)

        addq    $32, %r10
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lupdate_vector_test

.Lupdate_tail_test:
        testq   %rax, %rax
        je      .Lk_iteration_done

        .p2align 4
.Lupdate_tail:
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%r10), %xmm6
        vaddsd  %xmm6, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10)

        addq    $8, %r10
        addq    $8, %rdi
        decq    %rax
        jne     .Lupdate_tail

.Lk_iteration_done:
        addq    %r8, %r11               /* advance to B[k+1,:] */
        decq    %rcx
        jne     .Lk_loop

        addq    %r8, %r15               /* advance to C[i+1,:] */
        decq    %r12
        jne     .Louter_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
