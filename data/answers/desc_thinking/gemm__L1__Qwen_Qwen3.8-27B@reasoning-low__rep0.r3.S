.globl gemm
.type gemm, @function

.text

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp

    # Parameters (System V x86-64):
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %xmm0 = alpha, %xmm1 = beta
    # %rcx = C, %r8 = A, %r9 = B

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = C base
    movq    %r8,  %rbx          # rbx = A base
    movq    %r9,  %r10          # r10 = B base

    movsd   %xmm0, 16(%rsp)     # [rsp+16] = alpha
    movsd   %xmm1, 24(%rsp)     # [rsp+24] = beta

    xorl    %r11d, %r11d        # i = 0

.Li_loop:
    # C row pointer: C + i * nj
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax, 8), %rcx    # rcx = &C[i][0]

    # A row pointer: A + i * nk
    movq    %r14, %rax
    imulq   %r11, %rax
    leaq    (%rbx, %rax, 8), %rsi    # rsi = &A[i][0]

    # --- Scale C[i] by beta ---
    vbroadcastsd 24(%rsp), %ymm2      # ymm2 = broadcast(beta)

    movq    %r13, %r9
    shrq    $2, %r9                   # r9 = nj >> 2
    testq   %r9, %r9
    jz      .Lscale_tail

.Lscale_main:
    vmovupd (%rcx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq    $32, %rcx
    decq    %r9
    jnz     .Lscale_main

    # Fall through to tail

.Lscale_tail:
    movq    %r13, %r9
    andq    $3, %r9                   # r9 = nj & 3
    testq   %r9, %r9
    jz      .Lscale_done

.Lscale_tail_loop:
    movsd   24(%rsp), %xmm3
    movsd   (%rcx), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rcx
    decq    %r9
    jnz     .Lscale_tail_loop

.Lscale_done:
    # Reset C row pointer (was advanced during scaling)
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax, 8), %rcx    # rcx = &C[i][0]

    # --- K loop ---
    xorl    %r8d, %r8d            # r8 = k = 0

.Lk_loop:
    # Compute alpha * A[i][k]
    movsd   (%rsi), %xmm0
    mulsd   16(%rsp), %xmm0        # xmm0 = alpha * A[i][k]
    addq    $8, %rsi               # advance A row pointer
    movsd   %xmm0, 8(%rsp)         # store for broadcast and scalar tail
    vbroadcastsd 8(%rsp), %ymm3    # ymm3 = broadcast(alpha * A[i][k])

    # B row pointer: B + k * nj
    movq    %r13, %rax
    imulq   %r8, %rax
    leaq    (%r10, %rax, 8), %rax  # rax = &B[k][0]

    # --- J loop ---
    movq    %r13, %r9
    shrq    $2, %r9                # r9 = nj >> 2
    testq   %r9, %r9
    jz      .Lkj_tail

.Lkj_main:
    vmovupd (%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%rcx), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r9
    jnz     .Lkj_main

    # Fall through to tail

.Lkj_tail:
    movq    %r13, %r9
    andq    $3, %r9                # r9 = nj & 3
    testq   %r9, %r9
    jz      .Lkj_done

.Lkj_tail_loop:
    movsd   8(%rsp), %xmm1
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%rcx), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r9
    jnz     .Lkj_tail_loop

.Lkj_done:
    # Reset C row pointer for next k iteration
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax, 8), %rcx  # rcx = &C[i][0]

    # Advance k
    incq    %r8
    cmpq    %r14, %r8
    jne     .Lk_loop

    # Advance i
    incq    %r11
    cmpq    %r12, %r11
    jne     .Li_loop

.Ldone:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
