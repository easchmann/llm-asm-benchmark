    .text
    .globl  gemm
    .type   gemm, @function
    .p2align 4
gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    movq    %rsi, %r12              # r12 = nj
    movq    %rdx, %r13              # r13 = nk
    movq    %rdi, %r14              # r14 = remaining i count
    leaq    0(,%rsi,8), %r15        # r15 = nj * sizeof(double)
    leaq    0(,%rdx,8), %rbx        # rbx = nk * sizeof(double)

    vbroadcastsd %xmm1, %ymm2       # four copies of beta

.Louter_i:
    # Scale the current C row by beta.
    movq    %rcx, %rsi              # C element pointer
    movq    %r12, %rdi              # elements remaining in row
    cmpq    $4, %rdi
    jb      .Lscale_tail

    .p2align 4
.Lscale_vector:
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lscale_vector

.Lscale_tail:
    testq   %rdi, %rdi
    je      .Lscale_done

    .p2align 4
.Lscale_scalar:
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscale_scalar

.Lscale_done:
    # Accumulate alpha * A[i,k] * B[k,j] into the C row.
    movq    %r13, %r11              # remaining k count
    movq    %r8, %rax               # pointer to A[i,0]
    movq    %r9, %r10               # pointer to B[0,0]

    .p2align 4
.Lloop_k:
    vmovsd  (%rax), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3     # xmm3 = alpha * A[i,k]
    vbroadcastsd %xmm3, %ymm4

    movq    %rcx, %rsi              # current C element
    movq    %r10, %rdx              # current B element
    movq    %r12, %rdi              # elements remaining in row
    cmpq    $4, %rdi
    jb      .Lupdate_tail

    .p2align 4
.Lupdate_vector:
    vmovupd (%rdx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  (%rsi), %ymm5, %ymm5
    vmovupd %ymm5, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lupdate_vector

.Lupdate_tail:
    testq   %rdi, %rdi
    je      .Lupdate_done

    .p2align 4
.Lupdate_scalar:
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  (%rsi), %xmm5, %xmm5
    vmovsd  %xmm5, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lupdate_scalar

.Lupdate_done:
    addq    $8, %rax                # next A[i,k]
    addq    %r15, %r10              # next B row
    decq    %r11
    jne     .Lloop_k

    addq    %r15, %rcx              # next C row
    addq    %rbx, %r8               # next A row
    decq    %r14
    jne     .Louter_i

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
