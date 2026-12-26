    .section .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save inputs to callee-saved / non-volatile regs
    movq    %rdi, %r8       # m
    movq    %rsi, %r9       # n
    movq    %rdx, %r10      # A
    movq    %rcx, %r11      # B
    movsd   %xmm0, %xmm3    # save alpha

    # Row strides in bytes
    leaq    (%r8, %r8, 7), %rbx   # rbx = m * 8  (A row stride)
    leaq    (%r9, %r9, 7), %r15   # r15 = n * 8  (B row stride)

    # i = 0
    xorq    %r12, %r12

.L_outer:
    cmpq    %r8, %r12
    jge     .L_done

    # col = 0
    xorq    %rbp, %rbp

.L_col:
    # Check if we have at least 4 columns remaining
    leaq    (%rbp, $4), %rax
    cmpq    %r9, %rax
    jge     .L_tail

    # ─── AVX path: 4 columns at rbp ───
    # acc = B[i][col..col+3]
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%rax, %rbp, 8), %rax
    addq    %r11, %rax
    vmovupd (%rax), %ymm0

    # k = i + 1
    leaq    (%r12, $1), %rcx

    # A pointer = &A[(i+1)*m + i]
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%rax, %r12, 8), %rax
    addq    %r10, %rax
    movq    %rax, %r13

    # B pointer = &B[(i+1)*n + col]
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%rax, %rbp, 8), %rax
    addq    %r11, %rax
    movq    %rax, %r14

.L_k:
    cmpq    %r8, %rcx
    jge     .L_store
    vmovsd  (%r13), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r14), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    %rbx, %r13
    addq    %r15, %r14
    incq    %rcx
    jmp     .L_k

.L_store:
    vmulpd  %xmm3, %ymm0, %ymm0
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%rax, %rbp, 8), %rax
    addq    %r11, %rax
    vmovupd %ymm0, (%rax)

    addq    $4, %rbp
    jmp     .L_col

    # ─── Scalar tail: remaining 1–3 columns ───
.L_tail:
.L_tail_loop:
    cmpq    %r9, %rbp
    jge     .L_next_i

    # acc = B[i][col]
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%rax, %rbp, 8), %rax
    addq    %r11, %rax
    vmovsd  (%rax), %xmm0

    # k = i + 1
    leaq    (%r12, $1), %rcx
    cmpq    %r8, %rcx
    jge     .L_tail_store

    # A pointer = &A[(i+1)*m + i]
    movq    %rcx, %rax
    imulq   %rbx, %rax
    leaq    (%rax, %r12, 8), %rax
    addq    %r10, %rax
    movq    %rax, %r13

    # B pointer = &B[(i+1)*n + col]
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%rax, %rbp, 8), %rax
    addq    %r11, %rax
    movq    %rax, %r14

.L_tail_k:
    cmpq    %r8, %rcx
    jge     .L_tail_store
    vmovsd  (%r13), %xmm1
    vmovsd  (%r14), %xmm2
    vfmaddsd %xmm2, %xmm1, %xmm0
    addq    %rbx, %r13
    addq    %r15, %r14
    incq    %rcx
    jmp     .L_tail_k

.L_tail_store:
    vmulsd  %xmm3, %xmm0, %xmm0
    movq    %r12, %rax
    imulq   %r15, %rax
    leaq    (%rax, %rbp, 8), %rax
    addq    %r11, %rax
    vmovsd  %xmm0, (%rax)

    incq    %rbp
    jmp     .L_tail_loop

.L_next_i:
    incq    %r12
    jmp     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
