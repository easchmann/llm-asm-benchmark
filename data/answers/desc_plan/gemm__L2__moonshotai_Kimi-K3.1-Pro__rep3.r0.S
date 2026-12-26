    .text
    .globl gemm
    .type gemm, @function
gemm:
    # Save the callee-saved registers used below.
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve the arguments in their working registers.
    movq    %rdi, %r14              # r14 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r12              # r12 = nk
    movq    %rcx, %r10              # r10 = current C row
    movq    %r8,  %r11              # r11 = current A row

    leaq    0(,%rsi,8), %r15        # r15 = R  = 8*nj
    leaq    0(,%rdx,8), %rsi        # rsi = S_A = 8*nk

    movq    %r15, %rcx
    andq    $-32, %rcx              # rcx = V = R rounded down to 32 bytes

    # Replicate beta and alpha into all four lanes of ymm2 and ymm3.
    vmovddup    %xmm1, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vmovddup    %xmm0, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    xorl    %ebx, %ebx              # i = 0

.Louter_test:
    cmpq    %r14, %rbx
    jae     .Lgemm_done

    # Scale C[i,*] by beta, once for this row.
    xorl    %eax, %eax              # rax = byte offset j*8

.Lscale_vector:
    cmpq    %rcx, %rax
    jae     .Lscale_scalar

    vmovupd (%r10,%rax), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rax)

    addq    $32, %rax
    jmp     .Lscale_vector

.Lscale_scalar:
    cmpq    %r15, %rax
    jae     .Lscale_finished

    vmovsd  (%r10,%rax), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rax)

    addq    $8, %rax
    jmp     .Lscale_scalar

.Lscale_finished:
    xorl    %ebp, %ebp              # k = 0
    movq    %r11, %rdi              # rdi = &A[i,0]
    movq    %r9, %rdx               # rdx = &B[0,0]

.Lk_test:
    cmpq    %r12, %rbp
    jae     .Lrow_finished

    # ymm4 = alpha * A[i,k], replicated four times.
    vbroadcastsd (%rdi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4

    xorl    %eax, %eax              # rax = byte offset j*8

.Lproduct_vector:
    cmpq    %rcx, %rax
    jae     .Lproduct_scalar

    vmovupd (%rdx,%rax), %ymm5      # Four B elements
    vmovupd (%r10,%rax), %ymm6      # Four C elements
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rax)

    addq    $32, %rax
    jmp     .Lproduct_vector

.Lproduct_scalar:
    cmpq    %r15, %rax
    jae     .Lproduct_finished

    vmovsd  (%rdx,%rax), %xmm5
    vmovsd  (%r10,%rax), %xmm6
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rax)

    addq    $8, %rax
    jmp     .Lproduct_scalar

.Lproduct_finished:
    addq    $8, %rdi                # Next A element in this row
    addq    %r15, %rdx              # Next B row
    incq    %rbp
    jmp     .Lk_test

.Lrow_finished:
    addq    %r15, %r10              # Next C row
    addq    %rsi, %r11              # Next A row
    incq    %rbx
    jmp     .Louter_test

.Lgemm_done:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
