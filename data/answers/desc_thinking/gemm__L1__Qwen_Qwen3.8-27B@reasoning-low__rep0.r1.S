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
    subq    $40, %rsp

    # Parameters (System V x86-64):
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %xmm0 = alpha, %xmm1 = beta
    # %rcx = C, %r8 = A, %r9 = B

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk

    movsd   %xmm0, 8(%rsp)      # [rsp+8] = alpha
    movsd   %xmm1, 16(%rsp)     # [rsp+16] = beta
    vbroadcastsd 16(%rsp), %ymm2  # ymm2 = [beta, beta, beta, beta]

    xorl    %r10d, %r10d        # i = 0

.Li_loop:
    # C_row = C + i * nj
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%rcx, %rax, 8), %r15

    # A_row = A + i * nk
    movq    %r14, %rax
    imulq   %r10, %rax
    leaq    (%r8, %rax, 8), %rbx

    # --- Scale C row by beta ---
    movq    %r13, %rax
    shrq    $2, %rax            # rax = nj / 4
    testq   %rax, %rax
    jz      .Lscale_tail

.Lscale_main:
    vmovupd (%r15), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r15)
    addq    $32, %r15
    decq    %rax
    jnz     .Lscale_main
    jmp     .Lscale_done

.Lscale_tail:
    movq    %r13, %rax
    andq    $3, %rax            # rax = nj % 4
    testq   %rax, %rax
    jz      .Lscale_done
    movsd   16(%rsp), %xmm3
.Lscale_tail_loop:
    movsd   (%r15), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15)
    addq    $8, %r15
    decq    %rax
    jnz     .Lscale_tail_loop

.Lscale_done:
    # Reset C_row pointer (advanced during scaling)
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%rcx, %rax, 8), %r15

    # --- K loop ---
    xorl    %r11d, %r11d        # k = 0
.Lk_loop:
    # a_val = alpha * A[i][k]
    movsd   (%rbx), %xmm0
    mulsd   8(%rsp), %xmm0
    addq    $8, %rbx            # advance A pointer

    # Broadcast a_val to ymm3
    movsd   %xmm0, 24(%rsp)
    vbroadcastsd 24(%rsp), %ymm3

    # B_row = B + k * nj
    movq    %r13, %rax
    imulq   %r11, %rax
    leaq    (%r9, %rax, 8), %rax

    # --- J loop (4-wide main) ---
    movq    %r13, %rcx
    shrq    $2, %rcx            # rcx = nj / 4
    testq   %rcx, %rcx
    jz      .Lkj_tail

.Lkj_main:
    vmovupd (%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r15), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r15)
    addq    $32, %rax
    addq    $32, %r15
    decq    %rcx
    jnz     .Lkj_main
    jmp     .Lkj_done

.Lkj_tail:
    movq    %r13, %rcx
    andq    $3, %rcx            # rcx = nj % 4
    testq   %rcx, %rcx
    jz      .Lkj_done
    movsd   24(%rsp), %xmm1
.Lkj_tail_loop:
    movsd   (%rax), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   (%r15), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r15)
    addq    $8, %rax
    addq    $8, %r15
    decq    %rcx
    jnz     .Lkj_tail_loop

.Lkj_done:
    # Reset C_row for next k iteration
    movq    %r13, %rax
    imulq   %r10, %rax
    leaq    (%rcx, %rax, 8), %r15

    # Advance k
    incq    %r11
    cmpq    %r14, %r11
    jne     .Lk_loop

    # Advance i
    incq    %r10
    cmpq    %r12, %r10
    jne     .Li_loop

.Ldone:
    addq    $40, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
