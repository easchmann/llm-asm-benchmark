.code64
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V AMD64 ABI arguments:
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

    movq    %rdi, %r14          # r14 = ni
    movq    %rsi, %r15          # r15 = nj
    movq    %rdx, %r11          # r11 = nk
    movq    %rcx, %r12          # r12 = C
    movq    %r8, %rbx           # rbx = A
    movq    %r9, %r13           # r13 = B
    movapd  %xmm0, %xmm14       # xmm14 = alpha
    movapd  %xmm1, %xmm15       # xmm15 = beta

    xorq    %r10, %r10          # i = 0

.Li_loop:
    cmpq    %r14, %r10
    jae     .Ldone

    # rsi = &C[i * nj]
    movq    %r10, %rax
    imulq   %r15, %rax
    lea     (%r12, %rax, 8), %rsi

    # Scale C[i, :] by beta
    movq    %r15, %r8
    shrq    $2, %r8
    xorq    %rdx, %rdx
    vbroadcastsd %xmm15, %ymm2

.Lscale_vec:
    testq   %r8, %r8
    jz      .Lscale_tail
    vmovupd (%rsi, %rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi, %rdx)
    addq    $32, %rdx
    decq    %r8
    jmp     .Lscale_vec

.Lscale_tail:
    movq    %r15, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Lscale_done
    movsd   (%rsi, %rdx), %xmm3
    mulsd   %xmm15, %xmm3
    movsd   %xmm3, (%rsi, %rdx)
    cmpq    $1, %r8
    jbe     .Lscale_done
    movsd   8(%rsi, %rdx), %xmm3
    mulsd   %xmm15, %xmm3
    movsd   %xmm3, 8(%rsi, %rdx)
    cmpq    $2, %r8
    jbe     .Lscale_done
    movsd   16(%rsi, %rdx), %xmm3
    mulsd   %xmm15, %xmm3
    movsd   %xmm3, 16(%rsi, %rdx)
.Lscale_done:

    # k loop
    xorq    %rcx, %rcx          # k = 0
.Lk_loop:
    cmpq    %r11, %rcx
    jae     .Lk_done

    # xmm2 = alpha * A[i * nk + k]
    movq    %r10, %r8
    imulq   %r11, %r8
    addq    %rcx, %r8
    movsd   (%rbx, %r8, 8), %xmm2
    mulsd   %xmm14, %xmm2

    # rdi = &B[k * nj]
    movq    %rcx, %r8
    imulq   %r15, %r8
    lea     (%r13, %r8, 8), %rdi

    # Inner loop: C[i,j] += scalar * B[k,j]
    xorq    %r9, %r9
    movq    %r15, %r8
    shrq    $2, %r8
    vbroadcastsd %xmm2, %ymm3

.Linner_vec:
    testq   %r8, %r8
    jz      .Linner_tail
    vmovupd (%rsi, %r9), %ymm4
    vmovupd (%rdi, %r9), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %r9)
    addq    $32, %r9
    decq    %r8
    jmp     .Linner_vec

.Linner_tail:
    movq    %r15, %r8
    andq    $3, %r8
    testq   %r8, %r8
    jz      .Linner_done
    movsd   (%rdi, %r9), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rsi, %r9), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rsi, %r9)
    cmpq    $1, %r8
    jbe     .Linner_done
    movsd   8(%rdi, %r9), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   8(%rsi, %r9), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 8(%rsi, %r9)
    cmpq    $2, %r8
    jbe     .Linner_done
    movsd   16(%rdi, %r9), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   16(%rsi, %r9), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, 16(%rsi, %r9)
.Linner_done:

    incq    %rcx
    jmp     .Lk_loop
.Lk_done:

    incq    %r10
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    ret
.size gemm, .-gemm
