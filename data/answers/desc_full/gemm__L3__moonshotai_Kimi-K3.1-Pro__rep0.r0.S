    .text
    .globl  gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# For each row i, first scale C[i,:] by beta, then perform
#   C[i,j] += (alpha * A[i,k]) * B[k,j]
# with the innermost loop vectorized over four consecutive j values.

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rcx, %rbx              # rbx = current C row
    movq    %r8,  %r12              # r12 = current A row
    movq    %r9,  %r13              # r13 = B base
    movq    %rsi, %r14
    salq    $3, %r14                # r14 = nj * sizeof(double)
    xorl    %r15d, %r15d            # i = 0

    vbroadcastsd %xmm1, %ymm3       # vector of beta

.Lrow_loop:
    # Scale the current C row by beta.
    movq    %rbx, %rax              # C element pointer
    movq    %rsi, %r11              # elements remaining
    cmpq    $4, %r11
    jb      .Lscale_tail_test

.Lscale_vector:
    vmovupd (%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lscale_vector

.Lscale_tail_test:
    testq   %r11, %r11
    jz      .Lscale_done

.Lscale_tail:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .Lscale_tail

.Lscale_done:
    movq    %r12, %rax              # current A element
    movq    %r13, %r10              # current B row
    movq    %rdx, %r11              # k elements remaining

.Lk_loop:
    # Form alpha * A[i,k] and broadcast it for the j loop.
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm5

    movq    %rbx, %rcx              # current C element
    movq    %r10, %r8               # current B element
    movq    %rsi, %rbp              # j elements remaining
    cmpq    $4, %rbp
    jb      .Lj_tail_test

.Lj_vector:
    vmovupd (%r8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  (%rcx), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx)

    addq    $32, %r8
    addq    $32, %rcx
    subq    $4, %rbp
    cmpq    $4, %rbp
    jae     .Lj_vector

.Lj_tail_test:
    testq   %rbp, %rbp
    jz      .Lj_done

.Lj_tail:
    vmovsd  (%r8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vaddsd  (%rcx), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx)

    addq    $8, %r8
    addq    $8, %rcx
    decq    %rbp
    jnz     .Lj_tail

.Lj_done:
    addq    $8, %rax                # next A[i,k]
    addq    %r14, %r10              # next B row
    decq    %r11
    jnz     .Lk_loop

    movq    %rax, %r12              # next A row
    addq    %r14, %rbx              # next C row
    incq    %r15
    cmpq    %rdi, %r15
    jb      .Lrow_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
